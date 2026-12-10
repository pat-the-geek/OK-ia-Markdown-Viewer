import Foundation

/// Option Analytic (1.4) — l'analyse de tout le coffre (Patrick, 27/10/2026, fonction Mac n° 2) :
/// les entités croisées entre tous les documents — rapports du coffre et documents analysés — qui apparaît où, depuis quand, avec qui — et une
/// carte de tout le coffre.
///
/// Un index, document par document, des entités qu'on y trouve, par les mêmes moyens que l'analyse
/// d'un document : la section « Entités » d'un rapport fornews d'abord, la détection sinon ; puis
/// les corrections de l'utilisateur et le cache des fiches Wikidata (aucune requête ici : seul ce
/// que le cache sait déjà). L'index est gardé sur l'appareil (`Analytic/coffre.json`) et ne relit
/// que les documents modifiés depuis.
@MainActor
final class AnalyseCoffre: ObservableObject {
    static let partage = AnalyseCoffre()

    /// Ce que l'index garde d'un document.
    struct DocumentIndexe: Codable, Identifiable {
        let id: String              // sous-dossier/nom, comme `VaultReport.id`
        let nom: String
        let date: Date              // la date du nom (« 2026-10-27 … »), sinon de modification
        var modifie: Date
        let langue: String
        var entites: [EntiteDocument]
        /// 1.6, le manifeste d'analyse (`SuiviAnalyse`) : l'empreinte du texte analysé (SHA-256,
        /// sans le bloc des annotations ni les définitions d'images), l'heure de l'analyse, la
        /// version de l'analyseur. Absents d'un index d'avant la 1.6 : la date de modification
        /// tient lieu d'empreinte jusqu'à la prochaine lecture.
        var empreinte: String? = nil
        var analyseLe: Date? = nil
        var version: Int? = nil
        /// Un fichier qui ne se lit pas (pas en UTF-8) : compté comme analysé, sans entités.
        var illisible: Bool? = nil
    }

    /// Un document où une entité apparaît.
    struct Presence: Identifiable, Hashable {
        let document: String
        let nom: String
        let date: Date
        let mentions: Int
        var id: String { document }
    }

    /// Une entité du coffre, ses documents, ses dates.
    struct EntiteCoffre: Identifiable, Hashable {
        var entite: EntiteDocument
        var presences: [Presence]
        var id: String { entite.id }
        var mentions: Int { presences.reduce(0) { $0 + $1.mentions } }
        var premiere: Date { presences.map(\.date).min() ?? .distantPast }
        var derniere: Date { presences.map(\.date).max() ?? .distantPast }
    }

    enum Etat: Equatable {
        case inactif
        case lecture(fait: Int, total: Int)
        case fini
    }

    @Published var etat: Etat = .inactif
    @Published private(set) var entites: [EntiteCoffre] = []
    @Published private(set) var nombreDocuments = 0
    /// Les documents encore dans iCloud, pas téléchargés : comptés, pas lus.
    @Published var nonTelecharges = 0

    var index: [String: DocumentIndexe] = [:]
    var tache: Task<Void, Never>?
    /// 1.6 : l'analyse en cours ou la dernière (`SuiviAnalyse`).
    @Published var travail: TravailAnalyse?
    /// 1.6 : les dates des analyses, leur durée, la dernière erreur (`SuiviAnalyse`).
    var suivi = SuiviCoffre()
    /// 1.6 : ce qui reste à faire, gardé quelques secondes (`SuiviAnalyse.bilan`).
    var bilanGarde: (bilan: BilanAnalyse, le: Date)?
    /// 1.6 : le mode « à l'ouverture » n'agit qu'une fois par lancement.
    var ouvertureFaite = false
    var continuEnAttente: Task<Void, Never>?
    /// 1.6 : les fiches Wikidata des entités du coffre qui n'en ont pas (`FichesCoffre`).
    var fichesTache: Task<Void, Never>?
    /// Les mots seuls mis de côté faute de fiche (`AnalyseEntites.douteuse`) et que Wikidata n'a pas
    /// encore jugés : leur fiche se cherche aussi (`FichesCoffre`). Sans eux, « CERN » restait caché
    /// pour toujours — seules les entités gardées voyaient leur fiche cherchée, et seule une fiche
    /// le faisait garder (tests MCP du 10/12/2026). Nom → (entité, langue, documents).
    var douteusesSansReponse: [String: (EntiteDocument, String, [String])] = [:]
    var fiches: ProgresFiches? {
        get { ProgresFichesCoffre.partage.valeur }
        set { if ProgresFichesCoffre.partage.valeur != newValue { ProgresFichesCoffre.partage.valeur = newValue } }
    }
    /// Change à chaque rassemblement qui change les entités : la galerie ne regroupe et ne trie
    /// qu'alors (`AnalyseCoffreView`).
    private(set) var revision = 0
    let fichierIndex: URL = {
        let dossier = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                     appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        #if DEBUG
        // Les captures (OKIA_DEMO) gardent leur index à part : ni l'index réel ne déteint sur elles,
        // ni elles sur l'index réel (le Mac partage le conteneur de l'utilisateur).
        if let demo = ModeDemo.dossier { return demo.appendingPathComponent("Analytic/coffre-v2.json") }
        #endif
        // « v2 » : les documents se relisent avec `retirerMotsDeNomsPlusLongs` (« Moritz » de
        // « St. Moritz » n'est plus une personne, 31/10/2026). « v3 » : les lieux des cartes réduits
        // à leur nom, et la détection pour les documents à carte sans section « Entités »
        // (11/11/2026). Les anciens index s'effacent.
        for ancien in ["coffre.json", "coffre-v2.json"] {
            try? FileManager.default.removeItem(at: dossier.appendingPathComponent("Analytic/" + ancien))
        }
        return dossier.appendingPathComponent("Analytic/coffre-v3.json")
    }()

    /// 1.6 : l'index vit dans la base locale (`BaseCoffre`, table `analyse`), un document par
    /// ligne : il se réécrivait en entier, en JSON, tous les dix documents analysés — de plus en
    /// plus lent sur un grand coffre. Le JSON reste pour les captures, et si la base manque.
    private var indexDansLaBase = false
    /// Ce que la base a déjà de chaque document (sa signature) : seuls les changements s'écrivent.
    private var signaturesEcrites: [String: String] = [:]

    init() {
        var depuisLaBase = false
        #if DEBUG
        let demo = ModeDemo.dossier != nil
        #else
        let demo = false
        #endif
        if !demo, let lignes = BaseCoffre.partage.analyses() {
            indexDansLaBase = true
            depuisLaBase = !lignes.isEmpty
            let dec = JSONDecoder()
            for l in lignes { if let d = try? dec.decode(DocumentIndexe.self, from: l.donnees) { index[l.id] = d } }
            signaturesEcrites = index.mapValues(Self.signature)
        }
        if !depuisLaBase, let data = try? Data(contentsOf: fichierIndex),
           let lu = try? JSONDecoder().decode([String: DocumentIndexe].self, from: data) {
            index = lu
            // L'index JSON d'avant passe dans la base, une fois ; écrit, le fichier s'efface.
            if indexDansLaBase {
                enregistrer()
                if signaturesEcrites.count == index.count { try? FileManager.default.removeItem(at: fichierIndex) }
            }
        }
        suivi = SuiviCoffre.lire()
        // Les entités tout de suite : la fiche d'une entité montre ses documents du coffre sans
        // attendre qu'on ouvre l'analyse.
        rassembler()
    }

    // MARK: L'index

    /// Un document à indexer : un rapport du coffre, ou un document analysé (importé, fiche d'une
    /// page web). Ceux-ci ont l'identifiant de la recherche, « analyse:<chemin> » ; les rapports
    /// gardent le leur (`VaultReport.id`), pour que l'index déjà écrit reste valable.
    struct Source: Sendable {
        let id: String
        let nom: String
        let date: Date
        let modifie: Date
        let url: URL
        let duCoffre: Bool
    }

    /// Met l'index à jour pour les rapports du coffre et les documents analysés (Patrick, 28/10/2026 :
    /// un PowerPoint importé se trouvait par la recherche, mais ses personnes et ses lieux n'étaient
    /// ni dans les entités du coffre ni sur sa carte) : relit les documents nouveaux ou modifiés,
    /// oublie ceux qui ont disparu, puis rassemble.
    /// Met l'index à jour, comme à l'ouverture de l'analyse : les documents en attente seulement.
    /// Une analyse déjà en cours (lancée par un assistant, par exemple) continue sans être
    /// interrompue ni recommencée.
    func analyser(_ vault: VaultStore) {
        _ = lancer(.enAttente, origine: .app, vault: vault)
    }

    /// Les documents analysés, avec l'identifiant de la recherche (`RechercheCoffre`).
    nonisolated static func documentsAnalyses() async -> [Source] {
        guard await AchatAnalytic.partage.acces else { return [] }
        return await Task.detached { () -> [Source] in
            let racine = RangementDocuments.dossierAnalyses().path
            return RangementDocuments.documents().map { d in
                let modifie = (try? d.url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? d.date
                let chemin = d.url.path.hasPrefix(racine) ? String(d.url.path.dropFirst(racine.count)) : d.url.lastPathComponent
                return Source(id: "analyse:" + chemin, nom: d.nom, date: d.date, modifie: modifie, url: d.url, duCoffre: false)
            }
        }.value
    }

    /// L'identifiant qu'`ouvrirTrouve` attend pour un document de l'index.
    nonisolated static func idTrouve(_ document: String) -> String {
        document.hasPrefix("analyse:") ? document : "coffre:" + document
    }

    /// Les entités d'un document, comme l'analyse d'un document les trouve (sans Wikidata).
    nonisolated static func indexer(_ texte: String, source s: Source) async -> DocumentIndexe {
        let langue = TexteAnalysable.langue(texte) ?? "fr"
        let duRapport = LecteurRapportFornews.lire(texte)
        // Un rapport fornews nomme déjà ses entités : la détection ne relit que les autres documents.
        // Une carte seule ne fait pas un rapport (ses lieux ne sont pas toutes les entités).
        let detectees = LecteurRapportFornews.aUneSectionEntites(texte) ? []
            : await DetecteurEntites.detecter(texte, langue: langue).entites
        var toutes = LecteurRapportFornews.dedoublonner(duRapport + detectees)
        DetecteurEntites.compterMentions(&toutes, dans: texte)
        let sources = SourcesDocument.lire(texte)
        for i in toutes.indices where sources.contient(toutes[i]) { toutes[i].source = true }
        toutes = DetecteurEntites.retirerMotsDeNomsPlusLongs(DetecteurEntites.absorberFormesCourtes(toutes))
            .filter { $0.mentions > 0 || $0.origine == .rapport }
        return DocumentIndexe(id: s.id, nom: s.nom, date: s.date, modifie: s.modifie,
                              langue: langue, entites: toutes)
    }

    /// « 2026-10-27 rapport.md » → le 27 octobre 2026.
    ///
    /// Lue chiffre par chiffre : un `DateFormatter` neuf pour chaque document (et une expression
    /// régulière) pesait sur le fil principal à chaque relecture du coffre (Patrick, 30/11/2026 :
    /// « L'écran se bloque au démarrage » de la recherche).
    nonisolated static func dateDuNom(_ nom: String) -> Date? {
        let u = Array(nom.utf8.prefix(10))
        guard u.count == 10, u[4] == UInt8(ascii: "-"), u[7] == UInt8(ascii: "-") else { return nil }
        func nombre(_ r: Range<Int>) -> Int? {
            var n = 0
            for i in r { guard (48...57).contains(u[i]) else { return nil }; n = n * 10 + Int(u[i] - 48) }
            return n
        }
        guard let a = nombre(0..<4), let m = nombre(5..<7), let j = nombre(8..<10),
              (1...12).contains(m), (1...31).contains(j) else { return nil }
        return Self.calendrierGregorien.date(from: DateComponents(year: a, month: m, day: j))
    }
    nonisolated private static let calendrierGregorien = Calendar(identifier: .gregorian)

    nonisolated static func signature(_ d: DocumentIndexe) -> String {
        "\(d.modifie.timeIntervalSinceReferenceDate)|\(d.analyseLe?.timeIntervalSinceReferenceDate ?? 0)|\(d.empreinte ?? "")|\(d.version ?? 0)|\(d.illisible ?? false)|\(d.entites.count)"
    }

    func enregistrer() {
        if indexDansLaBase {
            let enc = JSONEncoder()
            var ecrire: [(id: String, donnees: Data)] = []
            var nouvelles: [String: String] = [:]
            for (id, d) in index {
                let sig = Self.signature(d)
                guard signaturesEcrites[id] != sig, let data = try? enc.encode(d) else { continue }
                ecrire.append((id, data))
                nouvelles[id] = sig
            }
            let retires = signaturesEcrites.keys.filter { index[$0] == nil }
            guard !ecrire.isEmpty || !retires.isEmpty else { return }
            if BaseCoffre.partage.enregistrerAnalyses(ecrire, retirer: retires) {
                for id in retires { signaturesEcrites[id] = nil }
                signaturesEcrites.merge(nouvelles) { _, n in n }
                return
            }
            // La base refuse : l'index entier en JSON, comme avant.
        }
        try? FileManager.default.createDirectory(at: fichierIndex.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(index) { try? data.write(to: fichierIndex, options: .atomic) }
    }

    /// L'index oublié : tout sera relu à la prochaine analyse.
    func oublier() {
        tache?.cancel()
        index = [:]
        try? FileManager.default.removeItem(at: fichierIndex)
        if indexDansLaBase, BaseCoffre.partage.enregistrerAnalyses([], retirer: [], tout: true) { signaturesEcrites = [:] }
        entites = []
        etat = .inactif
        bilanGarde = nil
    }

    // MARK: Le rassemblement

    /// Les entités de tous les documents, une par nom : corrigées par l'utilisateur, complétées par
    /// le cache, les plus répandues d'abord (nombre de documents, puis de mentions). Les sources
    /// citées (médias) sont laissées de côté : elles sont partout et ne disent rien du sujet.
    func rassembler() {
        var parNom: [String: EntiteCoffre] = [:]
        var sansReponse: [String: (EntiteDocument, String, [String])] = [:]
        defer { douteusesSansReponse = sansReponse }
        let wikidataAccepte = UserDefaults.standard.string(forKey: ConsentementWikidata.cle) == ConsentementWikidata.accepte.rawValue
        // Un même nom revient dans beaucoup de documents : sa correction et sa fiche se cherchent
        // une fois (chaque recherche replie le nom).
        var correctionsVues: [String: CorrectionEntite?] = [:]
        var resolutionsVues: [String: ResolutionEntite?] = [:]
        func correction(_ nom: String) -> CorrectionEntite? {
            if let c = correctionsVues[nom] { return c }
            let c = CorrectionsEntites.partage.correction(nom)
            correctionsVues[nom] = c
            return c
        }
        func resolution(_ nom: String, _ type: TypeEntite, _ langue: String) -> ResolutionEntite? {
            let cle = langue + "|" + type.rawValue + "|" + nom
            if let r = resolutionsVues[cle] { return r }
            let r = CacheEntites.partage.resolution(nom, type: type, langue: langue)
            resolutionsVues[cle] = r
            return r
        }
        for doc in index.values {
            let corrigees = CorrectionsEntites.partage.appliquer(doc.entites).filter { !$0.source }
            for var e in corrigees {
                // La fiche choisie par l'utilisateur l'emporte ; sinon le cache, sauf une fiche
                // refusée ou « aucune fiche » (comme `AnalyseEntites.completer`).
                let c = correction(e.nom)
                if let f = c?.fiche, c?.sansFiche != true {
                    e.qid = f.qid
                    e.description = f.description ?? e.description
                    e.image = f.image ?? e.image
                    if let lat = f.latitude, let lon = f.longitude { e.latitude = lat; e.longitude = lon }
                    if c?.type == nil, let t = f.type { e.type = t }
                } else if c?.sansFiche != true,
                          let r = resolution(e.nom, e.type, doc.langue),
                          !(r.qid.map { c?.qidsRefuses.contains($0) == true } ?? false) {
                    e = AnalyseEntites.appliquer(r, a: e)
                }
                if c?.sansImage == true { e.image = nil }
                // Un nom à chiffres n'est pas une personne, même indexé avant la règle (1.6).
                if c?.type == nil { e.type = EntiteDocument.genreVraisemblable(e.type, nom: e.nom) }
                // Un mot seul que Wikidata n'a pas confirmé ne se montre pas (`AnalyseEntites.douteuse`).
                if AnalyseEntites.douteuse(e, langue: doc.langue, wikidataAccepte: wikidataAccepte) {
                    // Pas encore de réponse de Wikidata : la chercher, pour la montrer si elle confirme.
                    if CacheEntites.partage.resolution(e.nom, type: e.type, langue: doc.langue) == nil {
                        var d = sansReponse[e.id] ?? (e, doc.langue, [])
                        if d.2.count < 3 { d.2.append(AnalyseCoffre.idTrouve(doc.id)) }
                        sansReponse[e.id] = d
                    }
                    continue
                }
                let p = Presence(document: doc.id, nom: doc.nom, date: doc.date, mentions: max(e.mentions, 1))
                let id = e.id
                if var deja = parNom[id] {
                    if !deja.presences.contains(where: { $0.document == doc.id }) { deja.presences.append(p) }
                    // Ce qu'un document sait de plus (position, fiche, photo) profite à l'entité —
                    // mais d'une même fiche : « Redmond » prenait la description de Redmond (Utah)
                    // d'un document et la position de Redmond (Washington) d'un autre (recette MCP
                    // du 1/12/2026). Sans fiche encore, l'entité prend celle-ci tout entière.
                    if deja.entite.qid == nil, let q = e.qid {
                        deja.entite.qid = q
                        deja.entite.description = e.description ?? deja.entite.description
                        deja.entite.image = e.image ?? deja.entite.image
                        if e.aDesCoordonnees { deja.entite.latitude = e.latitude; deja.entite.longitude = e.longitude }
                    } else if e.qid == nil || e.qid == deja.entite.qid {
                        if !deja.entite.aDesCoordonnees, e.aDesCoordonnees {
                            deja.entite.latitude = e.latitude; deja.entite.longitude = e.longitude
                        }
                        deja.entite.image = deja.entite.image ?? e.image
                        deja.entite.description = deja.entite.description ?? e.description
                    }
                    parNom[id] = deja
                } else {
                    parNom[id] = EntiteCoffre(entite: e, presences: [p])
                }
            }
        }
        if nombreDocuments != index.count { nombreDocuments = index.count }
        let nouvelles = parNom.values
            .map { var x = $0; x.presences.sort { $0.date > $1.date }; return x }
            .sorted { ($0.presences.count, $0.mentions, $1.entite.nom) > ($1.presences.count, $1.mentions, $0.entite.nom) }
        // Rien de changé (des noms sans fiche, par exemple) : rien à republier ni à redessiner.
        guard nouvelles != entites else { return }
        revision += 1
        entites = nouvelles
    }

    /// Les noms qui apparaissent le plus souvent dans les mêmes documents qu'une entité.
    func compagnons(de e: EntiteCoffre, limite: Int = 8) -> [(EntiteCoffre, Int)] {
        let siens = Set(e.presences.map(\.document))
        return entites.compactMap { autre -> (EntiteCoffre, Int)? in
            guard autre.id != e.id else { return nil }
            let communs = autre.presences.filter { siens.contains($0.document) }.count
            return communs > 0 ? (autre, communs) : nil
        }
        .sorted { ($0.1, $0.0.presences.count) > ($1.1, $1.0.presences.count) }
        .prefix(limite).map { $0 }
    }

    /// Les « souvent avec » de toutes les entités d'un coup (les indices dans `entites`) : document par
    /// document, chaque paire d'entités qui s'y croisent compte un document commun. Au lieu de
    /// chaque entité contre toutes les autres (le carré du nombre d'entités, plusieurs secondes sur
    /// le fil principal pour un grand coffre) ; sans état, il tourne hors du fil principal.
    nonisolated static func compagnonsDeTous(_ entites: [EntiteCoffre], limite: Int) -> [[Int]] {
        var parDocument: [String: [Int]] = [:]
        for (i, e) in entites.enumerated() {
            for p in e.presences { parDocument[p.document, default: []].append(i) }
        }
        var communs = [[Int: Int]](repeating: [:], count: entites.count)
        for ids in parDocument.values where ids.count > 1 {
            for a in ids { for b in ids where b != a { communs[a][b, default: 0] += 1 } }
        }
        return communs.map { c in
            c.sorted { ($0.value, entites[$0.key].presences.count, -$0.key) > ($1.value, entites[$1.key].presences.count, -$1.key) }
                .prefix(limite).map(\.key)
        }
    }

    /// La langue d'un document de l'index.
    func indexLangue(_ id: String) -> String? { index[id]?.langue }

    /// Les documents de l'index (le point de la semaine).
    func documentsIndexes() -> [DocumentIndexe] { Array(index.values) }

    /// Les entités situées, pour la carte.
    var situees: [EntiteDocument] { entites.map(\.entite).filter(\.aDesCoordonnees) }

    /// Les noms d'un rapport, les plus cités d'abord (sans les médias cités) : les mots-clés de
    /// Spotlight (`RechercheCoffre`).
    func motsCles(_ rapport: String, limite: Int = 20) -> [String] {
        (index[rapport]?.entites ?? []).filter { !$0.source }
            .sorted { $0.mentions > $1.mentions }
            .prefix(limite).map(\.nom)
    }

    func entite(nommee nom: String) -> EntiteCoffre? {
        entites.first { $0.entite.nom == nom || $0.id == EntiteDocument.cle(nom) }
    }
}

// MARK: - Les corrections, depuis l'analyse du coffre (1.5)

/// Les mêmes corrections que sur un document (`MenuSignalerErreur`) : elles valent pour tous les
/// documents, et le coffre se rassemble aussitôt (Patrick, 12/11/2026 : « on devrait pouvoir
/// corriger les entités aussi depuis la galerie analytique »).
extension AnalyseCoffre: CorrecteurEntites {
    var wikidataAccepte: Bool {
        AchatAnalytic.partage.acces
            && UserDefaults.standard.string(forKey: ConsentementWikidata.cle) == ConsentementWikidata.accepte.rawValue
    }

    var entitesACorriger: [EntiteDocument] { entites.map(\.entite) }

    func corriger(_ e: EntiteDocument, _ changement: (inout CorrectionEntite) -> Void) {
        CorrectionsEntites.partage.modifier(e.nom, changement)
        rassembler()
    }

    func correction(_ e: EntiteDocument) -> CorrectionEntite? { CorrectionsEntites.partage.correction(e.nom) }

    func oublierCorrections(_ e: EntiteDocument) {
        CorrectionsEntites.partage.oublier(e.nom)
        rassembler()
    }

    /// La langue des documents qui nomment l'entité : Wikidata répond dans celle-là.
    private func langue(de e: EntiteDocument) -> String {
        let docs = entites.first { $0.id == e.id }?.presences.map(\.document) ?? []
        return docs.lazy.compactMap { self.indexLangue($0) }.first ?? "fr"
    }

    func propositions(pour e: EntiteDocument, terme: String?) async throws -> [WikidataCandidat] {
        try await ResolveurWikidata().propositions(terme ?? e.nom, langue: langue(de: e))
    }

    func choisirFiche(_ choix: WikidataCandidat, pour e: EntiteDocument) async throws {
        var r = try await ResolveurWikidata().fiche(choix, type: e.type, langue: langue(de: e))
        if r.description == nil { r.description = ResolveurWikidata.descriptionLisible(choix.description) }
        corriger(e) { c in
            if let ancienne = e.qid, ancienne != choix.id, !c.qidsRefuses.contains(ancienne) { c.qidsRefuses.append(ancienne) }
            c.qidsRefuses.removeAll { $0 == choix.id }
            c.fiche = r
            c.sansFiche = false
        }
    }

    func retirerFiche(_ e: EntiteDocument) {
        corriger(e) { c in
            if let q = e.qid, !c.qidsRefuses.contains(q) { c.qidsRefuses.append(q) }
            c.fiche = nil
            c.sansFiche = true
        }
    }
}
