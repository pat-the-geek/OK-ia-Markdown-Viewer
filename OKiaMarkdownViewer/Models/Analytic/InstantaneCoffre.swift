import Foundation

/// 1.6 — Ce que montre le widget du point de la semaine (TACHES-1.6.md, « Dix fonctions de plus »,
/// point 10) : écrit par l'app dans le groupe qu'elle partage déjà (`group.ai.fornews.native`), lu par
/// le widget. Des titres, des noms et des nombres : rien d'autre ne sort de l'app. Ce fichier est
/// compilé dans l'app et dans le widget.
struct InstantaneCoffre: Codable, Equatable {
    struct Suivi: Codable, Equatable {
        var nom: String
        var nouveaux: Int
    }

    /// Quand l'app l'a écrit.
    var maj: Date
    /// Le début de la période (la dernière visite du point de la semaine).
    var depuis: Date
    /// Les documents entrés depuis.
    var nouveaux: Int
    /// Les trois plus récents.
    var titres: [String]
    /// Les noms qui ressortent (nouveaux ou en hausse), quatre au plus.
    var noms: [String]
    /// Les noms suivis et leurs nouveaux documents depuis.
    var suivis: [Suivi]

    static let groupe = "group.ai.fornews.native"

    static var fichier: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupe)?
            .appendingPathComponent("md-viewer-point-semaine.json")
    }

    static func lire() -> InstantaneCoffre? {
        guard let f = fichier, let d = try? Data(contentsOf: f) else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(InstantaneCoffre.self, from: d)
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

    /// Pour l'aperçu de la galerie des widgets.
    static let exemple = InstantaneCoffre(
        maj: Date(), depuis: Date().addingTimeInterval(-5 * 86_400), nouveaux: 12,
        titres: ["Veille IA — 30 novembre", "Marchés et franc suisse", "Conseil fédéral : la semaine"],
        noms: ["Nvidia", "Conseil fédéral", "Genève"],
        suivis: [Suivi(nom: "Elon Musk", nouveaux: 2)])
}
