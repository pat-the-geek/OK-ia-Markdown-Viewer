import Foundation
import SwiftUI

// Option Analytic (1.4) — l'analyse d'un document, dans l'ordre voulu par Patrick : ce que le
// document donne d'abord (rapport fornews), puis la détection dans le texte, puis — seulement si
// l'utilisateur l'a accepté — Wikidata pour ce qui manque. Le cache des réponses évite de
// redemander deux fois la même entité.

/// L'identité que md Viewer présente à Wikimedia. Le nom est celui qu'attend la copie de
/// `URLSessionWikimediaClient` (fornews) ; la valeur est la nôtre. Wikimedia exige un User-Agent
/// qui nomme l'application et un contact : sans lui, l'API répond 403.
let fornewsUserAgent = "md Viewer/1.4 (https://ok-ia.ch/mdviewer/; patrick@ok-ia.ch)"

/// Le choix de l'utilisateur sur Wikidata — décision de Patrick du 25/10/2026 : proposée, jamais
/// imposée. Tant qu'il n'a pas répondu, rien ne part.
enum ConsentementWikidata: String {
    case jamaisDemande = ""
    case accepte = "oui"
    case refuse = "non"

    static let cle = "okia.analytic.wikidata"
}

/// Ce que Wikidata a répondu pour un nom. `qid == nil` : rien de fiable — on le retient aussi, pour
/// ne pas redemander à chaque ouverture ; la réponse vieillit au bout de 30 jours.
struct ResolutionEntite: Codable, Sendable, Equatable {
    var qid: String?
    var libelle: String?
    var description: String?
    var image: String?
    var latitude: Double?
    var longitude: Double?
    var type: TypeEntite?
    var date: Date

    static let duree: TimeInterval = 30 * 24 * 3600
    var perimee: Bool { Date().timeIntervalSince(date) > Self.duree }
}

/// Le cache des résolutions, sur l'appareil. Clé : langue, type et nom plié. Partagé entre les
/// appareils par CloudKit (`SynchroICloud`), qui fusionne les caches.
@MainActor
final class CacheEntites {
    static let partage = CacheEntites()

    private var entrees: [String: ResolutionEntite] = [:]
    private let fichier: URL
    private var aEcrire = false

    init(fichier: URL? = nil) {
        let dossier = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                     appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        // « v2 » : le choix de fiche a changé le 25/10/2026 (B90) — les réponses de l'ancien choix
        // (NASA → filiale de Saxe-Anhalt) seraient restées trente jours. « v3 » (1/12/2026) : le
        // document départage les homonymes (`ContexteWikidata`) — Redmond (Utah) serait resté.
        var defaut = dossier.appendingPathComponent("Analytic/\(Self.nomFichier).json")
        #if DEBUG
        // Les captures (OKIA_DEMO) ont leur propre cache : celui de l'utilisateur reste intact.
        if let demo = ModeDemo.dossier { defaut = demo.appendingPathComponent("Analytic/\(Self.nomFichier).json") }
        #endif
        self.fichier = fichier ?? defaut
        if let data = try? Data(contentsOf: self.fichier),
           let lues = try? JSONDecoder().decode([String: ResolutionEntite].self, from: data) {
            entrees = lues
        }
        reprendreLaV4()
        relireLesLieuxDouteux()
    }

    /// 1.6, build 233 — Une personne ou une organisation que la règle des lieux avait rangée parmi
    /// les lieux quand Wikidata ne rendait pas les classes des fiches : relue une fois, avec la règle
    /// corrigée (`ResolveurWikidata.resoudre`).
    private func relireLesLieuxDouteux() {
        let defauts = UserDefaults.standard
        let cleFaite = "okia.cacheEntites.lieuxDouteux"
        guard !defauts.bool(forKey: cleFaite) else { return }
        defauts.set(true, forKey: cleFaite)
        let avant = entrees.count
        entrees = entrees.filter { cle, r in
            let genre = cle.split(separator: "|", maxSplits: 2).dropFirst().first.map(String.init) ?? ""
            let devenuLieu = r.type == .loc || r.type == .gpe
            return !((genre == TypeEntite.person.rawValue || genre == TypeEntite.org.rawValue) && devenuLieu)
        }
        if entrees.count != avant { ecrire(signaler: false) }
    }

    /// 1.6, build 232 — Le passage à la v5 (build 230) jetait toutes les fiches, et leurs photos :
    /// la galerie restait vide le temps de tout relire, des heures pour un grand coffre (Patrick,
    /// 1/12/2026, capture de la galerie du Duo : « Images disparues »). Les fiches de la v4 sont
    /// reprises, une fois, sauf celles que la règle nouvelle peut changer : les lieux d'un seul mot
    /// (« Chine », un pays au nom court) et les réponses « aucune fiche » (San José), qui se relisent.
    private func reprendreLaV4() {
        let defauts = UserDefaults.standard
        let cleFaite = "okia.cacheEntites.repriseV4"
        guard !defauts.bool(forKey: cleFaite) else { return }
        defauts.set(true, forKey: cleFaite)
        let ancien = fichier.deletingLastPathComponent().appendingPathComponent("entites-v4.json")
        guard let data = try? Data(contentsOf: ancien),
              let lues = try? JSONDecoder().decode([String: ResolutionEntite].self, from: data) else { return }
        var reprises = 0
        for (cle, r) in lues where entrees[cle] == nil && Self.garderDeLaV4(cle: cle, r) {
            entrees[cle] = r
            reprises += 1
        }
        // Sans signaler à iCloud pendant l'initialisation du cache ; la synchronisation suivra.
        if reprises > 0 { ecrire(signaler: false) }
    }

    nonisolated static func garderDeLaV4(cle: String, _ r: ResolutionEntite) -> Bool {
        guard r.qid != nil else { return false }
        let morceaux = cle.split(separator: "|", maxSplits: 2).map(String.init)
        guard morceaux.count == 3 else { return false }
        let (type, nom) = (morceaux[1], morceaux[2])
        // Un lieu d'un seul mot décrit comme une région, un territoire, un ensemble historique : peut-être
        // un pays au nom court, que la règle nouvelle (`ChoixWikidata.etatSouverain`) préfère — « Chine »,
        // région culturelle. Les villes et les pays (Berlin, Zurich) gardent leur fiche et leur photo.
        if type == TypeEntite.gpe.rawValue || type == TypeEntite.loc.rawValue, !nom.contains(" ") {
            // Les six premiers mots : une description longue (un extrait de Wikipédia) parle souvent d'une
            // région plus loin (« Rome est la capitale de l'Italie… au centre de la région… »).
            let mots = Set(KeywordMatcher.normalize(r.description ?? "").split { !$0.isLetter }.prefix(6).map(String.init))
            if r.description == nil || !mots.isDisjoint(with: motsDeRegion) { return false }
        }
        return true
    }

    nonisolated static let motsDeRegion: Set<String> = ["region", "culturelle", "historique", "geographique",
                                                         "territoire", "continentale", "ancien", "ancienne",
                                                         "cultural", "historical", "geographical", "territory"]

    /// Le nom du fichier du cache, et de son enregistrement iCloud : un cache d'une version
    /// précédente, reçu d'un autre appareil, n'y est pas fusionné (`SynchroICloud`).
    /// « v4 » (1/12/2026, build 226) : la règle du contexte durcie — la v3 avait rangé Washington
    /// parmi les villages du Sussex et la Chine en république de 1912.
    /// v5 (1.6, build 230) : la Chine, le Congrès et les noms à chiffres se relisent.
    /// v6 (1.7, build 288) : le contexte ne départage plus qu'à 2 points d'écart (Lugano gardait le
    /// lac, le CICR son bâtiment), et une personne trouvée par un alias reste une personne (Henri
    /// Dunant devenait un arrêt de bus) : les fiches se cherchent à nouveau, une fois.
    nonisolated static let nomFichier = "entites-v6"

    static func cle(_ nom: String, type: TypeEntite, langue: String) -> String {
        "\(langue)|\(type.rawValue)|\(EntiteDocument.cle(nom))"
    }

    /// Ce que fornews a résolu d'abord (`EntitesDeFornews`, fornews 1.7.4) : il a choisi la fiche
    /// avec le contexte de ses articles, nous avec le nom seul — « Andrei Vorobyov » y est le
    /// politicien, pas le footballeur homonyme. Sa réponse n'est pas retenue ici : elle reste à
    /// jour avec son cache.
    func resolution(_ nom: String, type: TypeEntite, langue: String) -> ResolutionEntite? {
        let r = entrees[Self.cle(nom, type: type, langue: langue)].flatMap { $0.perimee ? nil : $0 }
        guard var f = EntitesDeFornews.partage.resolution(nom, type: type, langue: langue) else { return r }
        // fornews écrit dans une autre langue : la description, s'il y en a une, vient de la nôtre.
        if f.description == nil, r?.qid == f.qid { f.description = r?.description }
        return f
    }

    func retenir(_ r: ResolutionEntite, nom: String, type: TypeEntite, langue: String) {
        entrees[Self.cle(nom, type: type, langue: langue)] = r
        guard !aEcrire else { return }
        aEcrire = true
        // Une écriture par salve, pas une par entité.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.ecrire() }
    }

    func vider() {
        entrees = [:]
        try? FileManager.default.removeItem(at: fichier)
    }

    /// Le cache d'un autre appareil (`SynchroICloud`) : chaque fiche la plus récente l'emporte.
    /// Rend vrai si ce cache-ci avait des fiches que l'autre n'a pas — il est alors à renvoyer.
    func fusionner(_ data: Data) -> Bool {
        guard let distantes = try? JSONDecoder().decode([String: ResolutionEntite].self, from: data) else { return false }
        var ajoutsLocaux = false
        for (cle, locale) in entrees where (distantes[cle]?.date ?? .distantPast) < locale.date { ajoutsLocaux = true }
        for (cle, distante) in distantes where (entrees[cle]?.date ?? .distantPast) < distante.date {
            entrees[cle] = distante
        }
        ecrire(signaler: ajoutsLocaux)
        return ajoutsLocaux
    }

    var nombre: Int { entrees.count }

    private func ecrire(signaler: Bool = true) {
        aEcrire = false
        try? FileManager.default.createDirectory(at: fichier.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(entrees) { try? data.write(to: fichier, options: .atomic) }
        if signaler { SynchroICloud.partage.signaler() }
    }
}

/// La résolution d'un nom par Wikidata, avec les règles de choix de fornews (`WikimediaService`,
/// copié dans `Fornews/`) : on écarte un candidat de nature impossible (« Nasa » → un genre de
/// plantes), on n'épingle pas un pays sur sa moyenne, et l'on s'abstient plutôt que de se tromper.
/// Seul le NOM part, jamais le document, ni son titre, ni le contexte de la phrase.
struct ResolveurWikidata: Sendable {
    let service = WikimediaService(client: URLSessionWikimediaClient())

    /// Une description qui n'en est pas une : le résumé Wikipédia rend parfois une adresse.
    static func descriptionLisible(_ d: String?) -> String? {
        guard let d = d?.trimmingCharacters(in: .whitespacesAndNewlines), !d.isEmpty,
              d.range(of: #"^(?:https?://|www\.)\S*$"#, options: .regularExpression) == nil else { return nil }
        return d
    }

    /// La suite de `WikimediaService.enrichirInterne` dans fornews (description, image, position,
    /// genre corrigé), sans le modèle SwiftData, et avec un choix fait pour le nom seul.
    /// `typeFiable` : le type vient du document (le genre d'un rapport fornews) — « la CIA » ne
    /// rend plus l'aéroport de Rome-Ciampino. Pour une détection, le type de Wikidata corrige au
    /// contraire celui de `NLTagger`.
    /// `refuses` : les fiches que l'utilisateur a écartées pour ce nom (« ce n'est pas la bonne »).
    /// `contexte` : les mots du ou des documents qui citent le nom, pour départager des homonymes
    /// (`ContexteWikidata`) ; ils restent sur l'appareil.
    func resoudre(_ nomDuDocument: String, type: TypeEntite, typeFiable: Bool = false,
                  refuses: Set<String> = [], langue: String,
                  contexte: ContexteWikidata = .vide) async throws -> ResolutionEntite {
        let nom = EntiteDocument.sansArticle(nomDuDocument)
        let candidats = try await service.client.rechercher(nom, langue: langue).filter { !refuses.contains($0.id) }
        // Une personne ou une organisation de la détection dont le nom désigne un lieu : c'est un
        // lieu, sauf si une fiche du bon genre, plus ancienne, porte ce nom même. « Schloss Chillon »
        // n'est pas une personne ; « Alps » (Q1286) n'est pas le Musée alpin « ALPS » (Q452375) ;
        // « Amazon » reste l'entreprise, aucun lieu ne s'appelant exactement ainsi (31/10/2026).
        // Un mot seul pris pour une personne reste ce qu'il est : « Lagos » (des lacs, en espagnol)
        // devenait la ville du Nigeria, « Laghi » une commune italienne.
        // 1.6 : un « lieu » sans classe connue (Wikidata n'a pas rendu ses P31, il freinait) n'en est
        // pas un — et si c'est la fiche même de la personne, elle reste une personne (« Angela Merkel »
        // rangée parmi les lieux, sa propre fiche Q567 passant pour un lieu, 1/12/2026).
        if !typeFiable, type == .org || (type == .person && nom.contains(" ")),
           let lieu = contexte.choisir(ChoixWikidata.candidats(candidats, nom: nom, type: .loc, typeFiable: false), nom: nom),
           !lieu.instanceOf.isEmpty {
            let choix = ChoixWikidata.candidats(candidats, nom: nom, type: type, typeFiable: false).first
            // Le nom même de la fiche : son libellé, ou l'alias par lequel la recherche l'a trouvée.
            // « Henri Dunant » est un alias de « Henry Dunant » (Q12091) : sur le seul libellé, l'arrêt
            // de bus « Henri Dunant » à Paris passait pour le vrai porteur du nom, et l'humaniste
            // devenait un lieu (tests MCP du 10/12/2026).
            let cle = KeywordMatcher.normalize(nom)
            let garde = choix.map { c in
                c.id == lieu.id
                    || ((KeywordMatcher.normalize(c.label) == cle || KeywordMatcher.normalize(c.matchText ?? "") == cle)
                        && ChoixWikidata.numero(c) < ChoixWikidata.numero(lieu))
            } ?? false
            if !garde {
                var r = try await fiche(lieu, type: .loc, langue: langue)
                r.type = r.type ?? .loc
                return r
            }
        }
        // Le nom seul : la fiche la plus ancienne dont le nom correspond et dont le genre tient
        // (`ChoixWikidata`) ; sinon, on s'abstient. Le choix de fornews, fait pour des articles
        // avec leur contexte, prenait l'homonyme obscur (NASA → une filiale de Saxe-Anhalt).
        // 1.6 : entre homonymes, le document départage (`ContexteWikidata`) ; à égalité, le plus ancien.
        var retenu = contexte.choisir(ChoixWikidata.candidats(candidats, nom: nom, type: type, typeFiable: typeFiable),
                                      nom: nom)
        // 1.6 : « Chine » est d'abord un pays — l'État souverain qui porte ce nom dans le sien,
        // plutôt que la région culturelle dont c'est le nom exact (Patrick, 1/12/2026).
        if type == .gpe || type == .loc, let etat = ChoixWikidata.etatSouverain(candidats, nom: nom, choisi: retenu) {
            retenu = etat
        }
        guard let choix = retenu else {
            return ResolutionEntite(type: WikimediaService.typeSansRattachement(candidats, valeur: nom, type: type),
                                    date: Date())
        }
        return try await fiche(choix, type: type, langue: langue)
    }

    /// Les fiches que Wikidata propose pour un nom, pour que l'utilisateur choisisse lui-même : TOUTES
    /// celles que la recherche rend, sans les règles de choix — c'est justement qu'elles se sont
    /// trompées. Les plus anciennes d'abord.
    func propositions(_ nomDuDocument: String, langue: String) async throws -> [WikidataCandidat] {
        let nom = EntiteDocument.sansArticle(nomDuDocument)
        return try await service.client.rechercher(nom, langue: langue)
            .sorted { ChoixWikidata.numero($0) < ChoixWikidata.numero($1) }
    }

    /// La fiche complète d'un candidat : description, photo, et position pour un lieu.
    func fiche(_ choix: WikidataCandidat, type: TypeEntite, langue: String) async throws -> ResolutionEntite {
        let client = service.client
        let estLieu = type == .loc || type == .gpe || WikimediaService.typeDepuisP31(choix.instanceOf).map { $0 == .loc || $0 == .gpe } == true
        async let descAsync = client.description(pour: choix.id, langue: langue)
        async let imageAsync = client.vignette(pour: choix.id)
        async let coordsAsync = estLieu ? client.coordonnees(pour: choix.id) : nil
        let longue = try? await descAsync
        let image = try? await imageAsync
        let coords = (try? await coordsAsync) ?? nil
        // Le genre de la fiche, retenu aussi quand il confirme celui qu'on avait : une fiche choisie
        // par l'utilisateur doit porter son genre, sinon l'entité retombe sur celui de la détection
        // (« autre » pour le repli par majuscules).
        var typeRetenu = GenresWikidata.genreDepuisP31(choix.instanceOf).flatMap {
            $0 == type || WikimediaService.doitCorriger(de: type, vers: $0) ? $0 : nil
        }
        // 1.6 : une « personne » dont la fiche n'est pas un être humain (P31 sans Q5) n'en est pas
        // une — « Amazon Leo », le réseau de satellites, restait rangé parmi les personnes (recette
        // MCP du 1/12/2026). Son genre devient celui de la fiche, ou « autre ».
        if typeRetenu == nil, type == .person, !choix.instanceOf.isEmpty, !choix.instanceOf.contains("Q5") {
            typeRetenu = WikimediaService.typeDepuisP31(choix.instanceOf) ?? .autre
        }
        let courte = Self.descriptionLisible(WikimediaService.descriptionDansLaLangue(choix, langue: langue))
        var r = ResolutionEntite(qid: choix.id, libelle: choix.label,
                                 description: Self.descriptionLisible(longue) ?? courte,
                                 image: image, type: typeRetenu, date: Date())
        // ⛔ Pas d'épingle sur un pays, un continent, une mer : leur coordonnée est une moyenne.
        if let coords, WikimediaService.coordonneeALeSens(choix.instanceOf) {
            r.latitude = coords.latitude
            r.longitude = coords.longitude
        }
        return r
    }
}

/// L'analyse d'un document, tenue par le lecteur : la liste, la galerie et la carte la partagent,
/// et elle survit à la fermeture du panneau tant que le document reste ouvert.
@MainActor
final class AnalyseEntites: ObservableObject {
    enum Etat: Equatable {
        case inactif
        case lecture
        /// La détection, morceau par morceau : la liste montre déjà ce qu'elle a trouvé.
        case detection(fait: Int, total: Int)
        /// La résolution Wikidata : combien de noms sont faits, sur combien.
        case resolution(fait: Int, total: Int)
        case fini
        /// Wikidata a refusé ou ne répond pas : la liste reste, sans ce qui manquait.
        case wikidataMuet(String)
    }

    @Published private(set) var entites: [EntiteDocument] = []
    @Published private(set) var etat: Etat = .inactif
    /// Le document est un rapport fornews : sa section `## Entités` a été lue.
    @Published private(set) var depuisRapport = false
    @Published private(set) var langue = "fr"
    /// Le moyen de détection qui a servi (NLTagger, Apple Intelligence, majuscules).
    @Published private(set) var methode: DetecteurEntites.Methode?

    /// Le diagnostic n'est montré que dans les builds de test (Xcode, TestFlight sur iPhone et
    /// iPad), pour que Patrick puisse le lire et le recopier : jamais dans l'App Store.
    static var diagnosticVisible: Bool {
        #if DEBUG
        // Pas sur les captures App Store (OKIA_CAPTURE, posé par scripts/screenshots.sh).
        return ProcessInfo.processInfo.environment["OKIA_CAPTURE"] == nil
        #else
        return Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
        #endif
    }

    /// Une ligne à recopier : moyen de détection, langue, nombre d'entités.
    var diagnostic: String {
        "Détection : \(methode?.rawValue ?? "—") · langue \(langue) · \(entites.count) entités"
            + (depuisRapport ? " · rapport fornews" : "")
    }

    private var documentAnalyse: UUID?
    /// 1.6 : les mots du document, pour départager des homonymes Wikidata (`ContexteWikidata`).
    private var contexte = ContexteWikidata.vide
    private var tache: Task<Void, Never>?
    /// Une analyse par document ouvert : une liste partielle d'une analyse remplacée est ignorée.
    private var generation = 0
    /// La dernière liste partielle reçue, pas encore montrée, et si une préparation tourne.
    private var partielEnAttente: Partiel?
    private var partielEnCours = false

    private struct Partiel {
        let generation: Int
        let rapport: [EntiteDocument]
        let detectees: [EntiteDocument]
        let texte: String
        let langue: String
    }
    /// Les entités telles que le document et la détection les donnent, avant les corrections de
    /// l'utilisateur et le cache : une correction se rejoue à partir d'elles, sans relire le texte.
    private var brutes: [EntiteDocument] = []
    private var wikidata: ConsentementWikidata = .refuse
    private let resolveur = ResolveurWikidata()

    /// Les types qu'on montre, et qu'on peut résoudre : ni dates ni montants (fornews les balise
    /// dans la prose, ce ne sont pas des fiches).
    static let typesMontres: [TypeEntite] = [.person, .org, .gpe, .loc, .product, .event, .work, .maladie, .autre]

    var parType: [(type: TypeEntite, entites: [EntiteDocument])] {
        let liste = montrees
        return Self.typesMontres.compactMap { t in
            let l = liste.filter { $0.type == t && !$0.source }
            return l.isEmpty ? nil : (t, l)
        }
    }

    /// Les entités situées, pour la carte.
    var situees: [EntiteDocument] { montrees.filter { $0.aDesCoordonnees && !$0.source } }

    /// Les entités qu'on montre : sans les mots seuls que Wikidata n'a pas confirmés (`douteuse`).
    /// Elles restent dans `entites`, d'où part la résolution.
    var montrees: [EntiteDocument] {
        entites.filter { !Self.douteuse($0, langue: langue, wikidataAccepte: wikidata == .accepte) }
    }

    /// Un mot seul que la détection donne pour une personne ou une organisation, sans que Wikidata
    /// le confirme : un être humain pour une personne, une organisation pour une organisation. Le
    /// modèle de noms de macOS prend des noms communs à majuscule pour des personnes — « Juni »,
    /// « Dauer », « Ein », « Bilanz » dans les captures allemandes (31/10/2026). Sans Wikidata, rien
    /// ne confirme rien : tout reste. Un nom corrigé par l'utilisateur reste aussi.
    static func douteuse(_ e: EntiteDocument, langue: String, wikidataAccepte: Bool) -> Bool {
        guard wikidataAccepte, e.origine == .detection, !e.id.contains(" "),
              e.type == .person || e.type == .org,
              CorrectionsEntites.partage.correction(e.nom) == nil else { return false }
        // Une personne n'a de fiche que si Wikidata a trouvé un être humain (`ChoixWikidata`).
        if e.type == .person { return e.qid == nil }
        let r = CacheEntites.partage.resolution(e.nom, type: .org, langue: langue)
        return !(r?.type.map { ChoixWikidata.compatibles(.org, $0) } ?? false)
    }

    /// Les sources que le document cite, à part des entités de son texte.
    var sources: [EntiteDocument] { entites.filter(\.source) }

    /// L'entité qu'un marqueur de la carte désigne (son lien `[[nom]]`).
    func entite(nommee nom: String) -> EntiteDocument? {
        let cle = EntiteDocument.cle(nom)
        return entites.first { $0.id == cle }
    }

    /// La configuration d'une carte, au format que `render.js` lit (`parseLeafletBlock`), en base64 :
    /// un marqueur par entité située, son nom en lien pour qu'un toucher ouvre sa fiche. Sans centre
    /// ni zoom, la carte s'ajuste aux marqueurs.
    static func configurationCarte(_ entites: [EntiteDocument]) -> String {
        let marqueurs: [[String: Any]] = entites.compactMap { e in
            guard let lat = e.latitude, let lon = e.longitude else { return nil }
            return ["lat": lat, "lng": lon, "label": e.nom, "link": e.nom]
        }
        let cfg: [String: Any] = ["markers": marqueurs, "lat": NSNull(), "lng": NSNull(), "zoom": NSNull(),
                                  "minZoom": 1, "maxZoom": 18, "height": "420px", "defaultTiles": NSNull(),
                                  // Le nom à côté de chaque marqueur (render.js).
                                  "etiquettes": true]
        // Les clés dans un ordre fixe : un dictionnaire Swift ne garde pas le sien d'une fois à
        // l'autre, la même carte donnait un autre texte à chaque rendu de la vue, et `CarteWebView`
        // la redessinait — recadrée, le zoom choisi perdu (Patrick, 30/10/2026).
        let data = (try? JSONSerialization.data(withJSONObject: cfg, options: [.sortedKeys])) ?? Data()
        return data.base64EncodedString()
    }

    /// La détection lit encore le document (la liste peut déjà montrer ses premières entités).
    var enDetection: Bool {
        if case .detection = etat { return true }
        return false
    }

    var enCours: Bool {
        switch etat {
        case .lecture, .detection, .resolution: return true
        default: return false
        }
    }

    func annuler() {
        tache?.cancel()
        tache = nil
        documentAnalyse = nil
        entites = []
        etat = .inactif
    }

    /// Lance l'analyse du document, une fois par document. `wikidata` : le choix de l'utilisateur.
    func analyser(_ document: MarkdownDocument, wikidata: ConsentementWikidata, force: Bool = false) {
        guard force || documentAnalyse != document.id else {
            self.wikidata = wikidata
            // Le même document, mais l'utilisateur vient d'accepter Wikidata : on complète.
            if wikidata == .accepte, etat == .fini || isMuet { completerParWikidata() }
            // …ou de le refuser en pleine résolution : plus un nom ne part.
            if wikidata != .accepte, case .resolution = etat {
                tache?.cancel()
                etat = .fini
            }
            return
        }
        tache?.cancel()
        documentAnalyse = document.id
        self.wikidata = wikidata
        brutes = []
        entites = []
        etat = .lecture
        generation += 1
        let generation = self.generation
        let texte = document.text
        tache = Task { [weak self] in
            let langue = TexteAnalysable.langue(texte) ?? Localization.shared.code
            let duRapport = LecteurRapportFornews.lire(texte)
            // Un vrai rapport fornews (sa section « Entités »), pas un document qui n'a qu'une carte.
            let rapportFornews = LecteurRapportFornews.aUneSectionEntites(texte)
            // La liste se remplit au fur et à mesure (Patrick, 29/10/2026 : « très lente ») : les
            // entités d'un rapport tout de suite, puis celles de chaque morceau détecté.
            if !duRapport.isEmpty {
                self?.recevoir(Partiel(generation: generation, rapport: duRapport, detectees: [], texte: texte, langue: langue),
                               fait: 0, total: 1)
            }
            let (detectees, methode) = await DetecteurEntites.detecter(texte, langue: langue, replis: !rapportFornews) { [weak self] partielles, fait, total in
                await self?.recevoir(Partiel(generation: generation, rapport: duRapport, detectees: partielles, texte: texte, langue: langue),
                                     fait: fait, total: total)
            }
            guard let self, !Task.isCancelled else { return }
            let (toutes, contexte) = await Task.detached(priority: .userInitiated) {
                (Self.preparer(duRapport, detectees, texte: texte), ContexteWikidata(textes: [texte]))
            }.value
            guard !Task.isCancelled, self.generation == generation else { return }
            self.contexte = contexte
            self.langue = langue
            self.methode = methode
            self.depuisRapport = rapportFornews
            self.brutes = toutes
            self.assembler()
            if wikidata == .accepte { self.completerParWikidata() } else { self.etat = .fini }
        }
    }

    /// Le document d'abord : une entité du rapport garde son genre et ses coordonnées ; la
    /// détection n'ajoute que ce qu'il ne nommait pas. Les mentions, les sources, les formes
    /// courtes : une demi-seconde sur un long document, hors du fil principal.
    nonisolated static func preparer(_ duRapport: [EntiteDocument], _ detectees: [EntiteDocument], texte: String) -> [EntiteDocument] {
        // Une entité par nom : la détection rend parfois le même nom sous deux genres (« United
        // States » lieu et organisation) ou avec son article (« l'Iran », « Iran »). Deux lignes
        // au même identifiant, SwiftUI en perdait à l'affichage. Le premier lu l'emporte.
        var toutes = LecteurRapportFornews.dedoublonner(duRapport + detectees)
        DetecteurEntites.compterMentions(&toutes, dans: texte)
        let sources = SourcesDocument.lire(texte)
        for i in toutes.indices where sources.contient(toutes[i]) { toutes[i].source = true }
        toutes = DetecteurEntites.retirerMotsDeNomsPlusLongs(DetecteurEntites.absorberFormesCourtes(toutes))
        toutes = toutes.filter { $0.mentions > 0 || $0.origine == .rapport }
        toutes.sort { ($0.mentions, $1.nom) > ($1.mentions, $0.nom) }
        return toutes
    }

    /// Une liste partielle de la détection. La plus récente seulement est préparée, au plus deux
    /// fois et demie par seconde : la détection, elle, n'attend pas.
    private func recevoir(_ p: Partiel, fait: Int, total: Int) {
        guard p.generation == generation else { return }
        switch etat {
        case .lecture, .detection: etat = .detection(fait: fait, total: total)
        default: return
        }
        partielEnAttente = p
        guard !partielEnCours else { return }
        partielEnCours = true
        Task { await montrerPartiels() }
    }

    private func montrerPartiels() async {
        while let p = partielEnAttente {
            partielEnAttente = nil
            let toutes = await Task.detached(priority: .userInitiated) {
                Self.preparer(p.rapport, p.detectees, texte: p.texte)
            }.value
            // La liste finale a pu arriver entre-temps : elle ne se fait pas remplacer.
            if p.generation == generation, case .detection = etat {
                langue = p.langue
                depuisRapport = !p.rapport.isEmpty
                brutes = toutes
                assembler()
            }
            try? await Task.sleep(for: .milliseconds(400))
        }
        partielEnCours = false
    }

    /// La liste montrée : les entités brutes, corrigées par l'utilisateur, complétées par le cache,
    /// puis réunies quand elles désignent la même fiche.
    private func assembler() {
        entites = CorrectionsEntites.partage.appliquer(brutes)
            .map { appliquerCache($0) }
            .sorted { ($0.mentions, $1.nom) > ($1.mentions, $0.nom) }
        fusionnerParQID()
        reunirVariantes()
    }

    // MARK: Corrections de l'utilisateur

    /// L'utilisateur signale une erreur : la correction est retenue pour tous les documents, et la
    /// liste se refait aussitôt. Un nom à qui l'on a retiré sa fiche, ou changé le genre, repart
    /// vers Wikidata si l'utilisateur l'a accepté.
    func corriger(_ e: EntiteDocument, _ changement: (inout CorrectionEntite) -> Void) {
        CorrectionsEntites.partage.modifier(e.nom, changement)
        guard etat != .lecture else { return }
        assembler()
        if wikidata == .accepte { completerParWikidata() }
    }

    func correction(_ e: EntiteDocument) -> CorrectionEntite? { CorrectionsEntites.partage.correction(e.nom) }

    var wikidataAccepte: Bool { wikidata == .accepte }

    /// Les corrections d'un nom oubliées : il redevient ce que la détection et Wikidata en disent.
    func oublierCorrections(_ e: EntiteDocument) {
        CorrectionsEntites.partage.oublier(e.nom)
        guard etat != .lecture else { return }
        assembler()
        if wikidata == .accepte { completerParWikidata() }
    }

    func oublierToutesLesCorrections() {
        CorrectionsEntites.partage.toutOublier()
        guard etat != .lecture else { return }
        assembler()
        if wikidata == .accepte { completerParWikidata() }
    }

    var nombreDeCorrections: Int { CorrectionsEntites.partage.nombre }

    /// Les fiches entre lesquelles l'utilisateur choisit.
    func propositions(pour e: EntiteDocument, terme: String? = nil) async throws -> [WikidataCandidat] {
        try await resolveur.propositions(terme ?? e.nom, langue: langue)
    }

    /// L'utilisateur a choisi une fiche : elle est complétée (description, photo, position) puis
    /// retenue ; l'ancienne fiche passe parmi les refusées.
    func choisirFiche(_ choix: WikidataCandidat, pour e: EntiteDocument) async throws {
        var r = try await resolveur.fiche(choix, type: e.type, langue: langue)
        // La description que l'utilisateur a lue pour choisir, même dans une autre langue, plutôt
        // que rien.
        if r.description == nil { r.description = ResolveurWikidata.descriptionLisible(choix.description) }
        corriger(e) { c in
            if let ancienne = e.qid, ancienne != choix.id, !c.qidsRefuses.contains(ancienne) { c.qidsRefuses.append(ancienne) }
            c.qidsRefuses.removeAll { $0 == choix.id }
            c.fiche = r
            c.sansFiche = false
        }
    }

    /// « Aucune fiche ne convient » : le nom reste, sans fiche, et ne repart plus vers Wikidata.
    func retirerFiche(_ e: EntiteDocument) {
        corriger(e) { c in
            if let q = e.qid, !c.qidsRefuses.contains(q) { c.qidsRefuses.append(q) }
            c.fiche = nil
            c.sansFiche = true
        }
    }

    /// Deux entités rattachées à la même fiche n'en font qu'une : deux graphies (« Riyad »,
    /// « Riyadh »), une forme courte que rien n'avait réunie. Elle garde le nom le plus cité et
    /// l'origine du document s'il en vient ; les mentions s'additionnent (Patrick, B89).
    private func fusionnerParQID() {
        var vus: [String: Int] = [:]
        var garde: [EntiteDocument] = []
        for e in entites {
            guard let q = e.qid else { garde.append(e); continue }
            if let i = vus[q] {
                var a = garde[i]
                let principale = (e.mentions > a.mentions || (e.origine == .rapport && a.origine != .rapport)) ? e : a
                let autre = principale == e ? a : e
                a = principale
                a.mentions = principale.mentions + autre.mentions
                a.genre = a.genre ?? autre.genre
                if !a.aDesCoordonnees { a.latitude = autre.latitude; a.longitude = autre.longitude }
                garde[i] = a
            } else {
                vus[q] = garde.count
                garde.append(e)
            }
        }
        if garde.count != entites.count { entites = garde.sorted { ($0.mentions, $1.nom) > ($1.mentions, $0.nom) } }
    }

    /// Une variante d'orthographe restée sans fiche (« Ryad ») rejoint le nom à une lettre près qui
    /// en a une (« Riyad »), du même genre. Seulement APRÈS Wikidata : sans fiches, « Iran » et
    /// « Irak » se ressemblent tout autant (Patrick, B90).
    private func reunirVariantes() {
        var retirees = Set<String>()
        var liste = entites
        // Un nom que l'utilisateur a corrigé n'est pas réuni à sa place : il a dit ce qu'il voulait.
        for e in entites where e.qid == nil && !e.source && e.id.count >= 4
            && CorrectionsEntites.partage.correction(e.nom) == nil {
            guard let j = liste.firstIndex(where: { f in
                f.qid != nil && !f.source && f.id != e.id && !retirees.contains(f.id)
                    && ChoixWikidata.compatibles(e.type, f.type)
                    && DetecteurEntites.distance(e.id, f.id) <= (max(e.id.count, f.id.count) >= 8 ? 2 : 1)
            }) else { continue }
            retirees.insert(e.id)
            liste[j].mentions += e.mentions
        }
        if !retirees.isEmpty { entites = liste.filter { !retirees.contains($0.id) } }
    }

    private var isMuet: Bool { if case .wikidataMuet = etat { return true }; return false }

    private func appliquerCache(_ e: EntiteDocument) -> EntiteDocument {
        var e = completer(e)
        if CorrectionsEntites.partage.correction(e.nom)?.sansImage == true { e.image = nil }
        return e
    }

    private func completer(_ e: EntiteDocument) -> EntiteDocument {
        if let c = CorrectionsEntites.partage.correction(e.nom) {
            if c.sansFiche { return e }
            // La fiche choisie par l'utilisateur l'emporte sur ce que le document en disait.
            if let f = c.fiche {
                var e = e
                e.qid = f.qid
                e.description = f.description ?? e.description
                e.image = f.image ?? e.image
                if let lat = f.latitude, let lon = f.longitude { e.latitude = lat; e.longitude = lon }
                if c.type == nil, let t = f.type { e.type = t }
                return e
            }
        }
        guard let r = resolutionEnCache(e) else { return e }
        return Self.appliquer(r, a: e)
    }

    /// La réponse du cache, sauf si elle désigne une fiche que l'utilisateur a refusée.
    private func resolutionEnCache(_ e: EntiteDocument) -> ResolutionEntite? {
        guard let r = CacheEntites.partage.resolution(e.nom, type: e.type, langue: langue) else { return nil }
        if let q = r.qid, CorrectionsEntites.partage.correction(e.nom)?.qidsRefuses.contains(q) == true { return nil }
        return r
    }

    /// Ce que Wikidata apprend s'ajoute à ce que le document donne, sans jamais l'écraser : les
    /// coordonnées d'un rapport fornews restent les siennes, son genre aussi.
    /// La distance à vol d'oiseau, en kilomètres (haversine).
    static func distanceKm(_ lat1: Double, _ lon1: Double, _ lat2: Double, _ lon2: Double) -> Double {
        let r = 6371.0, rad = Double.pi / 180
        let dLat = (lat2 - lat1) * rad, dLon = (lon2 - lon1) * rad
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(lat1 * rad) * cos(lat2 * rad) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * r * asin(min(1, sqrt(a)))
    }

    static func appliquer(_ r: ResolutionEntite, a e: EntiteDocument) -> EntiteDocument {
        var e = e
        guard r.qid != nil else { return e }
        // Un lieu que le document situe déjà (la carte d'un rapport fornews) et une fiche située à
        // plus de 150 km : un homonyme. « Redmond » recevait la fiche de Redmond (Utah) et gardait
        // la position de Redmond (Washington) que donnait le rapport (recette MCP du 2/12/2026).
        if let lat = e.latitude, let lon = e.longitude, let rlat = r.latitude, let rlon = r.longitude,
           distanceKm(lat, lon, rlat, rlon) > 150 {
            return e
        }
        e.qid = r.qid
        e.description = e.description ?? r.description
        e.image = e.image ?? r.image
        if !e.aDesCoordonnees, let lat = r.latitude, let lon = r.longitude {
            e.latitude = lat; e.longitude = lon
        }
        if e.origine == .detection, let t = r.type { e.type = t }
        return e
    }

    /// Les noms à demander : ceux qui n'ont ni fiche ni réponse en cache, les plus cités d'abord.
    private var aResoudre: [EntiteDocument] {
        entites.filter { e in
            // Deux lettres ou moins : trop ambigu pour le nom seul (« IA » rendait Internet Archive).
            let c = CorrectionsEntites.partage.correction(e.nom)
            return e.qid == nil && !e.source && EntiteDocument.sansArticle(e.nom).count > 2
                && c?.sansFiche != true && c?.fiche == nil && resolutionEnCache(e) == nil
        }
    }

    private func completerParWikidata() {
        let liste = aResoudre
        guard !liste.isEmpty else { etat = .fini; return }
        tache?.cancel()
        etat = .resolution(fait: 0, total: liste.count)
        let langue = self.langue, resolveur = self.resolveur, contexte = self.contexte
        // Un genre donné par l'utilisateur vaut celui d'un rapport : Wikidata ne le contredit pas.
        let corrections = Dictionary(liste.map { ($0.id, CorrectionsEntites.partage.correction($0.nom)) },
                                     uniquingKeysWith: { a, _ in a })
        tache = Task { [weak self] in
            var fait = 0
            // Trois noms à la fois : assez pour ne pas faire attendre, assez peu pour rester poli
            // envers un service public et gratuit.
            await withTaskGroup(of: (EntiteDocument, Result<ResolutionEntite, Error>).self) { groupe in
                var suivant = 0
                func lancer() {
                    guard suivant < liste.count else { return }
                    let e = liste[suivant]; suivant += 1
                    groupe.addTask {
                        do {
                            let c = corrections[e.id] ?? nil
                            let r = try await resolveur.resoudre(e.nom, type: e.type,
                                                                 typeFiable: e.origine == .rapport || c?.type != nil,
                                                                 refuses: Set(c?.qidsRefuses ?? []), langue: langue,
                                                                 contexte: contexte)
                            return (e, .success(r))
                        }
                        catch { return (e, .failure(error)) }
                    }
                }
                for _ in 0..<3 { lancer() }
                var echecs = 0, derniere: Error?
                while let (e, issue) = await groupe.next() {
                    guard let self, !Task.isCancelled else { groupe.cancelAll(); return }
                    fait += 1
                    switch issue {
                    case .success(let r):
                        CacheEntites.partage.retenir(r, nom: e.nom, type: e.type, langue: langue)
                        if let i = self.entites.firstIndex(where: { $0.id == e.id }) {
                            self.entites[i] = Self.appliquer(r, a: self.entites[i])
                            if corrections[e.id]??.sansImage == true { self.entites[i].image = nil }
                        }
                    case .failure(let erreur):
                        echecs += 1; derniere = erreur
                    }
                    // Wikidata muet dès le début (hors ligne, quota) : on s'arrête net plutôt que
                    // d'user le réseau pour rien.
                    if echecs >= 5, echecs == fait {
                        groupe.cancelAll()
                        self.etat = .wikidataMuet(derniere?.localizedDescription ?? "")
                        return
                    }
                    self.etat = .resolution(fait: fait, total: liste.count)
                    lancer()
                }
                guard let self else { return }
                self.fusionnerParQID()
                self.reunirVariantes()
                self.etat = .fini
            }
        }
    }
}
