import Foundation
import CryptoKit

/// 1.6 — Ce qui a changé depuis la dernière lecture (TACHES-1.6.md, « Dix fonctions de plus »,
/// point 7 ; TACHES-1.7.md, point 3 ; option Analytic).
///
/// À chaque ouverture d'un document, son texte est gardé, compressé, dans la base locale (table
/// `versions`, 1.6 ; avant, dans les caches de l'app, que le système peut vider) — rien dans le
/// coffre, rien ne part. À la réouverture d'un document réécrit — un rapport fornews mis à
/// jour, une note complétée sur un autre appareil —, les paragraphes sont comparés à la version lue :
/// ceux qui sont nouveaux ou modifiés, ceux qui ont disparu. Un paragraphe seulement déplacé ne
/// compte pas. Les caches peuvent être vidés par le système : on perd alors une comparaison, rien
/// d'autre.
enum VersionsLues {

    struct Changements: Sendable, Equatable {
        /// La date de la version lue.
        let depuis: Date
        /// Les paragraphes nouveaux ou modifiés, en Markdown, dans l'ordre du document.
        let ajoutes: [String]
        /// Les paragraphes qui ont disparu, dans l'ordre de l'ancienne version.
        let retires: [String]
        /// 1.7 — Pour chaque paragraphe retiré, le texte simple du paragraphe resté qui le précédait
        /// (nil : il ouvrait le document) — le lecteur le montre en rouge à sa place.
        var retiresApres: [String?] = []
        var vide: Bool { ajoutes.isEmpty && retires.isEmpty }
    }

    private static var dossier: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return caches.appendingPathComponent("VersionsLues", isDirectory: true)
    }

    /// La clé d'un document : l'empreinte de son chemin.
    private static func cle(_ url: URL) -> String {
        // Le même document, qu'il soit ouvert par le lecteur ou lu par le serveur MCP (« /var » et
        // « /private/var » sur iPhone).
        let chemin = url.resolvingSymlinksInPath().standardizedFileURL.path.precomposedStringWithCanonicalMapping
        return SHA256.hash(data: Data(chemin.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    /// L'ancien fichier de la version lue, dans les caches (avant la base).
    private static func fichier(_ url: URL) -> URL {
        dossier.appendingPathComponent(cle(url) + ".z")
    }

    /// La version lue d'un document, et quand elle l'a été : de la base, sinon des caches d'avant.
    static func derniere(_ url: URL) -> (texte: String, date: Date)? {
        if let g = BaseCoffre.partage.versionLue(cle(url)),
           let data = try? (g.texte as NSData).decompressed(using: .zlib) as Data,
           let texte = String(data: data, encoding: .utf8) {
            return (texte, g.date)
        }
        let f = fichier(url)
        guard let brut = try? Data(contentsOf: f),
              let data = try? (brut as NSData).decompressed(using: .zlib) as Data,
              let texte = String(data: data, encoding: .utf8) else { return nil }
        let date = (try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
        return (texte, date)
    }

    /// 1.7 : un document renommé garde sa version lue ; son ancien nom n'en a plus. Un nouveau
    /// document repris sous cet ancien nom (« Nouveau contact », devenu « Claire Morel ») se
    /// comparait sinon au texte de l'autre (essai du 16/12/2026).
    static func suivre(de ancienne: URL, vers nouvelle: URL) {
        BaseCoffre.partage.deplacerVersionLue(de: cle(ancienne), vers: cle(nouvelle))
        let f = fichier(ancienne)
        if FileManager.default.fileExists(atPath: f.path) {
            try? FileManager.default.removeItem(at: fichier(nouvelle))
            try? FileManager.default.moveItem(at: f, to: fichier(nouvelle))
        }
    }

    static func garder(_ texte: String, pour url: URL) {
        guard let z = try? (Data(texte.utf8) as NSData).compressed(using: .zlib) as Data else { return }
        if BaseCoffre.partage.enregistrerVersionLue(cle(url), date: Date(), texte: z) {
            // Dans la base : l'ancienne copie des caches n'a plus lieu d'être.
            try? FileManager.default.removeItem(at: fichier(url))
            return
        }
        try? FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        try? z.write(to: fichier(url), options: .atomic)
    }

    /// Compare le texte ouvert à la version lue, puis garde celui-ci. Nil : première lecture, ou
    /// rien de changé.
    static func comparerEtGarder(_ texte: String, url: URL) -> Changements? {
        let avant = derniere(url)
        if avant?.texte != texte { garder(texte, pour: url) }
        guard let avant, avant.texte != texte else { return nil }
        let c = comparer(ancien: avant.texte, nouveau: texte, depuis: avant.date)
        return c.vide ? nil : c
    }

    // MARK: - La comparaison

    /// Les paragraphes d'un texte Markdown : les blocs séparés par une ligne vide ; chaque titre et
    /// chaque élément de liste à part (un élément modifié ne marque pas toute la liste) ; un bloc
    /// de code reste entier.
    static func paragraphes(_ texte: String) -> [String] {
        var blocs: [String] = []
        var courant: [Substring] = []
        var dansCode = false
        func fermer() {
            let b = courant.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !b.isEmpty { blocs.append(b) }
            courant = []
        }
        for ligne in texte.split(separator: "\n", omittingEmptySubsequences: false) {
            let l = ligne.trimmingCharacters(in: .whitespaces)
            if l.hasPrefix("```") || l.hasPrefix("~~~") {
                dansCode.toggle()
                courant.append(ligne)
                if !dansCode { fermer() }
                continue
            }
            if dansCode { courant.append(ligne); continue }
            if l.isEmpty { fermer(); continue }
            if l.hasPrefix("#") {
                fermer(); courant.append(ligne); fermer()
            } else if ligne.range(of: #"^\s{0,3}([-*+]|\d+[.)])\s"#, options: .regularExpression) != nil {
                fermer(); courant.append(ligne)
            } else {
                courant.append(ligne)
            }
        }
        fermer()
        return blocs
    }

    /// Deux paragraphes qui ne diffèrent que par les espaces sont les mêmes.
    private static func normal(_ p: String) -> String {
        p.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    }

    static func comparer(ancien: String, nouveau: String, depuis: Date) -> Changements {
        let a = paragraphes(ancien), n = paragraphes(nouveau)
        let diff = n.map(normal).difference(from: a.map(normal)).inferringMoves()
        var ajoutes: [Int] = [], retires: [Int] = []
        for c in diff {
            switch c {
            case .insert(let i, _, let deplace): if deplace == nil { ajoutes.append(i) }
            case .remove(let i, _, let deplace): if deplace == nil { retires.append(i) }
            }
        }
        let partis = Set(retires)
        let apres: [String?] = retires.sorted().map { i in
            var j = i - 1
            while j >= 0, partis.contains(j) { j -= 1 }
            return j >= 0 ? texteSimple(a[j]) : nil
        }
        return Changements(depuis: depuis, ajoutes: ajoutes.sorted().map { n[$0] }, retires: retires.sorted().map { a[$0] },
                           retiresApres: apres)
    }

    /// Le texte d'un paragraphe sans la syntaxe Markdown : pour l'afficher, et pour le retrouver
    /// dans la page rendue.
    static func texteSimple(_ p: String) -> String {
        var s = p.replacingOccurrences(of: #"!?\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\[\[([^\]|]*)(\|[^\]]*)?\]\]"#, with: "$1", options: .regularExpression)
        s = s.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: #"(?m)^\s*(#{1,6}|>|[-*+]|\d+[.)])\s+"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\*+|`+|~~|(?<!\w)_+|_+(?!\w)|\|"#, with: " ", options: .regularExpression)
        return s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
