import Foundation
import CoreSpotlight
import UniformTypeIdentifiers

/// Option Analytic (1.4) — la recherche dans tout le coffre et les documents analysés, et
/// Spotlight (Patrick, 27/10/2026, fonction Mac n° 5).
///
/// - **La recherche** lit le texte des documents (la prose, sans la syntaxe Markdown :
///   `TexteAnalysable`) et le range dans la base locale (`BaseCoffre`, 1.6) ; seuls les documents
///   nouveaux ou modifiés sont relus. En mémoire, une fiche par document : la base choisit les
///   candidats, et seuls leurs textes se chargent. Plusieurs mots : chacun doit y être, où que ce soit ; entre
///   guillemets, l'expression exacte. Sans tenir compte de la casse ni des accents.
/// - **Spotlight** reçoit chaque document — titre, début, texte entier, et les entités que
///   l'analyse du coffre y a trouvées en mots-clés —, et le retrouve depuis le Mac, l'iPhone ou
///   l'iPad ; le toucher l'ouvre dans md Viewer. Seuls les documents nouveaux ou modifiés sont
///   renvoyés (`Analytic/spotlight.json`). Sans l'option, l'index est vidé. 1.6 : les textes
///   viennent de la base locale, pas des fichiers — un fichier libéré dans iCloud reste trouvable,
///   et un appareil client, qui ne lit pas le disque, a son Spotlight.
///
/// Un document s'identifie par sa source : `coffre:` et l'identifiant du rapport
/// (`VaultReport.id`), ou `analyse:` et son chemin dans « Documents analysés ».
@MainActor
final class RechercheCoffre: ObservableObject {
    static let partage = RechercheCoffre()

    enum Source: String, Sendable { case coffre, analyse }

    /// Ce que la recherche garde en mémoire d'un document : sa fiche. Son texte reste dans la base
    /// locale (`BaseCoffre`) et se charge à la demande — un grand coffre tenait tout en mémoire,
    /// deux fois (le texte et sa forme pliée).
    struct Fiche: Sendable, Identifiable {
        let id: String
        let source: Source
        let titre: String
        let date: Date
        let modifie: Date
    }

    /// Un document avec son texte, chargé de la base pour une recherche.
    struct Document: Sendable {
        let id: String
        let source: Source
        let titre: String
        let date: Date
        let modifie: Date
        let texte: String
        /// 1.6 : le texte plié (sans casse ni accents), en octets, pour la recherche par le sens
        /// (`RechercheSens`).
        let plie: [UInt8]
        /// À la lecture seulement, pour la base : le Markdown que lit l'analyse des entités, et son
        /// empreinte (`AnalyseCoffre.empreinte`) — un seul passage sur les fichiers pour les deux.
        var markdown: String = ""
        var empreinte: String = ""

        var fiche: Fiche { Fiche(id: id, source: source, titre: titre, date: date, modifie: modifie) }
    }

    // MARK: La date d'un document

    /// 1.7 — La date d'un document, celle qui le range dans les listes du coffre (Patrick,
    /// 8/12/2026 : « on doit avoir les plus récents d'abord ») : celle de son en-tête (`date:`),
    /// sinon celle de son nom, sinon celle de sa modification. L'app réécrit un fichier pour ses
    /// annotations ou ses entités, et sa date de modification change : un document du 22 novembre
    /// passait en tête le 7 décembre. Le jour même, l'heure de la modification départage.
    nonisolated static func dateDuDocument(entete: Date?, nom: String, modifie: Date) -> Date {
        guard let jour = entete ?? dateDansLeNom(nom) else { return modifie }
        return Calendar.current.isDate(jour, inSameDayAs: modifie) ? modifie : jour
    }

    /// La date de l'en-tête YAML (`date: 2026-11-22`), s'il y en a une.
    nonisolated static func dateEntete(_ texte: String) -> Date? {
        var corps = Substring(texte.hasPrefix("\u{FEFF}") ? String(texte.dropFirst()) : texte)
        guard corps.hasPrefix("---\n") || corps.hasPrefix("---\r\n") else { return nil }
        corps = corps.drop { $0 != "\n" }.dropFirst()
        for ligne in corps.prefix(4000).split(whereSeparator: \.isNewline) {
            let l = ligne.trimmingCharacters(in: .whitespaces)
            if l == "---" || l == "..." { return nil }
            guard l.lowercased().hasPrefix("date:") else { continue }
            let valeur = l.dropFirst(5).trimmingCharacters(in: CharacterSet(charactersIn: " \"'\t"))
            return AnalyseCoffre.dateDuNom(String(valeur.prefix(10)))
        }
        return nil
    }

    /// Une date AAAA-MM-JJ n'importe où dans le nom (« musique-hebdo-2026-11-29.md »).
    nonisolated static func dateDansLeNom(_ nom: String) -> Date? {
        let u = Array(nom.utf8)
        guard u.count >= 10 else { return nil }
        for i in 0...(u.count - 10) where u[i + 4] == UInt8(ascii: "-") && u[i + 7] == UInt8(ascii: "-") {
            if let d = AnalyseCoffre.dateDuNom(String(decoding: u[i..<(i + 10)], as: UTF8.self)) { return d }
        }
        return nil
    }

    /// La date d'un rapport du coffre : celle de sa fiche (l'en-tête lu), sinon celle de son nom.
    func dateDuRapport(_ r: VaultReport) -> Date {
        documents["coffre:" + r.id]?.date ?? Self.dateDuDocument(entete: nil, nom: r.name, modifie: r.modified)
    }

    /// La version de cette datation : un Mac qui l'a appliquée à tout son coffre le dit aux
    /// appareils reliés (`dates`), qui reprennent alors toutes les fiches.
    nonisolated static let versionDates = 1
    nonisolated static let cleDates = "okia.recherche.datesDocuments"

    /// Un document trouvé.
    struct Resultat: Identifiable, Sendable {
        let id: String
        let source: Source
        let titre: String
        let date: Date
        let occurrences: Int
        /// Le passage autour de la première occurrence, « … » aux bords coupés.
        let extrait: String
        /// Ce que le document cherchera une fois ouvert : la requête entière si elle s'y trouve
        /// telle quelle, sinon son premier terme.
        let aChercher: String
    }

    /// Un document à lire : où il est, et sa date de modification.
    private struct Fichier: Sendable {
        let id: String
        let source: Source
        let url: URL
        let titre: String
        let date: Date
        let modifie: Date
    }

    enum Etat: Equatable {
        case inactif
        case lecture(fait: Int, total: Int)
        case pret
    }

    @Published private(set) var etat: Etat = .inactif
    @Published private(set) var documents: [String: Fiche] = [:]

    private weak var vault: VaultStore?
    private var lecture: Task<Void, Never>?
    /// Le début de la lecture en cours, et son numéro : effacé à la fin, quelle qu'elle soit.
    private var lectureDepuis: Date?
    private var numeroLecture = 0

    /// Une lecture tourne vraiment, depuis moins de trente secondes. Au-delà, elle est tenue pour
    /// bloquée (un fichier iCloud qui ne vient pas) et la suivante repart : sans cela, la recherche
    /// attendait une lecture qui ne finissait jamais (Patrick, 30/11/2026, build 206 : « La recherche
    /// ne fonctionne plus »).
    var lectureEnCours: Bool {
        lectureDepuis.map { Date().timeIntervalSince($0) < 30 } ?? false
    }
    private var spotlight: Task<Void, Never>?

    /// Ce que Spotlight a déjà reçu : identifiant → date de modification.
    private var indexes: [String: Date] = [:]
    private let fichierSpotlight: URL = {
        let dossier = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                     appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        return dossier.appendingPathComponent("Analytic/spotlight.json")
    }()

    private init() {
        if let data = try? Data(contentsOf: fichierSpotlight),
           let lu = try? JSONDecoder().decode([String: Date].self, from: data) {
            indexes = lu
        }
    }

    /// Le coffre de l'app — à brancher une fois, au lancement.
    func brancher(_ vault: VaultStore) {
        self.vault = vault
    }

    // MARK: Les sources

    /// Les rapports du coffre et les documents analysés (sans l'option : aucun).
    private func fichiers() async -> [Fichier] {
        guard AchatAnalytic.partage.acces else { return [] }
        // La liste du coffre se met en forme hors du fil principal (dates des noms, chemins).
        var liste: [Fichier] = []
        if let vault, let racine = vault.resolveFolder() {
            let rapports = vault.reports.filter(\.downloaded)
            liste = await Task.detached { () -> [Fichier] in
                rapports.map { r in
                    Fichier(id: "coffre:" + r.id, source: .coffre,
                            url: r.url(dans: racine),
                            titre: (r.name as NSString).deletingPathExtension,
                            date: Self.dateDuDocument(entete: nil, nom: r.name, modifie: r.modified), modifie: r.modified)
                }
            }.value
        }
        // Le conteneur iCloud se lit hors du fil principal.
        let analyses = await Task.detached { () -> [Fichier] in
            let racine = RangementDocuments.dossierAnalyses().path
            return RangementDocuments.documents().map { d in
                let modifie = (try? d.url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? d.date
                let chemin = d.url.path.hasPrefix(racine) ? String(d.url.path.dropFirst(racine.count)) : d.url.lastPathComponent
                return Fichier(id: "analyse:" + chemin, source: .analyse, url: d.url, titre: d.nom,
                               date: d.date, modifie: modifie)
            }
        }.value
        return liste + analyses
    }

    /// Lit le texte d'un fichier du coffre ou des documents analysés.
    private nonisolated static func lire(_ f: Fichier, racineCoffre: URL?) -> String? {
        let scoped = f.source == .coffre && (racineCoffre?.startAccessingSecurityScopedResource() ?? false)
        defer { if scoped { racineCoffre?.stopAccessingSecurityScopedResource() } }
        // Resté dans iCloud (l'iPhone libère les fichiers ; ils gardent leur nom, sans le contenu) :
        // le lire le rapatriait d'un bloc, un document à la fois — une demi-minute chacun en 5G
        // (Patrick, 30/11/2026 : « Recherche qui rame », 10 documents sur 56 en cinq minutes). Le
        // téléchargement est demandé, sans l'attendre ; une lecture suivante le prendra.
        if Self.resteDansICloud(f.url) {
            try? FileManager.default.startDownloadingUbiquitousItem(at: f.url)
            return nil
        }
        // Sans le bloc des annotations inscrites : la recherche porte sur le document.
        return (try? String(contentsOf: f.url, encoding: .utf8)).map(AnnotationsIntegrees.sans)
    }

    /// Resté dans iCloud ? Alors son téléchargement est demandé (sans l'attendre).
    private nonisolated static func demanderSiDansICloud(_ f: Fichier, racineCoffre: URL?, rapatrier: Bool = true) -> Bool {
        let scoped = f.source == .coffre && (racineCoffre?.startAccessingSecurityScopedResource() ?? false)
        defer { if scoped { racineCoffre?.stopAccessingSecurityScopedResource() } }
        guard resteDansICloud(f.url) else { return false }
        if rapatrier { try? FileManager.default.startDownloadingUbiquitousItem(at: f.url) }
        return true
    }

    nonisolated static func resteDansICloud(_ url: URL) -> Bool {
        guard let v = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]),
              v.isUbiquitousItem == true else { return false }
        return v.ubiquitousItemDownloadingStatus == .notDownloaded
    }

    // MARK: La recherche

    /// Met les textes à jour : relit les documents nouveaux ou modifiés, oublie ceux qui ont disparu.
    /// `rapatrier` : demander à iCloud les fichiers libérés (la recherche ouverte) ; en arrière-plan,
    /// ils sont laissés de côté — l'iPhone ne télécharge pas le coffre entier à chaque lancement.
    func actualiser(rapatrier: Bool = true) {
        // 1.6 : un appareil client ne lit jamais le disque (`ClientMac`) : sa base vient du Mac.
        if ModeCoffre.courant == .client {
            Task { await rechargerDepuisLaBase() }
            return
        }
        lecture?.cancel()
        vignettes?.cancel()
        numeroLecture += 1
        let numero = numeroLecture
        lectureDepuis = Date()
        lecture = Task { [weak self] in
            guard let self else { return }
            // La marque tombe à la fin de CETTE lecture seulement (une lecture annulée finit après
            // le début de la suivante).
            defer { if self.numeroLecture == numero { self.lectureDepuis = nil } }
            // Au premier passage, les textes de la base locale (`BaseCoffre`) : seuls les documents
            // modifiés depuis seront relus (chaque lancement relisait tout le coffre).
            if self.documents.isEmpty, !self.baseLue {
                self.baseLue = true
                let gardes = await Task.detached(priority: .userInitiated) { Self.fichesDeLaBase() }.value
                if !gardes.isEmpty, self.documents.isEmpty { self.documents = gardes }
            }
            let tous = await self.fichiers()
            let presents = Set(tous.map(\.id))
            // Ne republier que si un document a disparu : chaque publication redessine la recherche.
            let partis = self.documents.keys.filter { !presents.contains($0) }
            if !partis.isEmpty {
                self.documents = self.documents.filter { presents.contains($0.key) }
                for id in partis { self.enAttente[id] = nil }
                Task.detached(priority: .utility) { BaseCoffre.partage.retirer(partis) }
            }
            // 1.7 : une fois, tout le coffre relu pour la date de l'en-tête de chaque document.
            let relireDates = UserDefaults.standard.integer(forKey: Self.cleDates) < Self.versionDates
            let aLire = relireDates ? tous : tous.filter { f in self.documents[f.id].map { $0.modifie < f.modifie } ?? true }
            guard !aLire.isEmpty else {
                self.etat = .pret
                self.rangerLesApercus(tous, racine: self.vault?.resolveFolder())
                self.indexerSpotlight()
                return
            }
            let racine = self.vault?.resolveFolder()
            self.etat = .lecture(fait: 0, total: aLire.count)
            // Quatre documents à la fois : un fichier lent (iCloud qui le rapatrie) ne bloque plus
            // les autres. Ce qui est lu devient cherchable au fil de l'eau, au plus deux fois par
            // seconde — chaque publication redessine la recherche (Patrick, 30/11/2026, capture :
            // « Lecture des documents… 0 sur 56 », la recherche ne trouvait rien).
            var lus: [Document] = []
            var fait = 0
            var publieLe = Date()
            @MainActor func publier(_ forcer: Bool) {
                guard forcer || Date().timeIntervalSince(publieLe) >= 0.5 else { return }
                if !lus.isEmpty {
                    var copie = self.documents
                    for d in lus { copie[d.id] = d.fiche; self.enAttente[d.id] = d }
                    self.documents = copie
                    // Dans la base locale, au fil de l'eau : une lecture interrompue ne perd rien. Le
                    // texte ne quitte la mémoire qu'une fois écrit (la même version : relu entre-temps,
                    // le document attend sa propre écriture).
                    let ecrits = lus
                    Task.detached(priority: .utility) {
                        guard BaseCoffre.partage.enregistrer(ecrits.map(Self.ligne)) else { return }
                        await MainActor.run {
                            for d in ecrits where self.enAttente[d.id]?.modifie == d.modifie { self.enAttente[d.id] = nil }
                        }
                    }
                    lus.removeAll()
                }
                self.etat = .lecture(fait: fait, total: aLire.count)
                publieLe = Date()
            }
            var dansICloud = 0
            await withTaskGroup(of: (Document?, Bool).self) { groupe in
                var suivant = 0
                func lancer() {
                    guard suivant < aLire.count else { return }
                    let f = aLire[suivant]
                    suivant += 1
                    groupe.addTask {
                        if Self.demanderSiDansICloud(f, racineCoffre: racine, rapatrier: rapatrier) { return (nil, true) }
                        guard let brut = Self.lire(f, racineCoffre: racine) else { return (nil, false) }
                        let texte = TexteAnalysable.depuis(brut)
                        let markdown = AnalyseCoffre.markdownAnalyse(brut)
                        // 1.7 : la date de l'en-tête, s'il y en a une (`dateDuDocument`).
                        let date = Self.dateEntete(brut).map { Self.dateDuDocument(entete: $0, nom: "", modifie: f.modifie) } ?? f.date
                        return (Document(id: f.id, source: f.source, titre: f.titre, date: date, modifie: f.modifie,
                                         texte: texte, plie: Array(RechercheSens.plier(texte).utf8),
                                         markdown: markdown, empreinte: AnalyseCoffre.empreinteDuMarkdown(markdown)), false)
                    }
                }
                for _ in 0..<4 { lancer() }
                while let (doc, iCloud) = await groupe.next() {
                    fait += 1
                    if iCloud { dansICloud += 1 }
                    if let doc { lus.append(doc) }
                    publier(false)
                    // Annulée : ce qui est lu est gardé, rien de plus n'est lancé.
                    if !Task.isCancelled { lancer() }
                }
            }
            publier(true)
            guard !Task.isCancelled else { return }
            if relireDates { UserDefaults.standard.set(Self.versionDates, forKey: Self.cleDates) }
            // La marque tombe avant l'annonce de la fin : la recherche se refait alors sur tout.
            if self.numeroLecture == numero { self.lectureDepuis = nil }
            self.etat = .pret
            // Des documents attendaient iCloud : une nouvelle lecture dans trente secondes prendra
            // ceux qui sont arrivés (une fois par lecture, tant qu'il en manque).
            // 1.6 : les aperçus de l'accueil des documents nouveaux ou modifiés, dans la base ; et
            // Spotlight, qui prend ses textes dans la base.
            self.rangerLesApercus(tous, racine: racine)
            self.indexerSpotlight()
            if self.changementPendantLecture, self.numeroLecture == numero {
                self.changementPendantLecture = false
                self.surChangementDuCoffre()
            }
            if dansICloud > 0, rapatrier, self.numeroLecture == numero {
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(30))
                    guard let self, self.numeroLecture == numero, !self.lectureEnCours else { return }
                    self.actualiser()
                }
            }
        }
    }

    // MARK: Les aperçus de l'accueil (1.6)

    private var vignettes: Task<Void, Never>?

    /// Range dans la base l'aperçu des documents qui n'en ont pas, ou un d'une autre version : un
    /// à la fois, en arrière-plan, après la lecture.
    private func rangerLesApercus(_ fichiers: [Fichier], racine: URL?) {
        vignettes?.cancel()
        let parId = Dictionary(fichiers.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        vignettes = Task.detached(priority: .background) {
            guard BaseCoffre.partage.disponible else { return }
            for id in BaseCoffre.partage.sansApercu(parId.mapValues(\.url.path)) {
                if Task.isCancelled { return }
                guard let f = parId[id] else { continue }
                await ApercusDocuments.rangerDansLaBase(id: id, url: f.url, portee: f.source == .coffre ? racine : nil)
            }
        }
    }

    /// La liste du coffre a changé (`AnalyseAutomatique`) : les documents nouveaux ou modifiés sont
    /// lus tout de suite, en arrière-plan — leurs textes, leur Markdown et leur aperçu dans la base —,
    /// sans rapatrier d'iCloud ce que l'iPhone a libéré. Une lecture en cours suit son cours.
    func surChangementDuCoffre() {
        guard AchatAnalytic.partage.acces, BaseCoffre.partage.disponible, ModeCoffre.courant != .client else { return }
        changement?.cancel()
        changement = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard let self, !Task.isCancelled else { return }
            // Une lecture tourne : elle a peut-être déjà passé ce fichier. Le changement est gardé, et
            // le coffre relu dès qu'elle finit (Patrick, 14/12/2026 : « La vignette ne s'affiche pas »
            // — un rapport écrit par une routine, ses images ajoutées pendant la lecture qui avait pris
            // son texte seul ; sa carte restait sans image jusqu'à la lecture suivante).
            if self.lectureEnCours { self.changementPendantLecture = true; return }
            self.actualiser(rapatrier: false)
        }
    }
    private var changement: Task<Void, Never>?
    /// Un changement du coffre arrivé pendant une lecture : une autre la suit.
    private var changementPendantLecture = false

    /// 1.6, appareil client : les fiches de la base, que la synchronisation avec le Mac vient de
    /// remplir (`ClientMac`).
    func rechargerDepuisLaBase() async {
        let fiches = await Task.detached(priority: .userInitiated) { Self.fichesDeLaBase() }.value
        documents = fiches
        baseLue = true
        etat = .pret
        indexerSpotlight()
    }

    /// Réglages ▸ « Régénérer la base » : textes et aperçus vidés, puis relus depuis les fichiers du
    /// coffre. L'analyse des entités reste.
    func regenerer() async {
        lecture?.cancel()
        vignettes?.cancel()
        changement?.cancel()
        documents = [:]
        enAttente = [:]
        baseLue = true
        etat = .inactif
        await Task.detached(priority: .userInitiated) { BaseCoffre.partage.vider() }.value
        ApercusDocuments.partage.toutOublier()
        FriseCoffre.oublier()
        actualiser()
    }

    // MARK: La base locale (`BaseCoffre`)

    private var baseLue = false
    /// Les documents lus, pas encore écrits dans la base : la recherche les prend ici. La base
    /// absente (impossible à ouvrir), toute la lecture y reste — la recherche d'avant la 1.6.
    private var enAttente: [String: Document] = [:]

    nonisolated private static func ligne(_ d: Document) -> BaseCoffre.Ligne {
        BaseCoffre.Ligne(id: d.id, source: d.source.rawValue, titre: d.titre, date: d.date, modifie: d.modifie,
                         texte: d.texte, plie: String(decoding: d.plie, as: UTF8.self),
                         markdown: d.markdown, empreinte: d.empreinte)
    }

    nonisolated private static func fichesDeLaBase() -> [String: Fiche] {
        // L'ancienne copie (un JSON dans les caches, quelques heures en développement) n'a plus lieu d'être.
        if let ancien = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("RechercheCoffre-textes.json") {
            try? FileManager.default.removeItem(at: ancien)
        }
        var fiches: [String: Fiche] = [:]
        for l in BaseCoffre.partage.fiches() {
            guard let source = Source(rawValue: l.source) else { continue }
            fiches[l.id] = Fiche(id: l.id, source: source, titre: l.titre, date: l.date, modifie: l.modifie)
        }
        return fiches
    }

    /// Ces documents, textes compris : de la base, ou de la lecture qui attend d'y être écrite.
    /// Dans l'ordre demandé ; ceux qui ne sont plus dans le coffre sont laissés de côté.
    func charger(_ ids: [String]) async -> [Document] {
        let attente = enAttente
        let fiches = documents
        let deBase = ids.filter { attente[$0] == nil && fiches[$0] != nil }
        let lignes = await Task.detached(priority: .userInitiated) { BaseCoffre.partage.textes(deBase) }.value
        var parId: [String: Document] = [:]
        for l in lignes {
            guard let f = fiches[l.id] else { continue }
            parId[l.id] = Document(id: f.id, source: f.source, titre: f.titre, date: f.date, modifie: f.modifie,
                                   texte: l.texte, plie: Array(l.plie.utf8))
        }
        for id in ids { if let d = attente[id] { parId[id] = d } }
        return ids.compactMap { parId[$0] }
    }

    /// Les identifiants qui attendent d'être écrits (d'une source, ou de toutes).
    private func idsEnAttente(_ source: Source?) -> [String] {
        enAttente.values.filter { d in source.map { d.source == $0 } ?? true }.map(\.id)
    }

    /// Les candidats de la base, et ceux qui attendent d'y être : sans doublon, dans l'ordre.
    func avecAttente(_ ids: [String], _ source: Source?) -> [String] {
        var vus = Set<String>()
        return (ids + idsEnAttente(source)).filter { documents[$0] != nil && vus.insert($0).inserted }
    }

    /// La recherche par les mots dans tout le coffre (d'une source, ou des deux) : la base trouve
    /// les documents qui portent tous les termes, seuls les 300 plus riches sont chargés et notés.
    func chercher(_ requete: String, source: Source?) async -> [Resultat] {
        let aiguilles = Self.termes(requete).map(RechercheSens.plier).filter { !$0.isEmpty }
        guard !aiguilles.isEmpty else { return [] }
        let src = source?.rawValue
        let trouves = await Task.detached(priority: .userInitiated) {
            BaseCoffre.partage.portantTous(aiguilles, source: src, limite: 300)
        }.value
        let docs = await charger(avecAttente(trouves ?? [], source))
        return await Task.detached(priority: .userInitiated) { Self.chercher(requete, dans: docs) }.value
    }

    /// Ce que la base dit de ces formes dans tout le coffre (d'une source, ou des deux) : combien
    /// de documents portent chacune, la longueur moyenne, et la présence de chacune dans chaque
    /// document. Nil : la base n'a pas pu répondre.
    func presences(_ formes: [String], source: Source?) async -> [BaseCoffre.Presence]? {
        let aiguilles = formes.map(RechercheSens.plier)
        let src = source?.rawValue
        return await Task.detached(priority: .userInitiated) { BaseCoffre.partage.presences(aiguilles, source: src) }.value
    }

    /// La recherche par le sens dans tout le coffre : la base pèse chaque variante par sa rareté
    /// dans tout le coffre, et choisit les `limite` documents qui en portent le plus ; seuls ceux-là
    /// sont chargés et notés (BM25, avec les raretés du coffre entier).
    func chercher(termes: [RechercheSens.Terme], source: Source?, limite: Int = 300) async -> [Resultat] {
        guard !termes.isEmpty else { return [] }
        let variantes = termes.map(\.variantes)
        let presences = await presences(variantes.flatMap { $0.map(\.texte) }, source: source)
        var ids: [String] = []
        var global: RechercheSens.Global?
        if let presences, !presences.isEmpty {
            let total = Double(presences.count)
            var presents: [[Int]] = variantes.map { [Int](repeating: 0, count: $0.count) }
            // La n-ième forme envoyée à la base : son terme, sa variante.
            let positions: [(Int, Int)] = variantes.enumerated().flatMap { t, vs in vs.indices.map { (t, $0) } }
            for p in presences { for (n, porte) in p.porte.enumerated() where porte { presents[positions[n].0][positions[n].1] += 1 } }
            let poids = positions.map { t, j in
                variantes[t][j].poids * log(1 + (total - Double(presents[t][j]) + 0.5) / (Double(presents[t][j]) + 0.5))
            }
            let notes: [(String, Double)] = presences.compactMap { p in
                var parTerme = [Double](repeating: 0, count: variantes.count)
                for (n, porte) in p.porte.enumerated() where porte {
                    parTerme[positions[n].0] = max(parTerme[positions[n].0], poids[n])
                }
                let s = parTerme.reduce(0, +)
                return s > 0 ? (p.id, s) : nil
            }
            ids = notes.sorted { $0.1 > $1.1 }.prefix(limite).map(\.0)
            let longueur = Double(presences.reduce(0) { $0 + $1.longueur }) / total
            global = RechercheSens.Global(total: total, presents: presents, longueurMoyenne: max(1, longueur))
        }
        let docs = await charger(avecAttente(ids, source))
        let g = global
        return await Task.detached(priority: .userInitiated) { Self.chercher(termes: termes, dans: docs, global: g) }.value
    }

    /// Relit ce qui a changé (seuls les documents nouveaux ou modifiés sont lus) et attend la fin
    /// de la lecture, `secondes` au plus. Pour qui cherche sans la feuille de recherche (le serveur
    /// MCP, « Interroger le coffre ») : sans cela, un document arrivé après la première lecture
    /// leur restait invisible.
    func aJour(secondes: Double = 60) async {
        // Une lecture en cours se poursuit : la relancer perdait les documents lus mais pas encore
        // rangés (par paquets de vingt-cinq). Bloquée, elle est relancée.
        if !lectureEnCours { actualiser() }
        guard let tache = lecture else { return }
        await withTaskGroup(of: Void.self) { groupe in
            groupe.addTask { await tache.value }
            groupe.addTask { try? await Task.sleep(for: .seconds(secondes)) }
            await groupe.next()
            groupe.cancelAll()
        }
    }

    /// Les termes d'une requête : les mots, et les expressions entre guillemets.
    nonisolated static func termes(_ requete: String) -> [String] {
        var termes: [String] = []
        var reste = requete
        let guillemets = #"[«"“]\s*([^»"”]+?)\s*[»"”]"#
        while let r = reste.range(of: guillemets, options: .regularExpression) {
            let expression = reste[r].trimmingCharacters(in: CharacterSet(charactersIn: "«»\"“” "))
            if !expression.isEmpty { termes.append(expression) }
            reste.replaceSubrange(r, with: " ")
        }
        termes += reste.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            .map { $0.trimmingCharacters(in: .punctuationCharacters) }
            .filter { !$0.isEmpty }
        return termes
    }

    /// Les documents qui portent tous les termes, les plus pertinents d'abord : le titre compte
    /// beaucoup, puis le nombre d'occurrences ; à égalité, le plus récent.
    nonisolated static func chercher(_ requete: String, dans documents: [Document]) -> [Resultat] {
        let termes = termes(requete)
        guard !termes.isEmpty else { return [] }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let entiere = requete.trimmingCharacters(in: .whitespaces)
            .trimmingCharacters(in: CharacterSet(charactersIn: "«»\"“” "))
        // D'abord le texte plié en octets (`memmem`) : seuls les documents qui portent tous les
        // termes passent à la comparaison sans casse ni accents, lente sur de longs rapports — elle
        // parcourait tout le coffre à chaque fournée de la lecture.
        let aiguilles = termes.map { Array(RechercheSens.plier($0).utf8) }
        let titresPlies = Dictionary(documents.map { ($0.id, Array(RechercheSens.plier($0.titre).utf8)) },
                                     uniquingKeysWith: { a, _ in a })
        var trouves: [(Resultat, Int)] = []
        for d in documents {
            let titre = titresPlies[d.id] ?? []
            guard aiguilles.allSatisfy({ Self.contient(d.plie, $0) || Self.contient(titre, $0) }) else { continue }
            var occurrences = 0, score = 0
            var premiere: Range<String.Index>?
            var manque = false
            for t in termes {
                let dansTitre = d.titre.range(of: t, options: options) != nil
                var n = 0
                var debut = d.texte.startIndex
                while n < 200, let r = d.texte.range(of: t, options: options, range: debut..<d.texte.endIndex) {
                    // L'extrait part de l'occurrence la plus haute dans le document, tous termes confondus.
                    if n == 0, premiere.map({ r.lowerBound < $0.lowerBound }) ?? true { premiere = r }
                    n += 1; debut = r.upperBound
                }
                if n == 0 && !dansTitre { manque = true; break }
                occurrences += n
                score += n + (dansTitre ? 50 : 0)
            }
            guard !manque else { continue }
            let tel = termes.count > 1 && d.texte.range(of: entiere, options: options) != nil
            trouves.append((Resultat(id: d.id, source: d.source, titre: d.titre, date: d.date,
                                     occurrences: occurrences,
                                     extrait: premiere.map { extrait(d.texte, autour: $0) } ?? String(d.texte.prefix(160)),
                                     aChercher: tel ? entiere : termes[0]),
                            score + (tel ? 30 : 0)))
        }
        return trouves.sorted { ($0.1, $0.0.date) > ($1.1, $1.0.date) }.map(\.0)
    }

    /// L'aiguille est-elle dans le foin (octets du texte plié) ?
    nonisolated static func contient(_ foin: [UInt8], _ aiguille: [UInt8]) -> Bool {
        guard !aiguille.isEmpty, foin.count >= aiguille.count else { return aiguille.isEmpty }
        return foin.withUnsafeBufferPointer { f in
            aiguille.withUnsafeBufferPointer { a in
                guard let fb = f.baseAddress, let ab = a.baseAddress else { return false }
                return memmem(fb, f.count, ab, a.count) != nil
            }
        }
    }

    /// Le passage autour d'une occurrence, coupé aux mots, sur une ligne.
    nonisolated static func extrait(_ texte: String, autour r: Range<String.Index>) -> String {
        let avant = texte.index(r.lowerBound, offsetBy: -70, limitedBy: texte.startIndex) ?? texte.startIndex
        let apres = texte.index(r.upperBound, offsetBy: 130, limitedBy: texte.endIndex) ?? texte.endIndex
        var s = String(texte[avant..<apres])
        if avant > texte.startIndex, let espace = s.firstIndex(where: \.isWhitespace) { s = "…" + s[s.index(after: espace)...] }
        if apres < texte.endIndex, let espace = s.lastIndex(where: \.isWhitespace) { s = s[..<espace] + "…" }
        return s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    // MARK: Spotlight

    nonisolated static let domaines = ["coffre", "analyse"]

    /// Envoie à Spotlight les documents nouveaux ou modifiés, retire ceux qui ont disparu. Sans
    /// l'option, vide l'index. Peu après l'appel : un lot d'imports n'envoie qu'une fois.
    ///
    /// 1.6 (étape 8 de la base locale) : les documents sont ceux de la base, leurs textes s'y
    /// chargent par paquets — aucun fichier n'est relu, ni rapatrié d'iCloud. Tant que la lecture
    /// du coffre n'a pas fini, rien ne part : sa fin rappelle Spotlight.
    func indexerSpotlight() {
        #if DEBUG
        // Les documents de démonstration des captures n'ont rien à faire dans Spotlight.
        if ModeDemo.actif { return }
        #endif
        spotlight?.cancel()
        spotlight = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard let self, !Task.isCancelled else { return }
            let index = CSSearchableIndex.default()
            guard AchatAnalytic.partage.acces else {
                // Au lancement, l'option paraît fermée tant que l'App Store n'a pas répondu.
                if AchatAnalytic.partage.accesConnu, !self.indexes.isEmpty {
                    try? await index.deleteSearchableItems(withDomainIdentifiers: Self.domaines)
                    self.indexes = [:]; self.enregistrerSpotlight()
                }
                return
            }
            // Les documents de la base, une fois la lecture finie : avant, une liste encore vide
            // effacerait tout Spotlight.
            guard self.etat == .pret, !self.lectureEnCours else { return }
            let tous = Array(self.documents.values)
            let presents = Set(tous.map(\.id))
            let partis = self.indexes.keys.filter { !presents.contains($0) }
            if !partis.isEmpty {
                try? await index.deleteSearchableItems(withIdentifiers: Array(partis))
                for id in partis { self.indexes[id] = nil }
            }
            let aEnvoyer = tous.filter { f in self.indexes[f.id].map { $0 < f.modifie } ?? true }
            #if DEBUG
            print("[spotlight] dans la base :", tous.count, "· à envoyer :", aEnvoyer.count, "· retirés :", partis.count)
            #endif
            // Par paquets de 50 : la mémoire reste basse sur un grand coffre.
            for debut in stride(from: 0, to: aEnvoyer.count, by: 50) {
                guard !Task.isCancelled else { break }
                let paquet = Array(aEnvoyer[debut..<min(debut + 50, aEnvoyer.count)])
                let motsCles = Dictionary(uniqueKeysWithValues: paquet.map { f in
                    (f.id, AnalyseCoffre.partage.motsCles(f.source == .coffre ? String(f.id.dropFirst("coffre:".count)) : f.id))
                })
                let documents = await self.charger(paquet.map(\.id))
                let elements = await Task.detached { () -> [CSSearchableItem] in
                    documents.map { Self.element($0, motsCles: motsCles[$0.id] ?? []) }
                }.value
                do {
                    try await index.indexSearchableItems(elements)
                    for d in documents { self.indexes[d.id] = d.modifie }
                } catch {
                    break
                }
            }
            self.enregistrerSpotlight()
        }
    }

    private nonisolated static func element(_ f: Document, motsCles: [String]) -> CSSearchableItem {
        let texte = f.texte
        let a = CSSearchableItemAttributeSet(contentType: .text)
        a.title = f.titre
        a.displayName = f.titre
        a.contentDescription = String(texte.prefix(300))
        a.textContent = String(texte.prefix(200_000))
        a.contentCreationDate = f.date
        a.contentModificationDate = f.modifie
        if !motsCles.isEmpty { a.keywords = motsCles }
        let item = CSSearchableItem(uniqueIdentifier: f.id, domainIdentifier: f.source.rawValue, attributeSet: a)
        // Sans date, Spotlight oublie l'élément au bout d'un mois.
        item.expirationDate = .distantFuture
        return item
    }

    private func enregistrerSpotlight() {
        try? FileManager.default.createDirectory(at: fichierSpotlight.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(indexes) { try? data.write(to: fichierSpotlight, options: .atomic) }
    }

    // MARK: Ouvrir

    /// Le fichier d'un document des documents analysés, d'après son identifiant.
    nonisolated static func urlAnalyse(_ id: String) -> URL? {
        guard id.hasPrefix("analyse:") else { return nil }
        let chemin = String(id.dropFirst("analyse:".count))
        return RangementDocuments.dossierAnalyses().appendingPathComponent(chemin)
    }
}
