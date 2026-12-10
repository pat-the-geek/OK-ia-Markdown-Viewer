import Foundation
import CryptoKit
import UniformTypeIdentifiers
import WebKit

// 1.7 — Les images locales d'un document, servies à la page à la demande (relevé du 10/12/2026,
// point 5). Avant, chacune partait à la page en `data:` : le fichier entier en base64 (+33 %),
// glissé dans le texte à chaque rendu — à chaque pause de la frappe dans l'éditeur —, et gardé
// dans un cache de 120 Mo. Un document très illustré tenait tout en mémoire, et `loading="lazy"`
// n'y changeait rien.
//
// Maintenant la page reçoit une adresse courte (`okia-image://i/<clé>/photo.jpg?v=<date>`) et
// `ServeurImages` lit le fichier quand WebKit le demande : une image hors de l'écran n'est pas lue.
//
// - Seules les images inscrites par `adresse(_:coffre:)` sont servies : la page ne peut pas
//   demander un autre fichier du disque.
// - La clé tient au chemin et `v` à la date du fichier : la même image garde la même adresse d'une
//   session à l'autre (les notes posées sur une image la retrouvent), une image modifiée en change.
enum ImagesServies {
    nonisolated static let schema = "okia-image"

    private struct Entree: Sendable {
        let fichier: URL
        /// Le dossier du coffre, à ouvrir le temps de la lecture.
        let coffre: URL?
    }

    nonisolated(unsafe) private static var table: [String: Entree] = [:]
    nonisolated private static let verrou = NSLock()

    /// L'adresse à donner à la page pour ce fichier ; nil si ce n'est pas une image qu'on affiche.
    nonisolated static func adresse(_ u: URL, coffre: URL?) -> String? {
        let fichier = u.standardizedFileURL
        let attributs = try? FileManager.default.attributesOfItem(atPath: fichier.path)
        guard let taille = attributs?[.size] as? Int, taille > 0, taille <= ImagesLocales.tailleMax,
              UTType(filenameExtension: fichier.pathExtension.lowercased())?.conforms(to: .image) == true
        else { return nil }
        let date = Int((attributs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0)
        let cle = SHA256.hash(data: Data(fichier.path.utf8)).prefix(12)
            .map { String(format: "%02x", $0) }.joined()
        verrou.withLock { table[cle] = Entree(fichier: fichier, coffre: coffre) }
        // Le nom, pour qu'on reconnaisse l'image (inspecteur, export) ; seule la clé compte.
        let permis = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/?#;"))
        let nom = fichier.lastPathComponent.addingPercentEncoding(withAllowedCharacters: permis) ?? "image"
        return "\(schema)://i/\(cle)/\(nom)?v=\(date)"
    }

    /// Les octets et le type MIME d'une adresse servie ; nil si elle n'a pas été inscrite ou si le
    /// fichier ne se lit plus. Hors du fil principal : lit un fichier.
    nonisolated static func lire(_ url: URL) -> (data: Data, mime: String)? {
        guard url.scheme?.lowercased() == schema, url.host == "i",
              let cle = url.pathComponents.first(where: { $0 != "/" }),
              let e = verrou.withLock({ table[cle] }) else { return nil }
        let acces = e.coffre?.startAccessingSecurityScopedResource() ?? false
        defer { if acces { e.coffre?.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: e.fichier, options: .mappedIfSafe), !data.isEmpty else { return nil }
        let mime = UTType(filenameExtension: e.fichier.pathExtension.lowercased())?.preferredMIMEType
            ?? "application/octet-stream"
        return (data, mime)
    }

    /// Une adresse servie, en `data:` : pour ce qui vit hors de la page du lecteur (le zoom d'une
    /// image, qui a sa propre page). Toute autre adresse revient telle quelle.
    nonisolated static func enData(_ src: String) -> String {
        guard src.lowercased().hasPrefix(schema + ":"), let u = URL(string: src), let r = lire(u) else { return src }
        return "data:\(r.mime);base64," + r.data.base64EncodedString()
    }
}

/// Sert à la page du lecteur les images inscrites dans `ImagesServies`.
@MainActor final class ServeurImages: NSObject, WKURLSchemeHandler {
    /// Les demandes en cours : WebKit peut en arrêter une avant qu'on ait fini de lire, et lui
    /// répondre ensuite le fait planter.
    private var enCours: [ObjectIdentifier: WKURLSchemeTask] = [:]

    func webView(_ webView: WKWebView, start tache: WKURLSchemeTask) {
        guard let url = tache.request.url else {
            tache.didFailWithError(URLError(.badURL)); return
        }
        let id = ObjectIdentifier(tache)
        enCours[id] = tache
        Task.detached(priority: .userInitiated) { [weak self] in
            let lu = ImagesServies.lire(url)
            await MainActor.run {
                guard let tache = self?.enCours.removeValue(forKey: id) else { return }
                guard let lu else {
                    tache.didFailWithError(URLError(.fileDoesNotExist)); return
                }
                let reponse = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [
                    "Content-Type": lu.mime,
                    "Content-Length": String(lu.data.count),
                    // L'adresse change avec le fichier (`v`) : la page peut la garder.
                    "Cache-Control": "max-age=86400",
                ])!
                tache.didReceive(reponse)
                tache.didReceive(lu.data)
                tache.didFinish()
            }
        }
    }

    func webView(_ webView: WKWebView, stop tache: WKURLSchemeTask) {
        enCours.removeValue(forKey: ObjectIdentifier(tache))
    }
}
