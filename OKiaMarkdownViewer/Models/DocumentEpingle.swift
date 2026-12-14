import AppIntents
import CryptoKit
import Foundation
import UIKit

/// 1.7 — Le widget « Document » (Patrick, 13/12/2026 : « Il faut un widget de grande taille où on
/// peut choisir le document et le garder sur le bureau, la plus grande taille possible par
/// plateforme ») : grand sur iPhone, très grand sur iPad et Mac. On choisit le document en
/// modifiant le widget ; il montre sa première page, rendue par le lecteur de md Viewer ; le
/// toucher l'ouvre.
///
/// Le widget ne lit pas le coffre (l'accès est à l'app) : l'app écrit dans le groupe partagé la
/// liste des documents (pour le choix) et, pour chaque document choisi dans un widget, sa page
/// rendue à la taille du widget (`DocumentsEpingles.mettreAJour`, dans l'app). Ce fichier est
/// compilé dans l'app et dans le widget.
enum DocumentsEpingles {
    static let kind = "DocumentEpingle"

    /// La liste des documents du coffre, pour le choix : le chemin, le titre, le dossier, la date.
    struct Liste: Codable {
        struct Entree: Codable, Hashable {
            var chemin: String
            var titre: String
            var dossier: String
            var date: Date
        }
        var maj: Date
        var documents: [Entree]
    }

    /// La page rendue d'un document, pour une taille de widget.
    struct Page: Codable, Equatable {
        var image: String
        var titre: String
        /// La modification du document quand la page a été rendue : une autre, la page se refait.
        var modifie: Date
    }

    /// Les deux tailles : grand (iPhone) et très grand (iPad, Mac). La page se rend à leur rapport,
    /// en points CSS, puis en pixels assez nombreux pour un écran Retina.
    enum Taille: String, Codable, CaseIterable {
        case grand, tresGrand
        var page: CGSize { self == .grand ? CGSize(width: 440, height: 462) : CGSize(width: 900, height: 414) }
        /// Pas plus que le widget en pixels : WidgetKit refuse une image plus grande que lui.
        var pixels: CGFloat { self == .grand ? 1000 : 1360 }
    }

    static var dossier: URL? { InstantaneDocuments.dossier }
    static var fichierListe: URL? { dossier?.appendingPathComponent("md-viewer-widget-liste.json") }
    static var fichierPages: URL? { dossier?.appendingPathComponent("md-viewer-widget-pages.json") }
    static var dossierPages: URL? { dossier?.appendingPathComponent("md-viewer-widget-pages", isDirectory: true) }

    static func cle(_ chemin: String, _ taille: Taille) -> String {
        SHA256.hash(data: Data("\(chemin)|\(taille.rawValue)".utf8)).prefix(10).map { String(format: "%02x", $0) }.joined()
    }

    static func lireListe() -> Liste? { lire(fichierListe) }
    static func lirePages() -> [String: Page] { lire(fichierPages) ?? [:] }

    static func page(_ chemin: String, _ taille: Taille) -> (Page, UIImage)? {
        guard let p = lirePages()[cle(chemin, taille)],
              let u = dossierPages?.appendingPathComponent(p.image),
              let image = UIImage(contentsOfFile: u.path) else { return nil }
        return (p, image)
    }

    /// Le lien qui ouvre le document dans md Viewer.
    static func lien(_ chemin: String) -> URL? {
        URL(string: "mdviewer://coffre/" + (chemin.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? chemin))
    }

    static func lire<T: Decodable>(_ f: URL?) -> T? {
        guard let f, let d = try? Data(contentsOf: f) else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(T.self, from: d)
    }

    @discardableResult
    static func ecrire<T: Encodable>(_ v: T, _ f: URL?) -> Bool {
        guard let f else { return false }
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        guard let d = try? enc.encode(v) else { return false }
        if let ancien = try? Data(contentsOf: f), ancien == d { return false }
        return (try? d.write(to: f, options: .atomic)) != nil
    }
}

// MARK: - Le choix du document

/// Un document du coffre, tel que le widget le propose.
struct DocumentEpingleEntity: AppEntity, Identifiable {
    /// Son chemin depuis la racine du coffre.
    let id: String
    let titre: String
    let dossier: String

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Document" }
    static var defaultQuery = DocumentsEpinglesQuery()

    var displayRepresentation: DisplayRepresentation {
        // Le dossier aussi en synonyme : le filtre du choix, pendant la frappe, le trouve peut-être.
        DisplayRepresentation(title: "\(titre)", subtitle: "\(dossier)", image: nil,
                              synonyms: dossier.isEmpty ? [] : ["\(dossier)"])
    }

    init(_ e: DocumentsEpingles.Liste.Entree) { id = e.chemin; titre = e.titre; dossier = e.dossier }
}

/// La liste que l'app a écrite : les plus récents d'abord, une recherche dans les titres.
struct DocumentsEpinglesQuery: EntityStringQuery {
    private func tous() -> [DocumentsEpingles.Liste.Entree] { DocumentsEpingles.lireListe()?.documents ?? [] }

    func entities(for identifiers: [String]) async throws -> [DocumentEpingleEntity] {
        let connus = Dictionary(tous().map { ($0.chemin, $0) }, uniquingKeysWith: { a, _ in a })
        // Un document renommé ou parti garde son nom dans le widget, d'après son chemin.
        return identifiers.map { id in
            connus[id].map(DocumentEpingleEntity.init)
                ?? DocumentEpingleEntity(.init(chemin: id, titre: ((id as NSString).lastPathComponent as NSString).deletingPathExtension,
                                               dossier: (id as NSString).deletingLastPathComponent, date: .distantPast))
        }
    }

    /// Tout le coffre (la liste de l'app en garde 5 000), les plus récents d'abord. Patrick, 14/12/2026 :
    /// « Il manque la recherche de documents pour le widget » — pendant la frappe, le choix du widget
    /// ne filtre que ce qu'on lui a proposé, par titre : limité aux 60 plus récents, il ne trouvait
    /// pas les autres (« Aucune option disponible »). `entities(matching:)` ne sert qu'à la touche
    /// Rechercher du clavier.
    func suggestedEntities() async throws -> [DocumentEpingleEntity] {
        tous().map(DocumentEpingleEntity.init)
    }

    func entities(matching string: String) async throws -> [DocumentEpingleEntity] {
        let plier = { (t: String) in t.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
        let cherche = plier(string)
        return tous().filter { plier($0.titre).contains(cherche) || plier($0.dossier).contains(cherche) }
            .prefix(500).map(DocumentEpingleEntity.init)
    }
}

/// Ce qu'on règle en modifiant le widget : le document.
struct ChoisirDocumentWidget: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Document"
    static var description = IntentDescription("Le document que le widget montre.")

    @Parameter(title: "Document")
    var document: DocumentEpingleEntity?

    init() {}
}
