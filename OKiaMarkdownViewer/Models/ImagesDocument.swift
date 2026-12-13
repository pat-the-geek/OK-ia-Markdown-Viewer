import Foundation
import UIKit
import UniformTypeIdentifiers

// 1.7 — Les images d'un document qu'on écrit (TACHES-1.7.md, point 1 ; Patrick, 8/12/2026 : « Pour
// l'image on pourra choisir 2 types : avec un lien (http ou file) ou intégration dans le fichier .md »).
//
// - Un lien : une adresse web, ou un fichier copié dans `images/` à côté du document, en chemin
//   relatif (`![](images/photo.jpg)`) — comme Obsidian, et lisible par n'importe quel éditeur. Le
//   document reste léger, mais l'image doit voyager avec lui.
// - Intégrée : l'image en `data:` dans le fichier `.md` lui-même. Plus lourd, mais rien ne se perd :
//   c'est ce que font déjà les imports Word et PDF.

/// Les images d'un document rangées à côté de lui : la page de rendu ne lit que ses propres
/// fichiers, une image `images/photo.jpg` y était cassée — et retirée sans bruit. On lui donne une
/// adresse servie à la demande (`ImagesServies`, 1.7), le temps du rendu ; le fichier, lui, garde
/// son lien.
enum ImagesLocales {
    /// Une image plus lourde ne s'affiche pas (elle restait cassée avant la 1.7 de toute façon).
    static let tailleMax = 25 * 1024 * 1024

    private static let markdown = try! NSRegularExpression(
        pattern: #"!\[[^\]\n]*\]\(\s*(<[^>\n]+>|[^)\s]+)(?:\s+(?:"[^"\n]*"|'[^'\n]*'))?\s*\)"#)
    private static let html = try! NSRegularExpression(
        pattern: #"<img\b[^>]*?\bsrc\s*=\s*["']([^"']+)["']"#, options: [.caseInsensitive])

    /// Une adresse qui vise un fichier (relative, `file:` ou un chemin), pas le web ni une `data:`.
    nonisolated static func estLocale(_ adresse: String) -> Bool {
        let a = adresse.lowercased()
        if a.hasPrefix("file:") { return true }
        if a.hasPrefix("#") || a.hasPrefix("⟦") || a.contains("://") { return false }
        // `data:`, `mailto:`, `mdviewer:`… : un schéma avant le premier `/`.
        if let deuxPoints = a.firstIndex(of: ":"), !a[..<deuxPoints].contains("/") { return false }
        return true
    }

    /// Le texte à rendre, ses images locales en adresses servies (`ImagesServies`) — un SVG en
    /// `data:` ; nil s'il n'y a rien à changer. Hors du fil principal : lit des dossiers.
    nonisolated static func integrer(_ document: String, source: URL, racine: URL?) -> String? {
        guard document.contains("![") || document.range(of: "<img", options: .caseInsensitive) != nil else { return nil }
        let coffre = acces(source: source, racine: racine)
        defer { coffre?.stopAccessingSecurityScopedResource() }
        // Les longues images `data:` mises de côté d'abord : sur une photo intégrée de deux millions
        // de caractères, l'expression régulière d'ICU renonce — et toutes les images du document
        // avec elle.
        let (replie, donnees) = document.contains("⟦image ") ? (document, [:]) : TexteEditable.replier(document)
        // Les images d'Obsidian (`![[photo.png]]`) deviennent des liens Markdown vers leur fichier.
        let texte = CoffreObsidian.convertirInclusions(replie, document: source, coffre: coffre)
        let ns = texte as NSString
        let tout = NSRange(location: 0, length: ns.length)
        var plages: [NSRange] = []
        for m in markdown.matches(in: texte, range: tout) + html.matches(in: texte, range: tout) {
            let r = m.range(at: 1)
            guard r.location != NSNotFound, r.length > 0 else { continue }
            var a = ns.substring(with: r)
            if a.hasPrefix("<") { a = String(a.dropFirst().dropLast()) }
            if estLocale(a) { plages.append(r) }
        }
        guard !plages.isEmpty else { return nil }

        let dossier = source.deletingLastPathComponent()
        var sortie = ""
        var depuis = 0
        var change = false
        for r in plages.sorted(by: { $0.location < $1.location }) where r.location >= depuis {
            var a = ns.substring(with: r)
            if a.hasPrefix("<") { a = String(a.dropFirst().dropLast()) }
            // Un SVG reste en `data:` : l'export Word et PowerPoint le dessine dans un canevas, qu'une
            // image venue d'un autre schéma salirait.
            guard let u = fichier(a, dossier: dossier),
                  let data = u.pathExtension.lowercased() == "svg" ? adresseData(u) : ImagesServies.adresse(u, coffre: coffre)
            else { continue }
            sortie += ns.substring(with: NSRange(location: depuis, length: r.location - depuis))
            sortie += data
            depuis = r.location + r.length
            change = true
        }
        guard change else { return nil }
        sortie += ns.substring(from: depuis)
        return TexteEditable.deplier(sortie, donnees)
    }

    /// Les octets d'une image locale du document (relative, `file:` ou chemin), avec l'accès au
    /// coffre. Hors du fil principal.
    nonisolated static func octets(_ adresse: String, source: URL, racine: URL?) -> Data? {
        guard let u = fichier(adresse, dossier: source.deletingLastPathComponent()) else { return nil }
        let coffre = acces(source: source, racine: racine)
        defer { coffre?.stopAccessingSecurityScopedResource() }
        return try? Data(contentsOf: u)
    }

    /// Le dossier dont l'accès permet de lire les voisins du document, accès ouvert (à refermer) :
    /// le coffre s'il le contient, sinon un dossier que l'utilisateur a autorisé (`DossiersAutorises`,
    /// 1.7). Nil sinon — un fichier ouvert seul ne donne pas son dossier.
    nonisolated private static func acces(source: URL, racine: URL?) -> URL? {
        let chemin = source.standardizedFileURL.path
        if let r = racine, chemin.hasPrefix(r.standardizedFileURL.path + "/"), r.startAccessingSecurityScopedResource() {
            return r
        }
        if let d = DossiersAutorises.portee(pour: source), d.startAccessingSecurityScopedResource() { return d }
        return nil
    }

    /// 1.7 — Les images locales du document qu'on ne peut pas lire, faute d'accès à son dossier :
    /// leur nombre (le bandeau qui propose d'autoriser le dossier). Hors du fil principal : ouvre
    /// des fichiers. Une image absente du disque compte aussi : sans accès, on ne peut pas le dire.
    nonisolated static func illisibles(_ document: String, source: URL) -> Int {
        guard document.contains("![") || document.range(of: "<img", options: .caseInsensitive) != nil else { return 0 }
        let (replie, _) = document.contains("⟦image ") ? (document, [:]) : TexteEditable.replier(document)
        // Une image citée dans du code (`![](images/faux.png)` dans un plan de test) n'en est pas une :
        // le lecteur ne l'affiche pas, le bandeau n'a rien à proposer (Patrick, 13/12/2026, capture
        // du plan de test 1.7 : « Je ne trouve pas le dossier »).
        let texte = sansCode(replie)
        let ns = texte as NSString
        let tout = NSRange(location: 0, length: ns.length)
        let dossier = source.deletingLastPathComponent()
        var n = 0
        for m in markdown.matches(in: texte, range: tout) + html.matches(in: texte, range: tout) {
            let r = m.range(at: 1)
            guard r.location != NSNotFound, r.length > 0 else { continue }
            var a = ns.substring(with: r)
            if a.hasPrefix("<") { a = String(a.dropFirst().dropLast()) }
            guard estLocale(a), let u = fichier(a, dossier: dossier) else { continue }
            if let h = try? FileHandle(forReadingFrom: u) { try? h.close() } else { n += 1 }
        }
        // `![[photo.png]]` d'Obsidian : cherchée comme au rendu (`CoffreObsidian.trouver`) — à côté,
        // dans `images/`, ou au chemin donné, sous-dossiers compris (`![[pieces/photo.png]]`).
        // Une fois le dossier autorisé, le rendu la cherche dans tout le dossier.
        if let obsidian = try? NSRegularExpression(pattern: #"!\[\[([^\]|\n]+)"#) {
            for m in obsidian.matches(in: texte, range: tout) {
                let cible = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespaces)
                    .components(separatedBy: "#")[0]
                guard CoffreObsidian.extensionsImage.contains((cible as NSString).pathExtension.lowercased()) else { continue }
                let u = CoffreObsidian.trouver(cible, document: source, coffre: nil)
                if let u, let h = try? FileHandle(forReadingFrom: u) { try? h.close() } else { n += 1 }
            }
        }
        return n
    }

    /// Le texte sans ses blocs de code (```` ``` ```` ou `~~~`) ni ses passages `en code`.
    nonisolated static func sansCode(_ texte: String) -> String {
        guard texte.contains("`") || texte.contains("~~~") else { return texte }
        var t = texte
        if let blocs = try? NSRegularExpression(pattern: #"(?m)^[ \t]{0,3}(`{3,}|~{3,})[^\n]*\n[\s\S]*?(?:^[ \t]{0,3}\1[ \t]*$|\z)"#) {
            t = blocs.stringByReplacingMatches(in: t, range: NSRange(location: 0, length: (t as NSString).length), withTemplate: "")
        }
        if let passages = try? NSRegularExpression(pattern: #"(`+)(?:(?!\1)[^\n])+?\1"#) {
            t = passages.stringByReplacingMatches(in: t, range: NSRange(location: 0, length: (t as NSString).length), withTemplate: "")
        }
        return t
    }

    nonisolated private static func fichier(_ adresse: String, dossier: URL) -> URL? {
        if adresse.lowercased().hasPrefix("file:") { return URL(string: adresse) }
        let chemin = adresse.removingPercentEncoding ?? adresse
        if chemin.hasPrefix("/") { return URL(fileURLWithPath: chemin) }
        return dossier.appendingPathComponent(chemin).standardizedFileURL
    }

    /// Les SVG déjà lus, par chemin et date de modification : l'aperçu de l'éditeur se rend à
    /// chaque pause de la frappe. Les autres images ne passent plus par ici (`ImagesServies`).
    nonisolated(unsafe) private static let cache: NSCache<NSString, NSString> = {
        let c = NSCache<NSString, NSString>()
        c.totalCostLimit = 16 * 1024 * 1024
        return c
    }()

    nonisolated private static func adresseData(_ u: URL) -> String? {
        let attributs = try? FileManager.default.attributesOfItem(atPath: u.path)
        guard let taille = attributs?[.size] as? Int, taille > 0, taille <= tailleMax else { return nil }
        let date = (attributs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        let cle = "\(u.path)|\(date)" as NSString
        if let deja = cache.object(forKey: cle) { return deja as String }
        guard let octets = try? Data(contentsOf: u) else { return nil }
        let type = UTType(filenameExtension: u.pathExtension.lowercased())
        guard let mime = type?.preferredMIMEType, type?.conforms(to: .image) == true else { return nil }
        let adresse = "data:\(mime);base64," + octets.base64EncodedString()
        cache.setObject(adresse as NSString, forKey: cle, cost: adresse.utf8.count)
        return adresse
    }
}

/// Une image choisie dans Photos, Fichiers ou sur le web, prête à entrer dans le document.
struct ImageChoisie: Identifiable, Sendable {
    let id = UUID()
    var octets: Data
    var type: UTType?
    /// Le nom à donner au fichier copié, sans extension.
    var nom: String
    /// Le fichier d'origine (Fichiers) : dans le coffre, on le lie sans le copier.
    var fichier: URL?
    /// L'adresse web d'origine : « Lien » la garde telle quelle.
    var adresseWeb: URL?

    /// Le texte de remplacement de l'image : son nom, lisible.
    nonisolated var legende: String {
        nom.replacingOccurrences(of: "[-_]+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "[\\[\\]]", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    /// Les formats que tout éditeur et tout navigateur affichent : gardés tels quels.
    private static let universels: [UTType] = [.jpeg, .png, .gif, .webP, .svg]

    /// Les octets et l'extension à écrire. Un format universel reste tel quel, sauf une grande
    /// image à intégrer ; le reste (HEIC des photos…) devient un JPEG, ou un PNG s'il est transparent.
    nonisolated func preparer(integree: Bool) -> (octets: Data, ext: String, mime: String)? {
        let t = type ?? UTType(filenameExtension: (fichier?.pathExtension ?? "").lowercased())
        if let t, let u = Self.universels.first(where: { t.conforms(to: $0) }),
           u == .gif || u == .svg || !integree || octets.count <= 1_500_000 {
            return (octets, u.preferredFilenameExtension ?? "img", u.preferredMIMEType ?? "image/\(u.preferredFilenameExtension ?? "png")")
        }
        guard let image = UIImage(data: octets) else { return nil }
        let cote: CGFloat = integree ? 1600 : 3000
        let echelle = min(1, cote / max(image.size.width * image.scale, image.size.height * image.scale))
        let taille = CGSize(width: (image.size.width * image.scale * echelle).rounded(),
                            height: (image.size.height * image.scale * echelle).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let alpha = image.cgImage.map { [.first, .last, .premultipliedFirst, .premultipliedLast].contains($0.alphaInfo) } ?? false
        format.opaque = !alpha
        let rendu = UIGraphicsImageRenderer(size: taille, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: taille))
        }
        if alpha, let png = rendu.pngData() { return (png, "png", "image/png") }
        guard let jpeg = rendu.jpegData(compressionQuality: integree ? 0.78 : 0.88) else { return nil }
        return (jpeg, "jpg", "image/jpeg")
    }

    /// L'image en adresse `data:`, pour l'intégrer.
    nonisolated func adresseData() -> String? {
        guard let p = preparer(integree: true) else { return nil }
        return "data:\(p.mime);base64," + p.octets.base64EncodedString()
    }

    /// Le chemin relatif d'un fichier depuis le dossier d'un document, prêt pour un lien Markdown.
    nonisolated static func cheminRelatif(de cible: URL, depuis dossier: URL) -> String {
        CoffreObsidian.cheminRelatif(de: cible, depuis: dossier)
    }

    /// Une partie de chemin sans espace ni parenthèse : le lien Markdown ne se coupe pas.
    nonisolated static func encoder(_ partie: String) -> String { CoffreObsidian.encoder(partie) }

    /// Copie l'image dans `images/` à côté du document ; rend le chemin relatif à mettre dans le
    /// lien. Hors du fil principal : le coffre peut être sur un partage.
    nonisolated static func copier(_ octets: Data, nom: String, ext: String, aCoteDe document: URL, racine: URL?) throws -> String {
        let coffre = racine.flatMap { r in
            document.standardizedFileURL.path.hasPrefix(r.standardizedFileURL.path + "/") && r.startAccessingSecurityScopedResource() ? r : nil
        }
        defer { coffre?.stopAccessingSecurityScopedResource() }
        // Dans un coffre Obsidian, le dossier des pièces jointes de ses réglages ; sinon `images/`.
        let piecesJointes = CoffreObsidian.racine(de: document, borne: coffre)
            .flatMap { CoffreObsidian.dossierPiecesJointes(pour: document, obsidian: $0) }
        let dossier = piecesJointes ?? document.deletingLastPathComponent().appendingPathComponent("images", isDirectory: true)
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        let base = nom.replacingOccurrences(of: "[/:\\\\]", with: "-", options: .regularExpression)
        var cible = dossier.appendingPathComponent(base + "." + ext, isDirectory: false)
        var n = 2
        while FileManager.default.fileExists(atPath: cible.path) {
            cible = dossier.appendingPathComponent("\(base) \(n).\(ext)", isDirectory: false); n += 1
        }
        var erreur: NSError?
        var ecriture: Error?
        NSFileCoordinator().coordinate(writingItemAt: cible, options: .forReplacing, error: &erreur) { c in
            do { try octets.write(to: c, options: .atomic) } catch { ecriture = error }
        }
        if let e = erreur ?? ecriture { throw e }
        if piecesJointes != nil { return cheminRelatif(de: cible, depuis: document.deletingLastPathComponent()) }
        return "images/" + encoder(cible.lastPathComponent)
    }

    /// 1.7 : un fichier déposé (un PDF, un document Word…), copié dans `fichiers/` à côté du
    /// document ; rend le chemin relatif du lien. Hors du fil principal, comme `copier`.
    nonisolated static func copierFichier(_ source: URL, nom: String, ext: String, aCoteDe document: URL,
                                          racine: URL?) throws -> String {
        let coffre = racine.flatMap { r in
            document.standardizedFileURL.path.hasPrefix(r.standardizedFileURL.path + "/") && r.startAccessingSecurityScopedResource() ? r : nil
        }
        defer { coffre?.stopAccessingSecurityScopedResource() }
        let dossier = document.deletingLastPathComponent().appendingPathComponent("fichiers", isDirectory: true)
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        let base = nom.replacingOccurrences(of: "[/:\\\\]", with: "-", options: .regularExpression)
        let suffixe = ext.isEmpty ? "" : "." + ext
        var cible = dossier.appendingPathComponent(base + suffixe, isDirectory: false)
        var n = 2
        while FileManager.default.fileExists(atPath: cible.path) {
            cible = dossier.appendingPathComponent("\(base) \(n)\(suffixe)", isDirectory: false); n += 1
        }
        var erreur: NSError?
        var ecriture: Error?
        NSFileCoordinator().coordinate(writingItemAt: cible, options: .forReplacing, error: &erreur) { c in
            do { try FileManager.default.copyItem(at: source, to: c) } catch { ecriture = error }
        }
        if let e = erreur ?? ecriture { throw e }
        return "fichiers/" + encoder(cible.lastPathComponent)
    }
}
