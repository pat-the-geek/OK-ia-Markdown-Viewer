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
        /// Sur le Mac : le texte du fichier juste avant l'écriture d'un appareil relié (1.7).
        case appareil
    }

    /// L'empreinte d'un texte : ce qu'un appareil relié connaît de la version du Mac.
    nonisolated static func empreinte(_ texte: String) -> String {
        SHA256.hash(data: Data(texte.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// 1.7 — L'empreinte sans les blancs de la fin : celle de la version d'où part le texte d'un
    /// appareil relié. Le Mac relit son fichier sans le journal des révisions ni les blancs qui le
    /// précèdent ; un retour à la ligne final en moins n'est pas un changement.
    nonisolated static func empreinteSansFin(_ texte: String) -> String {
        var fin = texte.endIndex
        while fin > texte.startIndex, let c = texte[texte.index(before: fin)].unicodeScalars.first,
              CharacterSet.whitespacesAndNewlines.contains(c) { fin = texte.index(before: fin) }
        return empreinte(String(texte[..<fin]))
    }

    /// La version d'où part un texte (`base`, l'une ou l'autre empreinte) est-elle `texte` ?
    nonisolated static func correspond(_ base: String, _ texte: String) -> Bool {
        base == empreinte(texte) || base == empreinteSansFin(texte)
    }

    struct Version: Identifiable, Sendable, Hashable {
        let fichier: URL
        let date: Date
        let sorte: Sorte
        /// 1.7 : qui a écrit juste après (un appareil relié, un assistant) ; nil : sur cet appareil.
        var auteur: String? = nil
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
            let f = d.appendingPathComponent(nom)
            let auteur = (try? String(contentsOf: auteurDe(f), encoding: .utf8)).flatMap { $0.isEmpty ? nil : $0 }
            return Version(fichier: f, date: Date(timeIntervalSince1970: ms / 1000), sorte: sorte, auteur: auteur)
        }
        .sorted { $0.date > $1.date }
    }

    nonisolated static func texte(_ v: Version) -> String? {
        guard let brut = try? Data(contentsOf: v.fichier),
              let data = try? (brut as NSData).decompressed(using: .zlib) as Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Garde `texte` comme nouvelle version — sauf s'il est celui de la dernière gardée.
    /// Le nom de l'auteur, à côté de la version (« 1733…-assistant.qui »).
    nonisolated private static func auteurDe(_ f: URL) -> URL {
        f.deletingPathExtension().appendingPathExtension("qui")
    }

    /// Comme `garder`, sauf si la dernière version est de la même sorte, du même auteur, et a
    /// moins de cinq minutes : une écriture qui continue ne remplit pas l'historique.
    nonisolated static func garderSiEcart(_ texte: String, pour url: URL, sorte: Sorte, auteur: String?) {
        if let derniere = versions(url).first, derniere.sorte == sorte, derniere.auteur == auteur,
           Date().timeIntervalSince(derniere.date) < intervalle { return }
        garder(texte, pour: url, sorte: sorte, auteur: auteur)
    }

    nonisolated static func garder(_ texte: String, pour url: URL, sorte: Sorte, auteur: String? = nil) {
        let existantes = versions(url)
        if let derniere = existantes.first, Self.texte(derniere) == texte { return }
        let d = dossier(url)
        let fm = FileManager.default
        try? fm.createDirectory(at: d, withIntermediateDirectories: true)
        let ms = Int64(Date().timeIntervalSince1970 * 1000)
        let f = d.appendingPathComponent("\(ms)-\(sorte.rawValue).z")
        guard let data = try? (Data(texte.utf8) as NSData).compressed(using: .zlib) as Data else { return }
        try? data.write(to: f, options: .atomic)
        if let auteur, !auteur.isEmpty { try? Data(auteur.prefix(80).utf8).write(to: auteurDe(f), options: .atomic) }
        // Les plus anciennes au-delà du maximum.
        for v in existantes.dropFirst(maximum - 1) {
            try? fm.removeItem(at: v.fichier)
            try? fm.removeItem(at: auteurDe(v.fichier))
        }
    }
}
