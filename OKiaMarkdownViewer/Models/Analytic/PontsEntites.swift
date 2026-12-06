import Foundation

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
