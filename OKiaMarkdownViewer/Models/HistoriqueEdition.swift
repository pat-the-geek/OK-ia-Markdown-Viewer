import Foundation
import CryptoKit

/// 1.7 : l'historique des versions d'un document modifié dans l'éditeur (Patrick, 8/12/2026 :
/// « un historique des modifications du fichier en édition et pouvoir revenir en arrière ou annuler
/// les modifications depuis la dernière ouverture »).
///
/// Sur l'appareil, dans « Application Support », à part du coffre : rien n'entre dans le dossier
/// de l'utilisateur, ni dans sa synchronisation. Chaque version est le fichier entier (en-tête et
/// images comprises), compressé. Le document est reconnu par son chemin : renommé ou déplacé, il
/// recommence un historique.
enum HistoriqueEdition {
    /// Pourquoi une version a été gardée.
    enum Sorte: String, Sendable {
        /// Le texte tel qu'il était à l'ouverture de l'éditeur.
        case ouverture
        /// En cours d'écriture, toutes les quelques minutes.
        case auto
        /// Juste avant un retour à une autre version : le retour s'annule par là.
        case avantRetour = "retour"
        /// Sur le Mac : le texte du fichier, juste avant qu'un appareil relié écrive le sien par-dessus
        /// alors qu'il avait changé depuis (`OutilsAppareils`, 1.7).
        case remplacee
        /// Sur le Mac : le texte du fichier, juste avant qu'un assistant le modifie par MCP
        /// (`mdviewer_update_document`, 1.7).
        case assistant
    }

    /// L'empreinte d'un texte : ce qu'un appareil relié connaît de la version du Mac.
    nonisolated static func empreinte(_ texte: String) -> String {
        SHA256.hash(data: Data(texte.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    struct Version: Identifiable, Sendable, Hashable {
        let fichier: URL
        let date: Date
        let sorte: Sorte
        var id: URL { fichier }
    }

    /// Au-delà, les plus anciennes s'en vont.
    nonisolated static let maximum = 60
    /// L'écart entre deux versions gardées en cours d'écriture.
    nonisolated static let intervalle: TimeInterval = 5 * 60

    nonisolated private static var racine: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return support.appendingPathComponent("HistoriqueEdition", isDirectory: true)
    }

    /// Le dossier d'un document : l'empreinte de son chemin (« /var » et « /private/var » confondus).
    nonisolated static func dossier(_ url: URL) -> URL {
        let chemin = url.resolvingSymlinksInPath().standardizedFileURL.path.precomposedStringWithCanonicalMapping
        let cle = SHA256.hash(data: Data(chemin.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
        return racine.appendingPathComponent(cle, isDirectory: true)
    }

    /// Les versions d'un document, la plus récente d'abord.
    nonisolated static func versions(_ url: URL) -> [Version] {
        let d = dossier(url)
        let noms = (try? FileManager.default.contentsOfDirectory(atPath: d.path)) ?? []
        return noms.compactMap { nom -> Version? in
            guard nom.hasSuffix(".z") else { return nil }
            let parties = nom.dropLast(2).split(separator: "-", maxSplits: 1)
            guard parties.count == 2, let ms = Double(parties[0]), let sorte = Sorte(rawValue: String(parties[1])) else { return nil }
            return Version(fichier: d.appendingPathComponent(nom), date: Date(timeIntervalSince1970: ms / 1000), sorte: sorte)
        }
        .sorted { $0.date > $1.date }
    }

    nonisolated static func texte(_ v: Version) -> String? {
        guard let brut = try? Data(contentsOf: v.fichier),
              let data = try? (brut as NSData).decompressed(using: .zlib) as Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Garde `texte` comme nouvelle version — sauf s'il est celui de la dernière gardée.
    nonisolated static func garder(_ texte: String, pour url: URL, sorte: Sorte) {
        let existantes = versions(url)
        if let derniere = existantes.first, Self.texte(derniere) == texte { return }
        let d = dossier(url)
        let fm = FileManager.default
        try? fm.createDirectory(at: d, withIntermediateDirectories: true)
        let ms = Int64(Date().timeIntervalSince1970 * 1000)
        let f = d.appendingPathComponent("\(ms)-\(sorte.rawValue).z")
        guard let data = try? (Data(texte.utf8) as NSData).compressed(using: .zlib) as Data else { return }
        try? data.write(to: f, options: .atomic)
        // Les plus anciennes au-delà du maximum.
        for v in existantes.dropFirst(maximum - 1) { try? fm.removeItem(at: v.fichier) }
    }
}
