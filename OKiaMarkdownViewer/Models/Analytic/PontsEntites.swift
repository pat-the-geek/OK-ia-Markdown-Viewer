import Combine
import Foundation
import NaturalLanguage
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

    /// Une page qui montre un diagramme : ce qu'elle a demandé, et ce qu'on lui a envoyé en dernier.
    @MainActor
    private final class Abonne {
        weak var vue: WKWebView?
        let cle: String
        let noms: [String]
        /// Le type que donne le titre de la liste (« Organisations », « Places »…), pour les noms que
        /// l'analyse du coffre ne connaît pas encore.
        let genres: [String: TypeEntite]
        let langue: String
        let contexte: ContexteWikidata
        var dernier: String?
        init(vue: WKWebView?, cle: String, noms: [String], genres: [String: TypeEntite], langue: String, contexte: ContexteWikidata) {
            self.vue = vue; self.cle = cle; self.noms = noms; self.genres = genres; self.langue = langue; self.contexte = contexte
        }
    }

    @MainActor private static var abonnes: [Abonne] = []
    @MainActor private static var observation: AnyCancellable?
    /// Les noms dont la fiche est en cours de recherche (clé du cache) : deux pages, une recherche.
    @MainActor private static var enRecherche: Set<String> = []

    /// La réponse à la page (`fichesEntites` : {cle, entites, genres, texte}) — le lecteur comme le
    /// diaporama : les types d'emblée, puis les photos une fois chargées.
    ///
    /// Puis la page reste abonnée (Patrick, 6/12/2026 : « dès que les photos sont traitées on doit
    /// pouvoir visualiser les albums à jour immédiatement ») : les noms que personne ne connaît
    /// encore — un document tout neuf — se cherchent aussitôt dans Wikidata, et le diagramme se
    /// redessine avec leurs photos dès qu'elles arrivent, comme à chaque fois que l'analyse du coffre
    /// apprend quelque chose. Avant, il fallait rouvrir le document après l'analyse du coffre.
    @MainActor
    static func repondre(_ corps: Any, vue: WKWebView?) {
        guard let d = corps as? [String: Any], let cle = d["cle"] as? String, let entites = d["entites"] as? [String] else { return }
        let noms = Array(entites.prefix(60))
        let titres = d["genres"] as? [String] ?? []
        var genres: [String: TypeEntite] = [:]
        for (i, nom) in noms.enumerated() where i < titres.count {
            let t = LecteurRapportFornews.typeDuGenre(titres[i])
            if t != .autre { genres[nom] = t }
        }
        let texte = d["texte"] as? String ?? ""
        let reconnaisseur = NLLanguageRecognizer()
        reconnaisseur.processString(String(texte.prefix(4000)))
        let langue = reconnaisseur.dominantLanguage?.rawValue ?? "fr"
        let a = Abonne(vue: vue, cle: cle, noms: noms, genres: genres, langue: langue,
                       contexte: ContexteWikidata(textes: [texte]))
        // La page redemande (un nouveau rendu) : l'ancienne demande s'efface.
        abonnes.removeAll { $0.vue == nil || ($0.vue === vue && $0.cle == cle) }
        abonnes.append(a)
        if observation == nil {
            observation = AnalyseCoffre.partage.$entites
                .dropFirst()
                .debounce(for: .seconds(1), scheduler: RunLoop.main)
                .sink { _ in Task { @MainActor in await rafraichir() } }
        }
        Task { @MainActor in
            await servir(a, premiere: true)
            await chercherFiches(a)
        }
    }

    /// Chaque page encore ouverte reçoit ce qui a changé.
    @MainActor
    private static func rafraichir() async {
        abonnes.removeAll { $0.vue == nil }
        for a in abonnes { await servir(a, premiere: false) }
    }

    /// Les fiches de la page : la première fois, les types d'emblée puis les photos ; ensuite,
    /// seulement si quelque chose a changé.
    @MainActor
    private static func servir(_ a: Abonne, premiere: Bool) async {
        let types = types(a)
        guard !types.isEmpty else { return }
        func envoyer(_ f: [String: Fiche]) {
            guard let vue = a.vue,
                  let j = (try? JSONEncoder().encode(f)).flatMap({ String(data: $0, encoding: .utf8) }),
                  j != a.dernier else { return }
            a.dernier = j
            let c = (try? JSONEncoder().encode(a.cle)).flatMap { String(data: $0, encoding: .utf8) } ?? "\"\""
            vue.evaluateJavaScript("window.OKIA_ENTITES_GRAPHE && window.OKIA_ENTITES_GRAPHE.fiches(\(c), \(j));", completionHandler: nil)
        }
        if premiere { envoyer(fiches(types)) }
        guard types.values.contains(where: { $0.1 != nil }) else { envoyer(fiches(types)); return }
        // Une fois les photos chargées : un nom dont la photo n'a pas pu venir reprend un cercle
        // ordinaire, au lieu d'un grand rond vide.
        envoyer(fiches(types, images: await images(types), chargees: true))
    }

    /// Le type de chaque nom et l'adresse de sa photo : ce que l'analyse du coffre en sait, sinon le
    /// titre de la liste et le cache des fiches (`CacheEntites`, rempli aussi par `chercherFiches`).
    @MainActor
    private static func types(_ a: Abonne) -> [String: (TypeEntite, String?)] {
        let cles = Dictionary(a.noms.map { (EntiteDocument.cle($0), $0) }, uniquingKeysWith: { x, _ in x })
        var r: [String: (TypeEntite, String?)] = [:]
        for e in AnalyseCoffre.partage.entites {
            guard let nom = cles[e.id], r[nom] == nil else { continue }
            r[nom] = (e.entite.type, e.entite.image)
        }
        for nom in a.noms where r[nom]?.1 == nil {
            guard let t = r[nom]?.0 ?? a.genres[nom] else { continue }
            r[nom] = (t, ficheEnCache(nom, type: t, langue: a.langue).flatMap(\.image))
        }
        return r
    }

    /// La fiche d'un nom : celle que l'utilisateur a choisie, sinon celle du cache — ni refusée, ni
    /// « sans photo ».
    @MainActor
    private static func ficheEnCache(_ nom: String, type: TypeEntite, langue: String) -> (qid: String?, image: String?)? {
        let c = CorrectionsEntites.partage.correction(nom)
        if c?.sansFiche == true { return nil }
        if let f = c?.fiche { return (f.qid, c?.sansImage == true ? nil : f.image) }
        guard let r = CacheEntites.partage.resolution(nom, type: type, langue: langue) else { return nil }
        if let q = r.qid, c?.qidsRefuses.contains(q) == true { return nil }
        return (r.qid, c?.sansImage == true ? nil : r.image)
    }

    /// Les noms sans fiche ni réponse en cache se cherchent dans Wikidata — si l'utilisateur l'a
    /// accepté, comme l'analyse d'un document (`AnalyseEntites.completerParWikidata`) : seuls les
    /// noms partent, trois à la fois, trente au plus ; le diagramme se complète au fil des réponses.
    @MainActor
    private static func chercherFiches(_ a: Abonne) async {
        guard AnalyseCoffre.wikidataAcceptee, AchatAnalytic.partage.acces else { return }
        let connus = Dictionary(AnalyseCoffre.partage.entites.map { ($0.id, $0.entite) }, uniquingKeysWith: { x, _ in x })
        let types = types(a)
        var liste: [(String, TypeEntite, Bool, Set<String>)] = []
        for nom in a.noms {
            guard let (t, image) = types[nom], image == nil, EntiteDocument.sansArticle(nom).count > 2 else { continue }
            // Une fiche déjà trouvée, sans photo : Wikidata n'en a pas.
            if connus[EntiteDocument.cle(nom)]?.qid != nil { continue }
            let c = CorrectionsEntites.partage.correction(nom)
            guard c?.sansFiche != true, c?.fiche == nil,
                  CacheEntites.partage.resolution(nom, type: t, langue: a.langue) == nil else { continue }
            let cle = "\(a.langue)|\(t.rawValue)|\(EntiteDocument.cle(nom))"
            guard !enRecherche.contains(cle) else { continue }
            enRecherche.insert(cle)
            liste.append((nom, t, a.genres[nom] != nil || c?.type != nil, Set(c?.qidsRefuses ?? [])))
            if liste.count >= 30 { break }
        }
        guard !liste.isEmpty else { return }
        defer { for (nom, t, _, _) in liste { enRecherche.remove("\(a.langue)|\(t.rawValue)|\(EntiteDocument.cle(nom))") } }
        let resolveur = ResolveurWikidata(), langue = a.langue, contexte = a.contexte
        var retenues = 0
        await withTaskGroup(of: (String, TypeEntite, ResolutionEntite?).self) { groupe in
            var suivant = 0
            func lancer() {
                guard suivant < liste.count else { return }
                let (nom, t, fiable, refuses) = liste[suivant]; suivant += 1
                groupe.addTask {
                    let r = try? await resolveur.resoudre(nom, type: t, typeFiable: fiable, refuses: refuses,
                                                         langue: langue, contexte: contexte)
                    return (nom, t, r)
                }
            }
            for _ in 0..<3 { lancer() }
            var fait = 0, echecs = 0
            var servieLe = Date()
            while let (nom, t, r) = await groupe.next() {
                fait += 1
                if let r { CacheEntites.partage.retenir(r, nom: nom, type: t, langue: langue); retenues += 1 } else { echecs += 1 }
                // Wikidata muet dès le début (hors ligne, quota) : on s'arrête net.
                if echecs >= 5, echecs == fait { groupe.cancelAll(); break }
                if Date().timeIntervalSince(servieLe) >= 1.5 {
                    await servir(a, premiere: false)
                    servieLe = Date()
                }
                lancer()
            }
        }
        guard retenues > 0 else { return }
        await servir(a, premiere: false)
        // La galerie et les fiches du coffre profitent aussi de ce qui vient d'être appris.
        AnalyseCoffre.partage.rassembler()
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
