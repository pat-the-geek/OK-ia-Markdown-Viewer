import Foundation
import CoreSpotlight
import UniformTypeIdentifiers

/// Option Analytic (1.4) — la recherche dans tout le coffre et les documents analysés, et
/// Spotlight (Patrick, 27/10/2026, fonction Mac n° 5).
///
/// - **La recherche** lit le texte des documents (la prose, sans la syntaxe Markdown :
///   `TexteAnalysable`) et le garde en mémoire tant que l'app est ouverte ; seuls les documents
///   nouveaux ou modifiés sont relus. Plusieurs mots : chacun doit y être, où que ce soit ; entre
///   guillemets, l'expression exacte. Sans tenir compte de la casse ni des accents.
/// - **Spotlight** reçoit chaque document — titre, début, texte entier, et les entités que
///   l'analyse du coffre y a trouvées en mots-clés —, et le retrouve depuis le Mac, l'iPhone ou
///   l'iPad ; le toucher l'ouvre dans md Viewer. Seuls les documents nouveaux ou modifiés sont
///   renvoyés (`Analytic/spotlight.json`). Sans l'option, l'index est vidé.
///
/// Un document s'identifie par sa source : `coffre:` et l'identifiant du rapport
/// (`VaultReport.id`), ou `analyse:` et son chemin dans « Documents analysés ».
@MainActor
final class RechercheCoffre: ObservableObject {
    static let partage = RechercheCoffre()

    enum Source: String, Sendable { case coffre, analyse }

    /// Un document, tel que la recherche le garde.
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
    }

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
    @Published private(set) var documents: [String: Document] = [:]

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
                            url: racine.appendingPathComponent(r.subfolder).appendingPathComponent(r.name),
                            titre: (r.name as NSString).deletingPathExtension,
                            date: AnalyseCoffre.dateDuNom(r.name) ?? r.modified, modifie: r.modified)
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
    private nonisolated static func demanderSiDansICloud(_ f: Fichier, racineCoffre: URL?) -> Bool {
        let scoped = f.source == .coffre && (racineCoffre?.startAccessingSecurityScopedResource() ?? false)
        defer { if scoped { racineCoffre?.stopAccessingSecurityScopedResource() } }
        guard resteDansICloud(f.url) else { return false }
        try? FileManager.default.startDownloadingUbiquitousItem(at: f.url)
        return true
    }

    nonisolated static func resteDansICloud(_ url: URL) -> Bool {
        guard let v = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]),
              v.isUbiquitousItem == true else { return false }
        return v.ubiquitousItemDownloadingStatus == .notDownloaded
    }

    // MARK: La recherche

    /// Met les textes à jour : relit les documents nouveaux ou modifiés, oublie ceux qui ont disparu.
    func actualiser() {
        lecture?.cancel()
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
                let gardes = await Task.detached(priority: .userInitiated) { Self.depuisBase() }.value
                if !gardes.isEmpty, self.documents.isEmpty { self.documents = gardes }
            }
            let tous = await self.fichiers()
            let presents = Set(tous.map(\.id))
            // Ne republier que si un document a disparu : chaque publication redessine la recherche.
            let partis = self.documents.keys.filter { !presents.contains($0) }
            if !partis.isEmpty {
                self.documents = self.documents.filter { presents.contains($0.key) }
                Task.detached(priority: .utility) { BaseCoffre.partage.retirer(partis) }
            }
            let aLire = tous.filter { f in self.documents[f.id].map { $0.modifie < f.modifie } ?? true }
            guard !aLire.isEmpty else { self.etat = .pret; return }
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
                    for d in lus { copie[d.id] = d }
                    self.documents = copie
                    // Dans la base locale aussi, au fil de l'eau : une lecture interrompue ne perd rien.
                    let lignes = lus.map(Self.ligne)
                    self.ecritures += 1
                    Task.detached(priority: .utility) {
                        BaseCoffre.partage.enregistrer(lignes)
                        await MainActor.run { self.ecritures -= 1 }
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
                        if Self.demanderSiDansICloud(f, racineCoffre: racine) { return (nil, true) }
                        guard let brut = Self.lire(f, racineCoffre: racine) else { return (nil, false) }
                        let texte = TexteAnalysable.depuis(brut)
                        return (Document(id: f.id, source: f.source, titre: f.titre, date: f.date, modifie: f.modifie,
                                         texte: texte, plie: Array(RechercheSens.plier(texte).utf8)), false)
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
            // La marque tombe avant l'annonce de la fin : la recherche se refait alors sur tout.
            if self.numeroLecture == numero { self.lectureDepuis = nil }
            self.etat = .pret
            // Des documents attendaient iCloud : une nouvelle lecture dans trente secondes prendra
            // ceux qui sont arrivés (une fois par lecture, tant qu'il en manque).
            if dansICloud > 0, self.numeroLecture == numero {
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(30))
                    guard let self, self.numeroLecture == numero, !self.lectureEnCours else { return }
                    self.actualiser()
                }
            }
        }
    }

    // MARK: La base locale (`BaseCoffre`)

    private var baseLue = false
    /// Des écritures dans la base pas encore faites : l'index n'a pas encore tout.
    private var ecritures = 0

    /// La base sait tout ce que la recherche a en mémoire : on peut lui demander les candidats.
    var baseAJour: Bool { baseLue && ecritures == 0 && !lectureEnCours && BaseCoffre.partage.disponible }

    nonisolated private static func ligne(_ d: Document) -> BaseCoffre.Ligne {
        BaseCoffre.Ligne(id: d.id, source: d.source.rawValue, titre: d.titre, date: d.date, modifie: d.modifie, texte: d.texte)
    }

    nonisolated private static func depuisBase() -> [String: Document] {
        // L'ancienne copie (un JSON dans les caches, quelques heures en développement) n'a plus lieu d'être.
        if let ancien = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("RechercheCoffre-textes.json") {
            try? FileManager.default.removeItem(at: ancien)
        }
        var docs: [String: Document] = [:]
        for l in BaseCoffre.partage.tous() {
            guard let source = Source(rawValue: l.source) else { continue }
            docs[l.id] = Document(id: l.id, source: source, titre: l.titre, date: l.date, modifie: l.modifie,
                                  texte: l.texte, plie: Array(RechercheSens.plier(l.texte).utf8))
        }
        return docs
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
            let tous = await self.fichiers()
            let presents = Set(tous.map(\.id))
            let partis = self.indexes.keys.filter { !presents.contains($0) }
            if !partis.isEmpty {
                try? await index.deleteSearchableItems(withIdentifiers: Array(partis))
                for id in partis { self.indexes[id] = nil }
            }
            let aEnvoyer = tous.filter { f in self.indexes[f.id].map { $0 < f.modifie } ?? true }
            let racine = self.vault?.resolveFolder()
            // Par paquets de 50 : la mémoire reste basse sur un grand coffre.
            for debut in stride(from: 0, to: aEnvoyer.count, by: 50) {
                guard !Task.isCancelled else { break }
                let paquet = Array(aEnvoyer[debut..<min(debut + 50, aEnvoyer.count)])
                let motsCles = Dictionary(uniqueKeysWithValues: paquet.map { f in
                    (f.id, AnalyseCoffre.partage.motsCles(f.source == .coffre ? String(f.id.dropFirst("coffre:".count)) : f.id))
                })
                let elements = await Task.detached { () -> [CSSearchableItem] in
                    paquet.compactMap { f in
                        guard let brut = Self.lire(f, racineCoffre: racine) else { return nil }
                        return Self.element(f, texte: TexteAnalysable.depuis(brut), motsCles: motsCles[f.id] ?? [])
                    }
                }.value
                do {
                    try await index.indexSearchableItems(elements)
                    for f in paquet { self.indexes[f.id] = f.modifie }
                } catch {
                    break
                }
            }
            self.enregistrerSpotlight()
        }
    }

    private nonisolated static func element(_ f: Fichier, texte: String, motsCles: [String]) -> CSSearchableItem {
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
