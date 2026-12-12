import Foundation

/// 1.6 — Les annotations du coffre, document par document (TACHES-1.6.md, point A ; « Vos
/// surlignages », pour tous sur la feuille de route) : pour `.mdviewer/annotations.md` et `.json`
/// du coffre expliqué, et pour l'outil MCP `mdviewer_list_annotations`.
///
/// Les annotations vivent dans le stockage de l'app (`AnnotationsStore`), sous la clé de leur
/// document : son nom et l'empreinte de son contenu, pas un chemin (elles arrivent aussi d'autres
/// appareils). Un document du coffre est donc relié à ses annotations par le nom, puis par la clé
/// calculée sur son fichier — celle que cherche déjà la marque « annoté » de l'accueil. Seuls les
/// documents dont le nom est celui d'un document annoté sont lus, et leur clé est gardée tant que
/// le fichier ne change pas.
///
/// Une note manuscrite est un dessin : seul l'endroit où elle est posée se dit (près de quel texte,
/// sur quel diagramme, image ou carte). Son image n'est jamais recopiée.
enum AnnotationsDuCoffre {

    /// Une annotation, pour `annotations.json` (et, traduite en anglais, pour le MCP).
    struct Ligne: Codable, Sendable, Equatable {
        /// Le document, depuis la racine du coffre.
        var chemin: String
        /// `highlight`, `underline` ou `handwritten`.
        var genre: String
        /// `yellow`, `green`, `pink` ou `blue`.
        var couleur: String
        /// Le texte surligné ou souligné.
        var texte: String?
        /// Une note manuscrite : le début du texte près duquel elle est posée.
        var presDe: String?
        /// Une note manuscrite posée sur un dessin : `diagram`, `image` ou `map`, et son rang
        /// (à partir de 1) parmi ceux de son genre dans le document.
        var sur: String?
        var rang: Int?
        /// ISO 8601.
        var date: String
        var id: String
        /// 1.7 : une note pour l'assistant posée sur le passage, et son état (`open`, `done`).
        var note: String? = nil
        var etatNote: String? = nil
    }

    /// Les annotations des documents du coffre, du document le plus récent au plus ancien, chaque
    /// document dans l'ordre où ses annotations ont été posées. Hors du fil principal ; ouvre
    /// lui-même l'accès à `racine`.
    nonisolated static func lire(racine: URL, rapports: [VaultReport]) -> [Ligne] {
        let entrees = AnnotationsStore.toutes()
        guard !entrees.isEmpty else { return [] }
        var parCle: [String: AnnotationsStore.Entree] = [:]
        for e in entrees { parCle[e.cle] = e }
        let noms = Set(entrees.map(\.document.nom))

        let acces = racine.startAccessingSecurityScopedResource()
        defer { if acces { racine.stopAccessingSecurityScopedResource() } }
        let iso = ISO8601DateFormatter()
        var vues = Set<String>()
        var lignes: [Ligne] = []
        for r in rapports where r.downloaded && noms.contains(r.name) {
            let chemin = r.subfolder.isEmpty ? r.name : r.subfolder + "/" + r.name
            guard let (cle, ancienne) = cache.cles(racine.appendingPathComponent(chemin), modifie: r.modified.timeIntervalSince1970),
                  let e = parCle[cle] ?? ancienne.flatMap({ parCle[$0] }), !vues.contains(e.cle) else { continue }
            vues.insert(e.cle)
            for a in e.annotations.sorted(by: { $0.date < $1.date }) {
                lignes.append(ligne(a, chemin: chemin, iso: iso))
            }
        }
        return lignes
    }

    nonisolated private static func ligne(_ a: Annotation, chemin: String, iso: ISO8601DateFormatter) -> Ligne {
        let exact = a.ancre.exact.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        var l = Ligne(chemin: chemin, genre: "highlight", couleur: couleur(a.couleur), texte: nil, presDe: nil,
                      sur: nil, rang: nil, date: iso.string(from: a.date), id: a.id)
        if a.estNote {
            l.note = a.note
            l.etatNote = a.traitee == nil ? "open" : "done"
        }
        switch a.type {
        case .surligne, .souligne:
            l.genre = a.type == .surligne ? "highlight" : "underline"
            if !exact.isEmpty { l.texte = String(exact.prefix(2000)) }
        case .encre:
            l.genre = "handwritten"
            switch a.ancre.media {
            case "diagramme": l.sur = "diagram"
            case "image": l.sur = "image"
            case "carte": l.sur = "map"
            default: break
            }
            if l.sur != nil {
                l.rang = a.ancre.rang.map { $0 + 1 }
            } else if !exact.isEmpty {
                l.presDe = exact.count > 120 ? String(exact.prefix(120)).trimmingCharacters(in: .whitespaces) + "…" : exact
            }
        }
        return l
    }

    nonisolated private static func couleur(_ c: Annotation.Couleur) -> String {
        switch c {
        case .jaune: return "yellow"
        case .vert: return "green"
        case .rose: return "pink"
        case .bleu: return "blue"
        }
    }

    // MARK: - La clé de chaque fichier, gardée tant qu'il ne change pas

    nonisolated private static let cache = CacheCles()

    private final class CacheCles: @unchecked Sendable {
        private let verrou = NSLock()
        private var gardees: [String: (modifie: Double, cle: String, ancienne: String?)] = [:]

        /// La clé des annotations du fichier, et celle d'avant la 1.5 s'il en a une autre. Un
        /// fichier de plus de 40 Mo n'est pas lu : ce n'est pas un document qu'on annote.
        func cles(_ url: URL, modifie: Double) -> (String, String?)? {
            verrou.lock()
            let g = gardees[url.path]
            verrou.unlock()
            if let g, g.modifie == modifie { return (g.cle, g.ancienne) }
            let taille = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            guard taille <= 40_000_000 else { return nil }
            var octets: Data?
            var erreur: NSError?
            NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &erreur) { u in
                octets = try? Data(contentsOf: u)
            }
            guard let octets else { return nil }
            let cle = IdentiteDocument.cle(fichier: url, octets: octets)
            let ancienne = IdentiteDocument.cleAncienne(fichier: url, octets: octets)
            verrou.lock()
            gardees[url.path] = (modifie, cle, ancienne)
            verrou.unlock()
            return (cle, ancienne)
        }
    }

    // MARK: - La page Markdown

    /// `.mdviewer/annotations.md`, dans la langue de l'app. `titres` : le titre de chaque document
    /// (l'index du coffre).
    nonisolated static func page(_ lignes: [Ligne], titres: [String: String], langue: String) -> String {
        let t = Textes.pour(langue)
        let documents = lignes.reduce(into: [String]()) { if $0.last != $1.chemin { $0.append($1.chemin) } }
        var s = CoffreExplique.marque + "\n# \(t.titre)\n\n"
        s += t.intro.replacingOccurrences(of: "{A}", with: String(lignes.count))
            .replacingOccurrences(of: "{D}", with: String(documents.count)) + "\n"
        var courant: String?
        for l in lignes {
            if l.chemin != courant {
                courant = l.chemin
                let titre = titres[l.chemin] ?? (l.chemin as NSString).lastPathComponent
                s += "\n## [\(echapper(titre))](<../\(l.chemin)>)\n\n`\(l.chemin)`\n\n"
            }
            s += "- " + description(l, t) + "\n"
        }
        return s
    }

    nonisolated private static func description(_ l: Ligne, _ t: Textes) -> String {
        let couleur: String
        switch l.couleur {
        case "green": couleur = t.vert
        case "pink": couleur = t.rose
        case "blue": couleur = t.bleu
        default: couleur = t.jaune
        }
        let jour = String(l.date.prefix(10))
        switch l.genre {
        case "highlight", "underline":
            let genre = l.genre == "highlight" ? t.surligne : t.souligne
            return "\(genre) (\(couleur)), \(jour)\(t.sep)" + t.citer(l.texte ?? "")
        default:
            var d = "\(t.manuscrite), \(jour)"
            switch l.sur {
            case "diagram": d += " — " + t.surDiagramme.replacingOccurrences(of: "{N}", with: String(l.rang ?? 1))
            case "image": d += " — " + t.surImage.replacingOccurrences(of: "{N}", with: String(l.rang ?? 1))
            case "map": d += " — " + t.surCarte.replacingOccurrences(of: "{N}", with: String(l.rang ?? 1))
            default: if let p = l.presDe { d += " — " + t.presDe.replacingOccurrences(of: "{T}", with: t.citer(p)) }
            }
            return d
        }
    }

    nonisolated private static func echapper(_ s: String) -> String {
        s.replacingOccurrences(of: "[", with: "\\[").replacingOccurrences(of: "]", with: "\\]")
            .replacingOccurrences(of: "\n", with: " ")
    }
}
