import Foundation
import SwiftUI
import UIKit
import WebKit

/// 1.6 — Les ponts entre les constellations du diagramme des entités (`Web/entites-graphe.js`).
///
/// Dans un document, deux noms ne se lient que s'ils sont cités dans un même paragraphe : un rapport
/// qui parle de Genève et de l'ONU, puis de Zurich et de l'EPFZ, dessine deux grappes sans lien
/// (Patrick, 6/12/2026 : « pourquoi est-ce qu'il n'y a pas de lien entre les constellations, je pense
/// qu'on peut les rechercher »). Deux sources, déjà sur l'appareil — rien ne part vers Wikidata ni
/// vers le modèle :
/// - **Wikidata** : la description courte d'une fiche qui cite un autre nom du diagramme (« ville de
///   Suisse » relie Genève à la Suisse) ; un fait sûr, l'étiquette est la description.
/// - **Le coffre** : deux noms cités ensemble dans d'AUTRES documents du coffre (les « Souvent
///   avec » des fiches). Le document ouvert ne compte pas : tous ses noms y sont ensemble.
/// La page ne garde que les ponts qui relient deux grappes, les sûrs d'abord, puis les plus forts.
enum PontsEntites {
    struct Pont: Codable {
        let a: String
        let b: String
        /// « wikidata » ou « coffre ».
        let sorte: String
        /// Les documents du coffre que les deux partagent (0 pour un pont Wikidata).
        let n: Int
        /// La force d'un pont du coffre : documents communs rapportés à la présence de chacun.
        let force: Double
        /// La description Wikidata qui fait le pont ; vide pour un pont du coffre.
        let r: String
    }

    @MainActor
    static func ponts(entites: [String]) -> [Pont] {
        let noms = Array(entites.prefix(60))
        guard noms.count >= 2 else { return [] }
        let analyse = AnalyseCoffre.partage
        let cles = noms.map { EntiteDocument.cle($0) }
        let ici = Dictionary(cles.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        var ponts: [Pont] = []

        // Wikidata : la description d'un nom qui en cite un autre, en mots entiers.
        var descriptions: [String: String] = [:]
        for e in analyse.entites where ici[e.id] != nil {
            if let d = e.entite.description, !d.isEmpty { descriptions[e.id] = d }
        }
        var vus = Set<String>()
        for (i, ca) in cles.enumerated() {
            guard let d = descriptions[ca] else { continue }
            let plie = " " + plier(d) + " "
            for (j, cb) in cles.enumerated() where j != i && cb.count >= 3 {
                guard plie.contains(" " + plier(cb) + " ") else { continue }
                let k = [ca, cb].sorted().joined(separator: "\u{1F}")
                guard vus.insert(k).inserted else { continue }
                ponts.append(Pont(a: noms[i], b: noms[j], sorte: "wikidata", n: 0, force: 1, r: d))
            }
        }

        // Le coffre : les documents de chaque nom, sans le document ouvert (celui, ou ceux, dont
        // les entités portent presque tous les noms du diagramme).
        var docs = [Set<String>](repeating: [], count: noms.count)
        let seuil = noms.count >= 4 ? Int((Double(noms.count) * 0.8).rounded(.up)) : Int.max
        for (id, doc) in analyse.index {
            var presents: [Int] = []
            var dejaVu = Set<Int>()
            for e in doc.entites where !e.source {
                if let k = ici[e.id], dejaVu.insert(k).inserted { presents.append(k) }
            }
            if presents.isEmpty || presents.count >= seuil { continue }   // seuil : le document ouvert, ou sa copie
            for k in presents { docs[k].insert(id) }
        }
        for a in 0..<noms.count where !docs[a].isEmpty {
            for b in (a + 1)..<noms.count where !docs[b].isEmpty {
                let communs = docs[a].intersection(docs[b]).count
                guard communs > 0 else { continue }
                let k = [cles[a], cles[b]].sorted().joined(separator: "\u{1F}")
                guard !vus.contains(k) else { continue }
                let force = Double(communs) / (Double(docs[a].count) * Double(docs[b].count)).squareRoot()
                ponts.append(Pont(a: noms[a], b: noms[b], sorte: "coffre", n: communs, force: force, r: ""))
            }
        }
        return ponts
    }

    /// Sans casse ni accents, la ponctuation et les apostrophes en espaces : « siège de l’ONU, » →
    /// « siege de l onu », où « onu » se retrouve en mot entier.
    private static func plier(_ s: String) -> String {
        let f = s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        return String(f.map { $0.isLetter || $0.isNumber ? $0 : " " })
            .split(separator: " ").joined(separator: " ")
    }
}

/// 1.6 — Ce que le diagramme des entités montre de chaque nom (Patrick, 6/12/2026 : « peut-on
/// zoomer dans le diagramme. agrandir le cercle des entités et y mettre leur image ? », puis
/// « utiliser des couleurs par type d'entités ») : le type que l'analyse connaît, à la couleur de
/// l'app (celle du graphe du coffre et des fiches), son libellé, et la photo de la fiche — rognée en
/// carré sur son point fort (`Cadrage`), petite, en JPEG. Tout vient de l'appareil : l'analyse, et
/// le cache des photos (`CacheImagesEntites`), qui ne va chercher sur Commons que ce qu'il n'a pas.
enum FichesDiagramme {
    struct Fiche: Encodable {
        var type: String
        var rgb: String
        var libelle: String
        /// Le nom a une photo dans sa fiche : la page lui réserve un cercle plus grand d'emblée,
        /// avant que l'image n'arrive (sans cela, elle n'avait nulle part où la poser — build 242).
        var photo: Bool
        var image: String?
    }

    /// La réponse à la page (`fichesEntites` : {cle, entites}) — le lecteur comme le diaporama : les
    /// types d'emblée, puis les photos une fois chargées.
    @MainActor
    static func repondre(_ corps: Any, vue: WKWebView?) {
        guard let d = corps as? [String: Any], let cle = d["cle"] as? String, let entites = d["entites"] as? [String] else { return }
        weak var vue = vue
        Task { @MainActor in
            let types = types(entites: entites)
            guard !types.isEmpty else { return }
            let c = (try? JSONEncoder().encode(cle)).flatMap { String(data: $0, encoding: .utf8) } ?? "\"\""
            func envoyer(_ f: [String: Fiche]) {
                guard let j = (try? JSONEncoder().encode(f)).flatMap({ String(data: $0, encoding: .utf8) }) else { return }
                vue?.evaluateJavaScript("window.OKIA_ENTITES_GRAPHE && window.OKIA_ENTITES_GRAPHE.fiches(\(c), \(j));", completionHandler: nil)
            }
            envoyer(fiches(types))
            guard types.values.contains(where: { $0.1 != nil }) else { return }
            // Une fois les photos chargées : un nom dont la photo n'a pas pu venir reprend un cercle
            // ordinaire, au lieu d'un grand rond vide.
            envoyer(fiches(types, images: await images(types), chargees: true))
        }
    }

    /// Le type de chaque nom connu de l'analyse, et l'adresse de sa photo.
    @MainActor
    static func types(entites: [String]) -> [String: (TypeEntite, String?)] {
        let cles = Dictionary(entites.prefix(60).map { (EntiteDocument.cle($0), $0) }, uniquingKeysWith: { a, _ in a })
        var r: [String: (TypeEntite, String?)] = [:]
        for e in AnalyseCoffre.partage.entites {
            guard let nom = cles[e.id], r[nom] == nil else { continue }
            r[nom] = (e.entite.type, e.entite.image)
        }
        return r
    }

    /// La couleur d'un type, en clair (« 0,122,255 ») : la page n'a pas les couleurs du système.
    static func rgb(_ t: TypeEntite) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(t.couleur).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)).getRed(&r, green: &g, blue: &b, alpha: &a)
        return "\(Int(r * 255)),\(Int(g * 255)),\(Int(b * 255))"
    }

    /// Les fiches, sans les photos (d'emblée) ou avec (une fois chargées).
    @MainActor
    static func fiches(_ types: [String: (TypeEntite, String?)], images: [String: String] = [:],
                       chargees: Bool = false) -> [String: Fiche] {
        var r: [String: Fiche] = [:]
        for (nom, (t, adresse)) in types {
            let photo = chargees ? images[nom] != nil : adresse != nil
            r[nom] = Fiche(type: t.rawValue, rgb: rgb(t), libelle: tr(t.libelle), photo: photo, image: images[nom])
        }
        return r
    }

    /// Les photos des noms qui en ont une, en adresses data: — 160 pixels de côté.
    static func images(_ types: [String: (TypeEntite, String?)]) async -> [String: String] {
        await withTaskGroup(of: (String, String?).self) { groupe in
            for (nom, (_, adresse)) in types {
                guard let adresse else { continue }
                groupe.addTask {
                    guard let image = await CacheImagesEntites.partage.image(adresse) else { return (nom, nil) }
                    let point = await Cadrage.calculer(image, cle: adresse)
                    return (nom, vignette(image, point: point))
                }
            }
            var r: [String: String] = [:]
            for await (nom, d) in groupe { if let d { r[nom] = d } }
            return r
        }
    }

    /// Un carré centré sur le point fort, sur fond blanc (un logo transparent), en JPEG.
    private static func vignette(_ image: UIImage, point: CGPoint) -> String? {
        let cote: CGFloat = 160
        let w = image.size.width, h = image.size.height
        guard w > 0, h > 0 else { return nil }
        let echelle = cote / min(w, h)
        let tw = w * echelle, th = h * echelle
        let x = min(0, max(cote - tw, cote / 2 - point.x * tw))
        let y = min(0, max(cote - th, cote / 2 - point.y * th))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let rendu = UIGraphicsImageRenderer(size: CGSize(width: cote, height: cote), format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: cote, height: cote))
            image.draw(in: CGRect(x: x, y: y, width: tw, height: th))
        }
        return rendu.jpegData(compressionQuality: 0.8).map { "data:image/jpeg;base64," + $0.base64EncodedString() }
    }
}
