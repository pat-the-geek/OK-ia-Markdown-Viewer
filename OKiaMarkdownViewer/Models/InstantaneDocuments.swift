import Foundation
import UIKit

/// 1.7 (2 bis) — Ce que montrent les widgets « Dernier document ajouté » et « Documents récents » :
/// écrit par l'app dans le groupe qu'elle partage déjà (`group.ai.fornews.native`), lu par le
/// widget. Des titres, des premières lignes, des dates, de petites vignettes et le lien qui rouvre
/// chaque document dans md Viewer : rien d'autre ne sort de l'app. Ce fichier est compilé dans l'app
/// et dans le widget.
struct InstantaneDocuments: Codable, Equatable {
    struct Document: Codable, Equatable, Hashable {
        var titre: String
        /// Les premières lignes, en texte simple ; 1.7 : avec du code ou un prompt, en lignes, ses blocs
        /// entre leurs clôtures (`ColorationExtrait.extrait` les colore).
        var extrait: String
        /// Ajouté au coffre (le dernier ajouté), ou ouvert (un récent).
        var date: Date
        /// Le lien qui le rouvre dans md Viewer (`mdviewer://coffre/…`, `mdviewer://recent?id=…`).
        var lien: String
        /// Sa vignette, si le document a une image : un fichier du dossier des vignettes.
        var image: String?
    }

    /// Quand l'app l'a écrit.
    var maj: Date
    /// Le dernier document arrivé dans le coffre.
    var dernierAjoute: Document?
    /// Les derniers documents ouverts, du plus récent au plus ancien.
    var recents: [Document]

    static let groupe = "group.ai.fornews.native"

    static var dossier: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupe)
    }
    static var fichier: URL? { dossier?.appendingPathComponent("md-viewer-documents.json") }
    /// Les vignettes des documents, une petite image par document montré.
    static var dossierImages: URL? { dossier?.appendingPathComponent("md-viewer-vignettes", isDirectory: true) }

    static func lire() -> InstantaneDocuments? {
        guard let f = fichier, let d = try? Data(contentsOf: f) else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(InstantaneDocuments.self, from: d)
    }

    /// Écrit, si quelque chose a changé. Rend vrai s'il a écrit.
    @discardableResult
    func ecrire() -> Bool {
        guard let f = Self.fichier else { return false }
        var ancien = Self.lire()
        ancien?.maj = maj
        guard ancien != self else { return false }
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        guard let d = try? enc.encode(self) else { return false }
        return (try? d.write(to: f, options: .atomic)) != nil
    }

    /// La vignette d'un document, lue dans le dossier des vignettes.
    static func image(_ d: Document) -> UIImage? {
        guard let nom = d.image, let u = dossierImages?.appendingPathComponent(nom) else { return nil }
        return UIImage(contentsOfFile: u.path)
    }

    /// Pour l'aperçu de la galerie des widgets.
    static let exemple = InstantaneDocuments(
        maj: Date(),
        dernierAjoute: Document(titre: "Veille du 8 décembre", extrait: "Trois sujets cette semaine : les puces, le climat et la musique.",
                                date: Date().addingTimeInterval(-3600), lien: "mdviewer://", image: nil),
        recents: [
            Document(titre: "Réunion du lundi", extrait: "Ordre du jour, décisions, suites.", date: Date(), lien: "mdviewer://", image: nil),
            Document(titre: "Fiche de lecture", extrait: "Auteur, idées, citations.", date: Date().addingTimeInterval(-7200), lien: "mdviewer://", image: nil),
            Document(titre: "Budget 2027", extrait: "Loyer, courses, loisirs.", date: Date().addingTimeInterval(-86_400), lien: "mdviewer://", image: nil),
        ])
}
