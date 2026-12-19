import SwiftUI
import AppIntents
import CoreSpotlight
import os

extension Notification.Name {
    /// Posted by the macOS File ▸ Open menu command; observed by RootView.
    static let okiaOpenFile = Notification.Name("okia.openFile")
    /// Importer Word, PDF ou PowerPoint (option Analytic) : Fichier ▸ Importer sur Mac, menu « … »
    /// et accueil ailleurs.
    static let okiaImporter = Notification.Name("okia.importer")
    /// L'analyse de tout le coffre (option Analytic) : Fichier ▸ Analyser le coffre sur Mac, l'en-tête
    /// du coffre ailleurs.
    static let okiaAnalyseCoffre = Notification.Name("okia.analyseCoffre")
    /// Ouvre un rapport du coffre par son identifiant (`VaultReport.id`) — depuis la fiche d'une
    /// entité, « Dans le coffre ».
    static let okiaOuvrirRapport = Notification.Name("okia.ouvrirRapport")
    /// Le dossier d'import surveillé (option Analytic, Mac) : Fichier ▸ Dossier d'import surveillé…
    static let okiaDossierSurveille = Notification.Name("okia.dossierSurveille")
    /// La recherche dans tout le coffre (option Analytic) : Fichier ▸ Rechercher dans le coffre… sur
    /// Mac, l'en-tête du coffre ailleurs.
    static let okiaRechercheCoffre = Notification.Name("okia.rechercheCoffre")
    /// Interroger le coffre sur l'appareil (option Analytic, 1.6) : Fichier ▸ Interroger le coffre…
    /// sur Mac, la barre de l'accueil et la recherche du coffre ailleurs.
    static let okiaInterrogerCoffre = Notification.Name("okia.interrogerCoffre")
    /// La liste de toutes les annotations (option Analytic, 1.5.1) : Fichier ▸ Toutes les
    /// annotations sur Mac, la barre de l'accueil ailleurs.
    static let okiaAnnotations = Notification.Name("okia.annotations")
    /// 1.7 : l'aide de md Viewer (menu Réglages de l'accueil, menu Aide du Mac).
    static let okiaAide = Notification.Name("okia.aide")
    /// 1.7 : « Nouveautés de la 1.7 » (menu de l'accueil, menu Aide du Mac).
    static let okiaNouveautes = Notification.Name("okia.nouveautes")
    /// Tous les fichiers du coffre, par dossier (1.6) : Fichier ▸ Fichiers du coffre… sur Mac, la
    /// barre de l'accueil ailleurs.
    static let okiaFichiersCoffre = Notification.Name("okia.fichiersCoffre")
    /// 1.7 : « Nouveau document » ailleurs que dans le coffre — choisir le dossier dans Fichiers.
    static let okiaNouveauAilleurs = Notification.Name("okia.nouveauAilleurs")
}

/// Holds the currently displayed document and any load error.
@MainActor
final class DocumentStore: ObservableObject {
    @Published var document: MarkdownDocument? {
        didSet {
            noterChangement(de: oldValue)
            // 1.6 : un document du coffre affiché est lu (`LecturesCoffre`).
            if let u = document?.sourceURL { LecturesCoffre.partage.noterLecture(de: u) }
        }
    }

    // MARK: Le retour au document précédent (1.6)

    /// Les documents quittés pour un autre, du plus ancien au plus récent : le bouton de retour du
    /// lecteur y revient (Patrick, 1/12/2026 : « Lorsqu'on ouvre un document depuis un document on
    /// doit pouvoir revenir au document précédent », puis « Idem si on ouvre un document depuis une
    /// entité ou un autre panel »). Quel que soit le chemin — un lien, la fiche d'une entité, la
    /// recherche, l'analyse, la frise, les annotations, les fichiers du coffre —, le document qu'on
    /// lisait y entre. L'accueil efface l'historique ; le même fichier relu (une mise à jour, des
    /// notes écrites) n'y entre pas.
    @Published private(set) var precedents: [Precedent] = []
    private var enRetour = false

    /// Un pas en arrière : le document quitté, et la fiche d'entité d'où l'on est parti s'il y en
    /// avait une — le retour la rouvre (Patrick, 1/12/2026 : « Lorsque je viens d'un doc puis entité
    /// puis doc. Je dois pouvoir faire un retour sur entité »).
    struct Precedent {
        let document: MarkdownDocument
        let entite: EntiteDocument?
    }

    /// La fiche d'entité d'où part l'ouverture en cours (`FicheEntiteView`, « Dans le coffre »).
    private var depuisEntite: EntiteDocument?
    /// Au retour : la fiche à rouvrir sur le document retrouvé (le lecteur la prend et l'efface).
    @Published var ficheARouvrir: EntiteDocument?

    /// Un document va s'ouvrir depuis la fiche de cette entité : le retour y ramènera.
    func ouvertureDepuis(entite: EntiteDocument) { depuisEntite = entite }

    /// Revient au document d'avant, et à la fiche d'entité qu'on y avait ouverte.
    func revenir() {
        guard let p = precedents.popLast() else { return }
        enRetour = true
        document = p.document
        ficheARouvrir = p.entite
    }

    /// 1.7 : revient d'un coup à un document plus ancien de l'historique (le menu du bouton « < »,
    /// par un appui long) ; ceux d'après sont oubliés, comme dans Safari.
    func revenir(a rang: Int) {
        guard precedents.indices.contains(rang) else { return }
        let p = precedents[rang]
        precedents.removeSubrange(rang...)
        enRetour = true
        document = p.document
        ficheARouvrir = p.entite
    }

    /// 1.7 : le document qu'on lit a été renommé d'après son titre (`EditionDocument.renommerSelonTitre`).
    /// Ce n'est pas un autre document : rien n'entre dans l'historique, et les pas qui menaient à
    /// l'ancien nom mènent au nouveau.
    func remplacerRenomme(par fini: MarkdownDocument, ancienne: URL) {
        let ancien = ancienne.cheminSansDisque
        precedents = precedents.map { p in
            guard let u = p.document.sourceURL, u.cheminSansDisque == ancien, let v = fini.sourceURL else { return p }
            return Precedent(document: MarkdownDocument(filename: v.lastPathComponent, text: p.document.text,
                                                       sourceURL: v, integrees: p.document.integrees),
                             entite: p.entite)
        }
        enRetour = true
        document = fini
    }

    private func noterChangement(de ancien: MarkdownDocument?) {
        let entite = depuisEntite
        defer { enRetour = false; depuisEntite = nil }
        guard let nouveau = document else {
            precedents = []; return
        }
        guard let ancien, nouveau.id != ancien.id, !enRetour else { return }
        guard !Self.memeFichier(ancien, nouveau) else { return }
        precedents.append(Precedent(document: ancien, entite: entite))
        if precedents.count > 30 { precedents.removeFirst(precedents.count - 30) }
    }

    /// Le même document relu : même fichier, ou, sans fichier, même nom et même texte.
    private static func memeFichier(_ a: MarkdownDocument, _ b: MarkdownDocument) -> Bool {
        if let u = a.sourceURL, let v = b.sourceURL { return u.cheminSansDisque == v.cheminSansDisque }
        return a.sourceURL == nil && b.sourceURL == nil && a.filename == b.filename
    }
    @Published var errorMessage: String?
    /// Set by an App Intent to ask the reader to present the Apple Intelligence summary.
    @Published var summaryRequested = false
    /// L'import d'un document Word, PDF ou PowerPoint en cours (option Analytic).
    @Published var importEnCours: ImportEnCours?
    /// Un import demandé sans l'option : la vitrine de l'option s'ouvre.
    @Published var vitrineImport = false
    /// Ce qui était demandé quand la vitrine s'est ouverte : fait dès l'achat, la vitrine refermée
    /// (Patrick, 28/10/2026 : acheté depuis un PowerPoint ouvert, l'import ne partait pas). Oublié
    /// si la vitrine se ferme sans achat.
    var actionApresAchat: (@MainActor () -> Void)?

    /// Fait `action` si l'option Analytic est achetée, montre sa vitrine sinon — une fois les achats
    /// lus (`AchatAnalytic.accesSur`), jamais sur l'ignorance du lancement.
    func avecOption(_ action: @escaping @MainActor () -> Void) {
        Task { @MainActor [weak self] in
            if await AchatAnalytic.partage.accesSur() { action() }
            else { self?.actionApresAchat = action; self?.vitrineImport = true }
        }
    }

    /// La vitrine partie : ce qui était demandé se fait si l'option est maintenant ouverte. Pas avant
    /// la fin de son départ — l'analyse du coffre, ouverte 0,6 s après l'achat, se dessinait par-dessus
    /// l'écran d'avant (Patrick, 30/10/2026, sur Mac), et le sélecteur de fichiers ne s'ouvrait pas.
    func repriseApresVitrine() {
        let action = actionApresAchat
        actionApresAchat = nil
        guard AchatAnalytic.partage.acces, let action else { return }
        DispatchQueue.main.async { action() }
    }
    /// Ce que le document qui s'ouvre doit chercher : un document trouvé par la recherche du coffre.
    @Published var rechercheDemandee: String?
    /// 1.6 : la section d'un lien `mdviewer://coffre/…#section` ; le lecteur y défile une fois rendu.
    @Published var sectionDemandee: String?
    /// 1.6 : l'entité d'un lien `mdviewer://entite/<qid ou nom>` ; l'accueil ouvre sa fiche dans
    /// l'analyse du coffre.
    @Published var entiteDemandee: String?
    /// 1.7 : une pensée à ouvrir, d'un lien `mdviewer://coffre/…` (une carte dans un document, un
    /// lien copié) ; `RootView` la montre sur son papier.
    @Published var penseeDemandee: Pensee?
    /// L'annotation touchée dans la liste de toutes les annotations (1.5.1) : le lecteur y défile.
    @Published var annotationDemandee: String?
    /// 1.7 : le document qui s'ouvre (« Nouveau document ») part dans l'éditeur.
    @Published var editionDemandee: URL?
    /// 1.7 : le modèle d'un « Nouveau document » ailleurs, le temps de choisir le dossier dans Fichiers.
    var modeleAilleurs: ModeleDocument = .vide
    /// Une action de Raccourcis (1.4) demande au lecteur d'ouvrir les entités du document.
    @Published var entitesDemandees = false
    /// 1.6 : Raccourcis (`EnvoyerAssistantIntent`) demande le dossier d'un document pour un assistant.
    @Published var envoiAssistantDemande = false
    /// Une action de Raccourcis (1.4) attend le PDF du document : le lecteur l'exporte une fois rendu.
    @Published var exportPDFDemande: DemandeExportPDF?

    // Partagés par toutes les fenêtres (1.4, fonction 7) : chacune a son document, pas son coffre.
    let recents = RecentFilesStore.partage
    let vault = VaultStore.partage

    /// La fenêtre de l'app (fonction 7) : celle des actions de Raccourcis, des Services, du coffre
    /// surveillé. Les autres fenêtres ont chacune leur `DocumentStore`.
    static weak var principal: DocumentStore?
    /// Le store de la fenêtre clé — la dernière touchée, celle au premier plan sur Mac : c'est à elle
    /// que vont les commandes du menu, les actions de Raccourcis et les Services.
    static weak var actif: DocumentStore?
    /// Où une demande venue d'ailleurs que la fenêtre doit aller.
    var cible: DocumentStore { Self.actif ?? Self.principal ?? self }

    #if targetEnvironment(macCatalyst)
    private lazy var vaultWatcher = VaultWatcher(vault: vault) { [weak self] report in
        self?.openVaultReport(report)
    }
    /// macOS: begin (or restart) watching the vault folder for newly arrived reports.
    func startVaultWatch() {
        // Une seule surveillance du coffre, celle de la fenêtre de l'app : chaque fenêtre ouvrirait
        // sinon le rapport qui arrive.
        guard Self.principal == nil || Self.principal === self else { return }
        vaultWatcher.start()
    }
    #else
    func startVaultWatch() {}
    #endif

    /// Entry point for every incoming URL: custom scheme (mdviewer://) or a file URL.
    func handleIncoming(_ url: URL) {
        if url.scheme?.lowercased() == "mdviewer" {
            handleScheme(url)
        } else if url.isFileURL, ImportEnCours.estImportable(url) {
            // Un Word, un PDF, un PowerPoint confié à md Viewer (« Ouvrir avec », partage, dépôt sur
            // l'icône) s'importe avec l'option Analytic — sur Mac, iPhone et iPad depuis le 26/10 ;
            // sans elle, l'option se présente.
            avecOption { [weak self] in self?.importer(url: url) }
        } else {
            // Lu hors du fil principal, comme un récent : un fichier sur un partage lent, ou le
            // coffre sur un partage injoignable, ne fige plus l'app (build 185, 0x8BADF00D).
            ouvrirHorsFil(url: url)
        }
    }

    /// mdviewer://open?url=<https .md>   — fetch a remote report and render it
    /// mdviewer://render?name=<f>&content=<percent-encoded markdown>  — render inline
    /// mdviewer://fichier?nom=<f>          — read a drop from the shared mailbox (see BoiteAuxLettres)
    /// mdviewer://partage?id=<22>&j=<22>   — un partage chiffré d'ok-ia.ch (voir `PartageOKia`)
    /// mdviewer://coffre/<chemin>[#section] — un document du coffre (1.6, `LiensCoffre`)
    /// mdviewer://entite/<qid ou nom>       — la fiche d'une entité de l'analyse du coffre (1.6)
    /// mdviewer://relier?h=…&p=…&j=…&n=…&m=… — le code QR d'un Mac fournisseur (1.6, `ClientMac`)
    /// mdviewer://recherche                 — la recherche du coffre (1.7, Centre de contrôle)
    /// mdviewer://recent?id=<uuid>          — un document récent (1.7, widget des récents)
    private func handleScheme(_ url: URL) {
        guard let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            errorMessage = tr("Lien invalide."); return
        }
        let action = (comps.host ?? "").lowercased()
        func value(_ names: String...) -> String? {
            for n in names { if let v = comps.queryItems?.first(where: { $0.name == n })?.value { return v } }
            return nil
        }
        switch action {
        // 1.6 : le code QR d'un Mac fournisseur (`ClientMac`) : proposé, jamais appliqué sans accord.
        case "relier":
            ClientMac.partage.proposer(comps)
        // 1.6 : un document du coffre (`LiensCoffre`), d'un lien dans un document, Mail, Notes ou un
        // assistant. Il ne fait qu'ouvrir : ni écriture, ni import, rien hors du coffre.
        case "coffre":
            ouvrirLienCoffre(chemin: comps.path, section: comps.fragment)
        // 1.6 : le widget du point de la semaine ouvre l'analyse du coffre.
        case "analyse":
            NotificationCenter.default.post(name: .okiaAnalyseCoffre, object: self)
        // 1.7 (2 bis) : la commande « Rechercher dans le coffre » du Centre de contrôle.
        case "recherche":
            NotificationCenter.default.post(name: .okiaRechercheCoffre, object: self)
        // 1.7 (2 bis) : le widget des documents récents rouvre l'un d'eux.
        case "recent":
            if let s = value("id"), let id = UUID(uuidString: s), let item = recents.items.first(where: { $0.id == id }) {
                openRecent(item)
            } else {
                errorMessage = tr("Ce fichier n’est plus accessible.")
            }
        case "entite":
            let cle = comps.path.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
            if cle.isEmpty { errorMessage = tr("Lien invalide.") } else { entiteDemandee = cle }
        // Option Analytic (1.4) : l'extension de partage a déposé une page — ou l'on confie une adresse.
        case "pages":
            releverPages()
        case "page":
            if let s = value("url", "u") { analyserPage(s) } else { releverPages() }
        case "open", "url":
            if let s = value("url", "u"), let remote = URL(string: s), remote.scheme?.hasPrefix("http") == true {
                openRemote(remote)
            } else {
                errorMessage = tr("URL du rapport manquante ou invalide (https requis).")
            }
        // Boîte aux lettres partagée avec fornews.ai. Demandée par Patrick le 11/09 : sur iOS,
        // aucune application ne peut remettre un FICHIER à une autre application nommée, et le
        // contenu ne tient pas dans une URL — un rapport mesuré à 272 037 caractères une fois
        // encodé. fornews dépose donc le document dans le conteneur du groupe et n'envoie que son
        // NOM. Cf. `BoiteAuxLettres`, dont ce fichier partage la définition mot pour mot.
        case "fichier", "file":
            let nom = value("nom", "name", "f") ?? ""
            if let contenu = BoiteAuxLettres.relire(nom), !contenu.isEmpty {
                document = MarkdownDocument(filename: sanitize(nom), text: contenu)
                errorMessage = nil
            } else {
                // ⚠️ Dire ce qui manque, et non « lien invalide » : le dépôt peut avoir été effacé
                // par le plafond de la boîte, ou le groupe d'applications mal signé. Deux causes
                // bien distinctes, toutes deux invisibles sans ce message.
                errorMessage = tr("Document introuvable dans le dossier partagé : « %@ ».", nom)
            }
        // Un partage chiffré d'ok-ia.ch, ouvert par son QR code ou son bouton (1.5.1). Le lien ne
        // porte que deux identifiants contrôlés ; ni lui ni la clé ne s'écrivent nulle part.
        case "partage":
            if let lien = PartageOKia.Lien(composants: comps) {
                #if DEBUG
                if let dossier = ProcessInfo.processInfo.environment["OKIA_PARTAGE_VECTEUR"] {
                    ouvrirPartage(lien, transport: TransportVecteur(dossier: URL(fileURLWithPath: dossier)))
                    return
                }
                #endif
                ouvrirPartage(lien)
            } else {
                errorMessage = PartageOKia.Erreur.lienInvalide.errorDescription
            }
        case "render", "content":
            let name = value("name", "title") ?? tr("Rapport.md")
            if let content = value("content", "text"), !content.isEmpty {
                document = MarkdownDocument(filename: sanitize(name), text: content)
                errorMessage = nil
            } else {
                errorMessage = tr("Contenu du rapport manquant.")
            }
        default:
            errorMessage = tr("Action inconnue : « %@ ».", action)
        }
    }

    /// Échange le jeton tout de suite, télécharge et déchiffre le partage sur l'appareil. Un
    /// document (version 1) s'affiche comme un document sans fichier : ni récents, ni signet, ni
    /// trace de la clé. Un fichier (version 2) ne s'ouvre pas : il se propose à l'enregistrement.
    private func ouvrirPartage(_ lien: PartageOKia.Lien, transport: TransportPartage = TransportOKia()) {
        let jeton = UUID()
        jetonOuverture = jeton
        errorMessage = nil
        progressionPartage = nil
        ouverture = tr("Partage d'ok-ia.ch")
        let progression: @Sendable (Double) -> Void = { p in
            Task { @MainActor [weak self] in
                guard let self, self.jetonOuverture == jeton else { return }
                self.progressionPartage = p
            }
        }
        // Sur iPhone et iPad, l'app quittée garde la réception le temps qu'iOS accorde (une
        // trentaine de secondes) ; une coupure au-delà est reprise au retour (`Reprise`).
        let fond = TacheDeFond()
        Task { [weak self] in
            defer { fond.finir() }
            do {
                // Hors du fil de l'écran : jusqu'à 2 Go à déchiffrer et à écrire.
                let recu = try await Task.detached(priority: .userInitiated) {
                    try await PartageOKia.ouvrir(lien, transport: transport, progression: progression)
                }.value
                guard let self, self.jetonOuverture == jeton else {
                    if case .fichier(let f) = recu { f.effacer() }
                    return
                }
                self.finPartage()
                switch recu {
                case .document(let markdown):
                    self.document = MarkdownDocument(filename: self.sanitize(PartageOKia.titre(markdown)) + ".md", text: markdown)
                case .fichier(let fichier):
                    self.fichierRecu = fichier
                }
            } catch {
                guard let self, self.jetonOuverture == jeton else { return }
                self.finPartage()
                self.errorMessage = (error as? PartageOKia.Erreur)?.errorDescription
                    ?? PartageOKia.Erreur.injoignable.errorDescription
            }
        }
    }

    /// Une tâche d'arrière-plan d'iOS, rendue une seule fois (fin normale ou délai écoulé).
    private final class TacheDeFond {
        private var id = UIBackgroundTaskIdentifier.invalid
        init() {
            #if !targetEnvironment(macCatalyst)
            id = UIApplication.shared.beginBackgroundTask(withName: "Partage d'ok-ia.ch") { [weak self] in self?.finir() }
            #endif
        }
        func finir() {
            guard id != .invalid else { return }
            UIApplication.shared.endBackgroundTask(id)
            id = .invalid
        }
    }

    private func finPartage() {
        ouverture = nil
        progressionPartage = nil
    }

    /// La part reçue d'un partage (0…1), montrée dans le bandeau ; nil hors réception.
    @Published private(set) var progressionPartage: Double?
    /// Un fichier de partage (version 2), déchiffré dans un dossier temporaire, en attente du
    /// dossier où l'enregistrer. La feuille d'enregistrement efface la copie en se fermant.
    @Published var fichierRecu: FichierRecu?

    /// Downloads a remote Markdown report (HTTPS) and renders it.
    func openRemote(_ url: URL) {
        let name = url.lastPathComponent.isEmpty ? tr("Rapport.md") : url.lastPathComponent
        URLSession.shared.dataTask(with: url) { [weak self] data, response, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    self.errorMessage = tr("Le serveur a répondu %lld pour le rapport.", http.statusCode)
                    return
                }
                if let data, error == nil {
                    let safeName = self.sanitize(name)
                    let (texte, integrees) = AnnotationsIntegrees.separer(MarkdownLoader.decode(data))
                    self.document = MarkdownDocument(filename: safeName, text: texte,
                                                     sourceURL: url, integrees: integrees)
                    self.recents.addRemote(url: url, name: safeName)
                    self.errorMessage = nil
                } else {
                    self.errorMessage = tr("Impossible de télécharger le rapport (%@).",
                                           error?.localizedDescription ?? tr("réseau"))
                }
            }
        }.resume()
    }

    private func sanitize(_ name: String) -> String {
        let cleaned = name.replacingOccurrences(of: "/", with: "-")
        return cleaned.isEmpty ? tr("Rapport.md") : cleaned
    }

    /// Opens a user-selected file (importer / open-in / cold launch) and remembers it.
    func open(url: URL) {
        // Un dossier n'est pas un document : rien à lire, et pas d'erreur à montrer.
        guard !url.hasDirectoryPath else { return }
        // Un document du coffre (un import rangé dans « coffre md viewer ») : l'accès est celui du coffre.
        let coffre = vault.portee(de: url)
        let dansCoffre = coffre?.startAccessingSecurityScopedResource() ?? false
        defer { if dansCoffre { coffre?.stopAccessingSecurityScopedResource() } }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            document = try MarkdownLoader.load(from: url)
            recents.add(url: url)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 1.6 : un lien `mdviewer://coffre/<chemin>` — le document par son chemin, sinon le seul de même
    /// nom de fichier ; à sa section si le lien en nomme une. Un lien vers un document introuvable ne
    /// dit rien de ce que contient le coffre.
    func ouvrirLienCoffre(chemin: String, section: String?) {
        // 1.7 : une pensée s'ouvre sur son papier, pas dans le lecteur.
        if FichiersPensees.estPensee(chemin, noms: PenseesStore.partage.noms) {
            Task {
                if let p = await PenseesStore.partage.pensee(chemin: chemin) {
                    penseeDemandee = p
                } else {
                    errorMessage = tr("Cette pensée n’est plus dans le coffre.")
                }
            }
            return
        }
        // 1.6, appareil client : le document vient du Mac (`ClientMac`).
        if ModeCoffre.courant == .client {
            let c = chemin.hasPrefix("/") ? String(chemin.dropFirst()) : chemin
            let s = section?.trimmingCharacters(in: .whitespaces)
            sectionDemandee = (s?.isEmpty ?? true) ? nil : s
            ClientMac.partage.ouvrir("coffre:" + (c.contains("/") ? c : "/" + c), chercher: nil, store: self)
            return
        }
        guard vault.resolveFolder() != nil else {
            errorMessage = tr("Le dossier du coffre n’est plus accessible."); return
        }
        var r = LiensCoffre.resoudre(chemin: chemin, vault: vault)
        if r == nil { vault.refresh(); r = LiensCoffre.resoudre(chemin: chemin, vault: vault) }
        guard let r else { errorMessage = tr("Document introuvable dans le coffre."); return }
        let s = section?.trimmingCharacters(in: .whitespaces)
        sectionDemandee = (s?.isEmpty ?? true) ? nil : s
        ouvrirRapportHorsFil(r)
    }

    /// Option Analytic (1.4) : ouvre un document trouvé par la recherche du coffre ou par Spotlight
    /// (`RechercheCoffre`), et y cherche `chercher`.
    func ouvrirTrouve(_ id: String, chercher: String? = nil) {
        // 1.6, appareil client : le document vient du Mac, jamais du disque (`ClientMac`).
        if ModeCoffre.courant == .client {
            ClientMac.partage.ouvrir(id, chercher: chercher, store: self)
            return
        }
        if id.hasPrefix("coffre:") {
            let rapport = String(id.dropFirst("coffre:".count))
            if !vault.reports.contains(where: { $0.id == rapport }) { vault.refresh() }
            guard let r = vault.reports.first(where: { $0.id == rapport }) else {
                errorMessage = tr("Ce fichier n’est plus accessible."); return
            }
            openVaultReport(r)
            if errorMessage == nil { rechercheDemandee = chercher }
        } else if id.hasPrefix("analyse:") {
            // Le conteneur iCloud se demande hors du fil principal.
            Task {
                guard let url = await Task.detached(operation: { RechercheCoffre.urlAnalyse(id) }).value else { return }
                open(url: url)
                if errorMessage == nil { rechercheDemandee = chercher }
            }
        }
    }

    /// Option Analytic : convertit un document Word, PDF ou PowerPoint en Markdown, le range
    /// (`RangementDocuments`) et l'ouvre.
    func importer(url: URL) { importerLot([url]) }

    // MARK: Import par lot (option Analytic, 1.4)

    /// Les fichiers à importer, l'un après l'autre : plusieurs fichiers choisis d'un coup, un dossier,
    /// un dépôt, « Ouvrir avec », le dossier surveillé — une seule file.
    private var fichiersEnAttente: [URL] = []
    /// Les dossiers dont on importe le contenu : ouverts (accès du bac à sable) le temps du lot.
    private var dossiersOuverts: [URL] = []
    private struct Lot {
        var total = 0
        var faits = 0
        var importes = 0
        var dernier: URL?
        var echecs: [String] = []
        /// Rangés dans « Documents analysés » faute de coffre joignable.
        var replis = 0
        var choix: (consignes: Bool, rapport: Bool)?
    }
    private var lot: Lot?
    /// Le bilan d'un lot, montré à la fin.
    @Published var bilanLot: String?

    /// Importe des fichiers et des dossiers (leurs Word, PDF et PowerPoint, sous-dossiers compris).
    /// Un seul fichier : l'import habituel, qui s'ouvre à la fin ; plusieurs : à la suite, la
    /// question d'Apple Intelligence posée une fois, un bilan à la fin.
    func importerLot(_ urls: [URL]) {
        var fichiers: [URL] = []
        for u in urls {
            let scoped = u.startAccessingSecurityScopedResource()
            if (try? u.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                if scoped { dossiersOuverts.append(u) }
                fichiers += Self.importables(dans: u)
            } else {
                if scoped { u.stopAccessingSecurityScopedResource() }
                if ImportEnCours.estImportable(u) { fichiers.append(u) }
            }
        }
        guard !fichiers.isEmpty else {
            if lot == nil { fermerDossiers() }
            errorMessage = tr("Aucun document à importer : Word, PDF, PowerPoint, Excel, CSV, Pages, Keynote ou Numbers.")
            return
        }
        if lot == nil { lot = Lot() }
        lot?.total += fichiers.count
        fichiersEnAttente += fichiers
        fichierSuivant()
    }

    /// Les Word, PDF et PowerPoint d'un dossier et de ses sous-dossiers, dans l'ordre des noms.
    nonisolated static func importables(dans dossier: URL) -> [URL] {
        guard let e = FileManager.default.enumerator(at: dossier, includingPropertiesForKeys: nil,
                                                     options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
        return e.compactMap { $0 as? URL }.filter(ImportEnCours.estImportable)
            .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }

    private func fichierSuivant() {
        guard importEnCours == nil else { return }
        guard !fichiersEnAttente.isEmpty else { terminerLot(); return }
        let url = fichiersEnAttente.removeFirst()
        let i = ImportEnCours(nomSource: url.lastPathComponent)
        if let l = lot, l.total > 1 {
            i.lot = (l.faits + 1, l.total)
            i.reponseImposee = l.choix
            i.surReponse = { [weak self] c, r in self?.lot?.choix = (c, r) }
        }
        importEnCours = i
        i.lancer(url) { [weak self] issue in self?.finImportLot(i, issue) }
    }

    private func finImportLot(_ i: ImportEnCours, _ issue: Result<ImportEnCours.Resultat, Error>) {
        guard importEnCours === i else { return }
        guard var l = lot, l.total > 1 else {
            // Un seul document : il s'ouvre, comme avant.
            lot = nil
            fermerDossiers()
            finImport(i, issue)
            pageSuivante()
            return
        }
        importEnCours = nil
        l.faits += 1
        switch issue {
        case .success(let r):
            l.importes += 1
            ajouterAuxRecents(r.document)
            if let a = r.rapport { ajouterAuxRecents(a) }
            if [r.document, r.rapport].compactMap({ $0 }).map(RangementDocuments.estRepli).contains(true) { l.replis += 1 }
            l.dernier = r.rapport ?? r.document
        case .failure:
            l.echecs.append(i.nomSource)
        }
        lot = l
        // La fenêtre d'avancement se referme, la suivante s'ouvre.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.fichierSuivant() }
    }

    private func terminerLot() {
        guard let l = lot else { return }
        lot = nil
        fermerDossiers()
        if let dernier = l.dernier { open(url: dernier) }
        let dansCoffre = RangementDocuments.importsDansCoffre && vault.hasFolder && l.replis < l.importes
        var bilan = tr("%d documents importés", l.importes) + " — "
            + (dansCoffre ? tr("rangés dans le coffre, dossier « coffre md viewer », au dossier du mois.")
                          : tr("rangés dans « Documents analysés », au dossier du jour."))
        if dansCoffre, l.replis > 0 {
            bilan += "\n\n" + tr("Le coffre n’était pas toujours joignable : %d dans « Documents analysés ».", l.replis)
        }
        if !l.echecs.isEmpty { bilan += "\n\n" + tr("Pas importés : %@", l.echecs.joined(separator: ", ")) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { self.bilanLot = bilan }
        pageSuivante()
    }

    private func fermerDossiers() {
        dossiersOuverts.forEach { $0.stopAccessingSecurityScopedResource() }
        dossiersOuverts = []
    }

    private func finImport(_ i: ImportEnCours, _ issue: Result<ImportEnCours.Resultat, Error>) {
            guard importEnCours === i else { return }
            importEnCours = nil
            switch issue {
            case .success(let r):
                // Le rapport d'analyse s'ouvre s'il y en a un ; le document importé entre dans les
                // récents, à un geste.
                if let rapport = r.rapport {
                    ajouterAuxRecents(r.document)
                    open(url: rapport)
                } else {
                    open(url: r.document)
                }
                // Le coffre injoignable : rangé dans « Documents analysés », on le dit.
                let repli = [r.document, r.rapport].compactMap { $0 }.map(RangementDocuments.estRepli).contains(true)
                if repli {
                    let nom = (r.document.lastPathComponent as NSString).deletingPathExtension
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                        self.errorMessage = tr("Le coffre n’est pas joignable : « %@ » est rangé dans « Documents analysés ». Vous pourrez le mettre dans le coffre depuis l’accueil.", nom)
                    }
                }
            case .failure(let e):
                // L'alerte attend que la fenêtre d'avancement soit refermée : présentée pendant
                // qu'elle se retire, SwiftUI l'abandonnait, et l'échec passait sans un mot (Patrick,
                // PDF scanné, 26/10/2026).
                let message = e.localizedDescription
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { self.errorMessage = message }
            }
    }

    // MARK: Pages web (option Analytic, 1.4)

    /// Les pages partagées depuis Safari, en attente d'être traitées une à une.
    private var pagesEnAttente: [PageWeb] = []

    /// Relève la boîte de réception des pages partagées (au retour au premier plan, ou par
    /// `mdviewer://pages`) et les traite l'une après l'autre.
    func releverPages() {
        pagesEnAttente += BoitePages.relever()
        pageSuivante()
    }

    /// Une adresse confiée directement (`mdviewer://page?url=…`, un raccourci).
    func analyserPage(_ adresse: String) {
        pagesEnAttente.append(PageWeb(url: adresse))
        pageSuivante()
    }

    private func pageSuivante() {
        guard importEnCours == nil, !pagesEnAttente.isEmpty else { return }
        let page = pagesEnAttente.removeFirst()
        let wikidata = UserDefaults.standard.string(forKey: ConsentementWikidata.cle) == ConsentementWikidata.accepte.rawValue
        let i = ImportEnCours(nomSource: page.titre ?? page.url)
        importEnCours = i
        // Avec l'option, la fiche de lecture ; sans elle, le texte de la page, puis l'option se
        // présente. Les achats lus d'abord : une page partagée lance souvent l'app.
        Task { @MainActor in
            let acces = await AchatAnalytic.partage.accesSur()
            i.lancerPage(page, analyser: acces, wikidata: wikidata) { [weak self] issue in
                guard let self else { return }
                self.finImport(i, issue)
                if !acces, case .success = issue {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self.vitrineImport = true }
                }
                // Un lien vers un PDF, sans l'option : elle se présente, et l'import reprend une fois achetée.
                if case .failure(ErreurImport.pdfSansOption) = issue {
                    self.actionApresAchat = { [weak self] in self?.analyserPage(page.url) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self.vitrineImport = true }
                }
                self.pageSuivante()
                self.fichierSuivant()
            }
        }
    }

    func annulerImport() {
        importEnCours?.annuler()
        importEnCours = nil
        // Annuler un document d'un lot arrête le lot : ce qui est déjà importé reste.
        fichiersEnAttente = []
        if lot != nil { terminerLot() }
    }

    /// Un document importé entre dans les récents ; rangé dans le coffre, son signet se fait avec
    /// l'accès du coffre.
    private func ajouterAuxRecents(_ url: URL) {
        let coffre = vault.portee(de: url)
        let ouvert = coffre?.startAccessingSecurityScopedResource() ?? false
        defer { if ouvert { coffre?.stopAccessingSecurityScopedResource() } }
        recents.add(url: url)
    }

    /// Reopens a previously stored recent entry (local file or remote report).
    func openRecent(_ item: RecentFile) {
        if let remote = item.remoteURLString, let url = URL(string: remote) {
            openRemote(url)
            return
        }
        // 1.6, appareil client : un récent d'avant qui est un document du Mac s'ouvre par le Mac,
        // jamais sur le disque.
        if ModeCoffre.courant == .client, let id = ClientMac.partage.idPourNomDeFichier(item.name) {
            ClientMac.partage.ouvrir(id, chercher: nil, store: self)
            return
        }
        ouvrirHorsFil(nom: item.name, trouver: { [weak self] in
            guard let self else { return nil }
            guard let url = await self.recents.resoudrePourOuvrir(item) else {
                self.errorMessage = tr("Ce fichier n’est plus accessible.")
                self.recents.remove(item)
                return nil
            }
            return (url, nil)
        })
    }

    // MARK: Ouverture hors du fil principal (1.5.1)

    /// Le nom du document en cours d'ouverture, montré par un bandeau « Ouverture de … » ; nil le
    /// reste du temps. Patrick, 12/11/2026 : la liste collait au changement de document, sans rien
    /// dire — le fichier se lisait sur le fil de l'écran, et un partage réseau (l'iMac à travers
    /// Tailscale) ou un fichier iCloud encore dans le nuage met des secondes à répondre.
    @Published private(set) var ouverture: String?
    /// La dernière ouverture demandée : un autre document choisi entre-temps l'emporte.
    private var jetonOuverture = UUID()

    /// Trouve le fichier (`trouver`, qui dit lui-même ce qui manque), le lit hors du fil principal avec
    /// son signet pour les récents, puis l'affiche. `portee` : le dossier qui détient l'accès (le
    /// coffre), ouvert le temps de lire. Le bandeau n'apparaît qu'après un instant : un fichier local
    /// s'ouvre avant, sans clignoter.
    func ouvrirHorsFil(nom: String, echec: String? = nil, annotation: String? = nil, chercher: String? = nil,
                       trouver: @escaping () async -> (url: URL, portee: URL?)?) {
        let jeton = UUID()
        jetonOuverture = jeton
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self, self.jetonOuverture == jeton else { return }
            withAnimation(.easeOut(duration: 0.2)) { self.ouverture = nom }
        }
        Task { [weak self] in
            guard let self else { return }
            guard let trouve = await trouver(), self.jetonOuverture == jeton else {
                if self.jetonOuverture == jeton { self.finOuverture() }
                return
            }
            // Un récent rangé dans le coffre : l'accès du coffre, en plus du sien.
            let url = trouve.url
            let portee: URL?
            if let p = trouve.portee { portee = p } else { portee = await self.vault.porteeHorsFil(de: url) }
            let lu = await Task.detached(priority: .userInitiated) { () -> (Result<MarkdownDocument, Error>, Data?) in
                let ouvert = portee?.startAccessingSecurityScopedResource() ?? false
                let propre = url.startAccessingSecurityScopedResource()
                defer {
                    if propre { url.stopAccessingSecurityScopedResource() }
                    if ouvert { portee?.stopAccessingSecurityScopedResource() }
                }
                #if DEBUG
                // OKIA_LATENCE_COFFRE=<ms> : le fichier répond avec ce retard, comme sur un partage lointain.
                if let ms = Double(ProcessInfo.processInfo.environment["OKIA_LATENCE_COFFRE"] ?? "") {
                    Thread.sleep(forTimeInterval: ms / 1000)
                }
                #endif
                // Un fichier iCloud pas encore descendu (le lecteur coordonné attend la suite).
                if !FileManager.default.fileExists(atPath: url.path) {
                    try? FileManager.default.startDownloadingUbiquitousItem(at: url)
                }
                do {
                    let doc = try MarkdownLoader.load(from: url)
                    let signet = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
                    return (.success(doc), signet)
                } catch {
                    return (.failure(error), nil)
                }
            }.value
            guard self.jetonOuverture == jeton else { return }
            self.finOuverture()
            switch lu.0 {
            case .success(let doc):
                self.document = doc
                if let s = lu.1 { self.recents.add(url: url, signet: s) }
                self.errorMessage = nil
                self.annotationDemandee = annotation
                if let chercher { self.rechercheDemandee = chercher }
            case .failure(let e):
                self.errorMessage = echec ?? e.localizedDescription
            }
        }
    }

    private func finOuverture() {
        jetonOuverture = UUID()
        withAnimation(.easeOut(duration: 0.2)) { ouverture = nil }
    }

    /// 1.7 : « Nouveau document » — dans le coffre au mois en cours (`dossier` nil), ou dans un
    /// dossier choisi dans Fichiers ; puis ouvert dans l'éditeur.
    /// Partir d'un modèle (1.7, TACHES-1.7.md point 2) : `modele` donne le titre et le texte ; un
    /// modèle du coffre se lit dans son fichier, hors du fil principal.
    func nouveauDocument(dans dossier: URL? = nil, modele: ModeleDocument = .vide) {
        let jour = Date()
        let titre = modele.titre(le: jour)
        let texte = modele.texte(titre: titre, le: jour)
        // Relié au coffre du Mac (1.7) : le Mac le crée dans son coffre.
        if dossier == nil, ModeCoffre.courant == .client {
            var chemin: String?
            if case .coffre(let c) = modele.sorte { chemin = c }
            ClientMac.partage.creerDocument(titre: titre, texte: texte, modele: chemin, store: self)
            return
        }
        Task {
            let resultat = await Task.detached(priority: .userInitiated) { () -> Result<URL, Error> in
                Result {
                    var contenu = texte
                    if case .coffre(let chemin) = modele.sorte {
                        contenu = try ModeleDocument.texteDuCoffre(chemin, titre: titre, le: jour)
                    }
                    if let dossier { return try EditionDocument.creerDans(dossier: dossier, titre: titre, texte: contenu) }
                    return try EditionDocument.creerDansCoffre(titre: titre, texte: contenu)
                }
            }.value
            switch resultat {
            case .success(let u):
                editionDemandee = u
                ouvrirHorsFil(url: u)
                vault.refresh()
            case .failure(let e):
                errorMessage = e.localizedDescription
            }
        }
    }

    /// Un fichier choisi dans une liste (les documents analysés), lu hors du fil principal.
    func ouvrirHorsFil(url: URL) {
        guard !url.hasDirectoryPath else { return }
        ouvrirHorsFil(nom: url.lastPathComponent) { (url, nil) }
    }

    /// Un rapport du coffre, lu hors du fil principal : la liste du coffre à l'accueil, la fiche d'une
    /// entité. Les Raccourcis et Spotlight gardent `openVaultReport`, qui rend la main avec le document.
    func ouvrirRapportHorsFil(_ report: VaultReport) {
        ouvrirHorsFil(nom: report.name,
                      echec: tr("Impossible d’ouvrir « %@ » (synchronisation iCloud en cours ?).", report.name)) { [weak self] in
            guard let self else { return nil }
            guard let dossier = await self.vault.racineHorsFil() else {
                self.errorMessage = tr("Le dossier du coffre n’est plus accessible.")
                return nil
            }
            return (report.url(dans: dossier), dossier)
        }
    }

    /// Opens a report from the watched vault folder (downloading from iCloud if needed).
    func openVaultReport(_ report: VaultReport) {
        guard let folder = vault.resolveFolder() else {
            errorMessage = tr("Le dossier du coffre n’est plus accessible."); return
        }
        let scoped = folder.startAccessingSecurityScopedResource()
        defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
        let fileURL = report.url(dans: folder)
        // Materialise an iCloud placeholder if needed (NSFileCoordinator in the loader also handles this).
        if !FileManager.default.fileExists(atPath: fileURL.path) {
            try? FileManager.default.startDownloadingUbiquitousItem(at: fileURL)
        }
        do {
            document = try MarkdownLoader.load(from: fileURL)
            recents.add(url: fileURL)
            errorMessage = nil
        } catch {
            errorMessage = tr("Impossible d’ouvrir « %@ » (synchronisation iCloud en cours ?).", report.name)
        }
    }

    // MARK: - App Intents support

    /// Open a vault report by its entity id ("subfolder/name").
    func openReport(id: String) {
        vault.refresh()
        if let report = vault.reports.first(where: { $0.id == id }) {
            openVaultReport(report)
        } else {
            errorMessage = tr("Rapport introuvable dans le coffre.")
        }
    }

    /// Open the most recent vault report.
    func openLatestReport() {
        vault.refresh()
        if let report = vault.reports.first {
            openVaultReport(report)
        } else {
            errorMessage = tr("Aucun rapport dans le coffre.")
        }
    }

    /// Open a report then ask the reader to summarise it with Apple Intelligence.
    func openReportAndSummarize(id: String) {
        openReport(id: id)
        if document != nil { summaryRequested = true }
    }

    func openSample() {
        guard let url = Bundle.main.url(forResource: "Demo", withExtension: "md", subdirectory: "Samples")
            ?? Bundle.main.url(forResource: "Demo", withExtension: "md") else {
            errorMessage = tr("Exemple introuvable dans le bundle.")
            return
        }
        // Don't pollute recents with the bundled sample.
        // 1.7 : l'exemple s'ouvre depuis une copie neuve, dans les fichiers temporaires : son
        // formulaire et ses cases à cocher s'écrivent dans le fichier, et le paquet de l'app est en
        // lecture seule sur l'appareil. Rouvert, il repart à zéro.
        let copie = FileManager.default.temporaryDirectory
            .appendingPathComponent("Exemple", isDirectory: true)
            .appendingPathComponent(url.lastPathComponent)
        do {
            try? FileManager.default.removeItem(at: copie)
            try FileManager.default.createDirectory(at: copie.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: url, to: copie)
        } catch {
            // Sans copie, l'exemple s'ouvre quand même : seul le remplir ne s'écrira pas.
        }
        let source = FileManager.default.fileExists(atPath: copie.path) ? copie : url
        do {
            document = try MarkdownLoader.load(from: source)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

@main
struct OKiaMarkdownViewerApp: App {
    @StateObject private var store: DocumentStore
    /// L'écran externe (1.4, mode présentateur) : sa scène est celle du public.
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        let store = DocumentStore()
        _store = StateObject(wrappedValue: store)
        DocumentStore.principal = store
        // Share the running store with App Intents (Siri / Spotlight / Shortcuts).
        AppDependencyManager.shared.add(dependency: store)
        // Un fichier de partage resté en clair dans tmp (app quittée pendant l'enregistrement).
        DispatchQueue.global(qos: .utility).async { FichierRecu.purger() }
        DispatchQueue.global(qos: .background).async { ApercusDocuments.menage() }
        // Option Analytic (1.4) : ce qui est acheté, et les achats qui arrivent d'ailleurs.
        AchatAnalytic.partage.demarrer()
        // 1.7 : les rapports de blocage que remet le système, gardés sur l'appareil (`DiagnosticsBlocage`).
        DiagnosticsBlocage.partage.demarrer()
        // La recherche dans le coffre et Spotlight lisent le coffre de l'app.
        RechercheCoffre.partage.brancher(store.vault)
        // 1.6 : le serveur MCP du coffre (Mac, option Analytic), s'il est ouvert.
        ServeurMCPCoffre.partage.brancher()
        // 1.6 : l'appareil client d'un Mac fournisseur se synchronise.
        ClientMac.partage.demarrer()
        // 1.7 : le widget « Document » se rafraîchit, app ouverte ou fermée.
        DocumentsEpingles.enregistrerReveil()
        DocumentsEpingles.demarrerSuivi()
        // Une page partagée depuis Safari pendant que md Viewer est à l'écran : la fenêtre active la
        // prend tout de suite (sinon, au prochain passage au premier plan).
        BoitePages.ecouter { MainActor.assumeIsolated { (DocumentStore.actif ?? DocumentStore.principal)?.releverPages() } }
        #if targetEnvironment(macCatalyst)
        // Les Services macOS (1.4), une fois l'app lancée : `NSApplication` doit exister.
        DispatchQueue.main.async { store.brancherServices() }
        #endif
        #if DEBUG
        // Seed du schéma CloudKit (`-OKIASeedSchema YES`) : écrit les types en Développement, puis quitte.
        Task { @MainActor in if await SynchroICloud.amorcerSchemaSiDemande() { exit(0) } }
        #endif
        #if DEBUG
        // Screenshot harness (Debug/simulator only): render a document handed in via
        // environment so App Store captures can be scripted headlessly.
        let env = ProcessInfo.processInfo.environment
        // OKIA_PREPARER_MODELE=<demande> : « Prépare un modèle » comme par Siri (« pcc: » en tête : par
        // Private Cloud Compute) ; la réponse de Siri va au journal (OKIA_MODELE).
        if let demande = env["OKIA_PREPARER_MODELE"], !demande.isEmpty {
            let pcc = demande.hasPrefix("pcc:")
            let d = pcc ? String(demande.dropFirst(4)) : demande
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(4))
                let dit = await PreparerModeleIntent.preparer(d, pcc: pcc) { store.open(url: $0) }
                Logger(subsystem: "ch.ok-ia.markdownviewer", category: "insertion").info("OKIA_MODELE siri=\(dit, privacy: .public)")
            }
        }
        if let content = env["OKIA_RENDER_CONTENT"], !content.isEmpty {
            let name = env["OKIA_RENDER_NAME"] ?? "Demo.md"
            store.document = MarkdownDocument(filename: name, text: content)
        }
        // OKIA_RENDER_FILE=<chemin> : de même pour un document trop gros pour l'environnement (un
        // import aux images embarquées : 3 Mo, quand une variable n'en passe qu'un).
        if let chemin = env["OKIA_RENDER_FILE"], !chemin.isEmpty,
           let texte = try? String(contentsOfFile: chemin, encoding: .utf8) {
            let name = env["OKIA_RENDER_NAME"] ?? (chemin as NSString).lastPathComponent
            // Avec son fichier : les notes de l'orateur (1.5) s'y écrivent, comme dans un vrai document.
            let (lu, integrees) = AnnotationsIntegrees.separer(texte)
            store.document = MarkdownDocument(filename: name, text: lu, sourceURL: URL(fileURLWithPath: chemin), integrees: integrees)
            // OKIA_EDITER : le document s'ouvre dans l'éditeur (1.7) ; OKIA_EDITEUR_MODE=texte|lesDeux|apercu
            // y choisit l'affichage (captures App Store 1.7).
            if let m = env["OKIA_EDITEUR_MODE"], EditeurDocumentView.Mode(rawValue: m) != nil {
                UserDefaults.standard.set(m, forKey: EditeurDocumentView.Mode.cle)
            }
            if env["OKIA_EDITER"] != nil { store.editionDemandee = URL(fileURLWithPath: chemin) }
        }
        // OKIA_COFFRE=<dossier> : le coffre, sans le sélecteur (un dossier du conteneur au simulateur) ;
        // OKIA_MARQUE=<fond>|<accent>|<police> : le thème « à vos couleurs » (1.6), sans sa feuille.
        if let m = env["OKIA_MARQUE"]?.split(separator: "|").map(String.init), m.count == 3 {
            var t = ThemeMarque()
            t.fond = m[0]; t.accent = m[1]; t.police = m[2]; t.defaut = true
            ThemeMarque.actuel = t
        }
        // OKIA_COFFRE_EXPLIQUE : active « Expliquer le coffre aux assistants » (1.6).
        if env["OKIA_COFFRE_EXPLIQUE"] != nil { UserDefaults.standard.set(true, forKey: CoffreExplique.cleReglage) }
        // OKIA_ANALYSE_COFFRE : ouvre l'analyse de tout le coffre au lancement.
        if let dossier = env["OKIA_COFFRE"], !dossier.isEmpty {
            store.vault.setFolder(URL(fileURLWithPath: dossier, isDirectory: true))
        }
        #if targetEnvironment(macCatalyst)
        // OKIA_RELEVE_MENUS : la barre des menus du Mac telle qu'AppKit la montre (titres, masqués,
        // grisés, alternatives), au journal (catégorie « menus ») — pour le menu Fichier vidé sous
        // macOS 27.3 (19/12/2026), vérifiable sans piloter l'app.
        // OKIA_RELEVE_DOC=<texte> : ce document, écrit dans le dossier temporaire de l'app (le bac à
        // sable ne lit pas un fichier du projet), dans le lecteur ; avec OKIA_EDITER, dans l'éditeur.
        if let texte = env["OKIA_RELEVE_DOC"], !texte.isEmpty {
            let u = FileManager.default.temporaryDirectory.appendingPathComponent("Relevé des menus.md")
            try? texte.write(to: u, atomically: true, encoding: .utf8)
            store.document = MarkdownDocument(filename: u.lastPathComponent, text: texte, sourceURL: u)
            if env["OKIA_EDITER"] != nil { store.editionDemandee = u }
        }
        if let d = env["OKIA_RELEVE_MENUS"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + (Double(d) ?? 6)) {
                ReleveMenus.activer()
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    ReleveMenus.journaliser()
                    // OKIA_RELEVE_ACTION=« Menu>Entrée[>Sous-entrée] » : la choisit, puis note ce qui s'est ouvert.
                    if let chemin = env["OKIA_RELEVE_ACTION"], !chemin.isEmpty { ReleveMenus.choisir(chemin) }
                }
            }
        }
        #endif
        // OKIA_LOT=<dossier> : importe un dossier entier, comme un dossier choisi ou déposé.
        if let dossier = env["OKIA_LOT"], !dossier.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                store.importerLot([URL(fileURLWithPath: dossier, isDirectory: true)])
            }
        }
        // OKIA_SURVEILLE=<dossier> : le dossier d'import surveillé, sans le sélecteur ; « arreter » l'oublie.
        if let dossier = env["OKIA_SURVEILLE"], !dossier.isEmpty {
            if dossier == "arreter" { DossierSurveille.partage.arreter() }
            else { DossierSurveille.partage.choisir(URL(fileURLWithPath: dossier, isDirectory: true)) }
        }
        // OKIA_RECHERCHE=<requête> : ouvre la recherche dans le coffre, la requête posée ;
        // OKIA_TROUVE=<identifiant> : ouvre un document comme depuis Spotlight.
        if let q = env["OKIA_RECHERCHE"], !q.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                NotificationCenter.default.post(name: .okiaRechercheCoffre, object: nil, userInfo: ["requete": q])
            }
        }
        if let id = env["OKIA_TROUVE"], !id.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { store.ouvrirTrouve(id) }
        }
        // OKIA_ANNOTER=<mot> : surligne ce mot dans le document ouvert, huit secondes après le
        // lancement — comme un surlignage fait à la main (1.6 : un client l'envoie au Mac).
        // Un nom d'outil (surligner, assistant…) ouvre le mode Annoter (ReaderView) : rien à surligner.
        if let mot = env["OKIA_ANNOTER"], !mot.isEmpty, AnnotationsDocument.Outil(rawValue: mot) == nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
                guard let d = store.document else { return }
                let a = Annotation(type: .surligne, couleur: .jaune, ancre: AncreAnnotation(exact: mot, prefix: "", suffix: ""))
                let identite = IdentiteDocument(d)
                AnnotationsStore.ecrire([a], pour: identite)
                AnnotationsIntegrees.inscrire([a], document: d, ecrit: Date())
            }
        }
        // OKIA_RELIER=<clé>|<fichier> : relie les annotations d'un document introuvable à un fichier,
        // comme « Relier à un document… » (le sélecteur de fichiers ne se manie pas au simulateur).
        if let r = env["OKIA_RELIER"], let sep = r.firstIndex(of: "|"),
           let doc = try? MarkdownLoader.load(from: URL(fileURLWithPath: String(r[r.index(after: sep)...]))) {
            print("OKIA_RELIER", AnnotationsStore.relier(cle: String(r[..<sep]), a: doc))
        }
        // OKIA_ANNOTATIONS : ouvre la liste de toutes les annotations au lancement.
        if env["OKIA_ANNOTATIONS"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                NotificationCenter.default.post(name: .okiaAnnotations, object: nil)
            }
        }
        // OKIA_INTERROGER : ouvre « Interroger le coffre » au lancement et y pose cette question (1.6).
        if env["OKIA_INTERROGER"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                NotificationCenter.default.post(name: .okiaInterrogerCoffre, object: nil)
            }
        }
        // OKIA_REVISION : ouvre « Revoir » au lancement, comme le rappel du matin touché (1.6).
        if env["OKIA_REVISION"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                NotificationCenter.default.post(name: .okiaRevision, object: nil)
            }
        }
        if env["OKIA_ANALYSE_COFFRE"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                NotificationCenter.default.post(name: .okiaAnalyseCoffre, object: nil)
            }
        }
        // OKIA_RACCOURCI=<action> : une action de Raccourcis, lancée comme Raccourcis le ferait.
        if let action = env["OKIA_RACCOURCI"], !action.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                Task { @MainActor in await EssaiRaccourcis.lancer(action, env, store: store) }
            }
        }
        // OKIA_PAGE=<adresse> : analyse une page web au lancement, comme un partage depuis Safari.
        if let page = env["OKIA_PAGE"], !page.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { store.analyserPage(page) }
        }
        #endif
    }

    var body: some Scene {
        // Une fenêtre par document (1.4, fonction 7) : la valeur dit ce qu'elle ouvre, rien pour
        // l'accueil. Chaque fenêtre a son store (`FenetreDocument`).
        WindowGroup(id: "principal", for: DocumentAOuvrir.self) { $aOuvrir in
            FenetreDocument(aOuvrir: aOuvrir, principal: store)
                .modifier(ApparenceDeCapture())
                .modifier(LangueDeLApp())
        }
        .commands {
            #if targetEnvironment(macCatalyst)
            // Le Mac : toute la barre des menus, écran par écran (`MenusMac.swift`).
            CommandesMac()
            #else
            // iPad au clavier : « Ouvrir… » (⌘O) à la place de « Nouveau ».
            CommandGroup(replacing: .newItem) {
                Button(tr("Ouvrir…")) {
                    NotificationCenter.default.post(name: .okiaOpenFile, object: nil)
                }
                .keyboardShortcut("o", modifiers: .command)
            }
            // 1.7 : le menu Aide ouvre l'aide de md Viewer (⌘?).
            CommandGroup(replacing: .help) {
                Button(tr("Aide de md Viewer")) {
                    NotificationCenter.default.post(name: .okiaAide, object: nil)
                }
                .keyboardShortcut("?", modifiers: .command)
                Button(tr("Nouveautés de la 1.7")) {
                    NotificationCenter.default.post(name: .okiaNouveautes, object: nil)
                }
            }
            #endif
        }

        // Le mode présentateur (1.4) : la fenêtre du public, à poser sur le projecteur (Mac). Elle ne reçoit jamais de fichier ni de lien : tout va à la fenêtre principale.
        WindowGroup(id: "public") {
            FenetrePublique()
                .modifier(LangueDeLApp())
        }
        .handlesExternalEvents(matching: [])
    }
}

/// Captures App Store (Debug) : OKIA_CLAIR force l'apparence claire de l'app, sans toucher au
/// réglage du Mac — les simulateurs se mettent en clair d'eux-mêmes, le Mac non.
/// Les vues suivent la langue choisie dans l'app, pas celle de l'appareil : les symboles localisés
/// (« AA » de la taille du texte, la lettre du livre, l'alphabet du tri) et les formats de SwiftUI
/// avec elles (30/10/2026 : en français sur un appareil en hindi, la barre montrait « कक »).
/// Sans choix dans l'app, c'est la langue de l'appareil, comme avant.
struct LangueDeLApp: ViewModifier {
    @ObservedObject private var loc = Localization.shared
    func body(content: Content) -> some View { content.environment(\.locale, loc.locale) }
}

private struct ApparenceDeCapture: ViewModifier {
    func body(content: Content) -> some View {
        #if DEBUG
        if ProcessInfo.processInfo.environment["OKIA_CLAIR"] != nil {
            content.preferredColorScheme(.light)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

// MARK: - App Intents (Siri · Spotlight · Raccourcis · Apple Intelligence)

/// A vault report exposed to Shortcuts/Siri so it can be picked as a parameter.
struct VaultReportEntity: AppEntity, Identifiable {
    let id: String          // "subfolder/name"
    let name: String
    let subfolder: String

    init(_ r: VaultReport) { id = r.id; name = r.name; subfolder = r.subfolder }

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Rapport" }
    static var defaultQuery = VaultReportQuery()

    var displayRepresentation: DisplayRepresentation {
        let title = name.hasSuffix(".md") ? String(name.dropLast(3)) : name
        return DisplayRepresentation(title: "\(title)", subtitle: "\(subfolder)")
    }
}

/// Lists/searches vault reports for the entity picker. Reads the vault directly
/// (from the shared bookmark) so it also works while configuring a shortcut.
struct VaultReportQuery: EntityQuery, EntityStringQuery {
    @MainActor private func allReports() -> [VaultReport] {
        let vault = VaultStore()
        vault.refresh()
        return vault.reports
    }

    func entities(for identifiers: [String]) async throws -> [VaultReportEntity] {
        let reports = await allReports()
        return reports.filter { identifiers.contains($0.id) }.map(VaultReportEntity.init)
    }

    func suggestedEntities() async throws -> [VaultReportEntity] {
        let reports = await allReports()
        return reports.prefix(30).map(VaultReportEntity.init)
    }

    func entities(matching string: String) async throws -> [VaultReportEntity] {
        let needle = string.lowercased()
        let reports = await allReports()
        return reports.filter { $0.name.lowercased().contains(needle) }.map(VaultReportEntity.init)
    }
}

/// Open a chosen report in md Viewer.
struct OpenReportIntent: AppIntent {
    // App Intents metadata must be compile-time static; the English translations
    // live in Localizable.xcstrings (resolved by the system language).
    static var title: LocalizedStringResource = "Ouvrir un rapport"
    static var description = IntentDescription("Ouvre un rapport du coffre dans md Viewer.")
    static var openAppWhenRun = true

    @Parameter(title: "Rapport") var report: VaultReportEntity
    @Dependency var store: DocumentStore

    static var parameterSummary: some ParameterSummary { Summary("Ouvrir \(\.$report)") }

    @MainActor func perform() async throws -> some IntentResult {
        store.cible.openReport(id: report.id)
        return .result()
    }
}

/// Open the most recent report.
struct OpenLatestReportIntent: AppIntent {
    static var title: LocalizedStringResource = "Ouvrir le dernier rapport"
    static var description = IntentDescription("Ouvre le rapport le plus récent du coffre.")
    static var openAppWhenRun = true

    @Dependency var store: DocumentStore

    @MainActor func perform() async throws -> some IntentResult {
        store.cible.openLatestReport()
        return .result()
    }
}

/// Open a report and present its Apple Intelligence summary (gracefully degrades
/// when Apple Intelligence is unavailable).
struct SummarizeReportIntent: AppIntent {
    static var title: LocalizedStringResource = "Résumer un rapport"
    static var description = IntentDescription("Ouvre un rapport et génère son résumé sur l’appareil.")
    static var openAppWhenRun = true

    @Parameter(title: "Rapport") var report: VaultReportEntity
    @Dependency var store: DocumentStore

    static var parameterSummary: some ParameterSummary { Summary("Résumer \(\.$report)") }

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        if DocumentSummarizer.isAvailable {
            store.cible.openReportAndSummarize(id: report.id)
            return .result(dialog: "Résumé de « \(report.name) » dans md Viewer.")
        } else {
            store.cible.openReport(id: report.id)
            return .result(dialog: "Le résumé n’est pas disponible sur cet appareil ; j’ouvre le rapport.")
        }
    }
}

/// Auto-registers spoken phrases in Siri / Spotlight / the Shortcuts app.
struct MdViewerShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenLatestReportIntent(),
                    phrases: ["Ouvre le dernier rapport dans \(.applicationName)",
                              "Dernier rapport \(.applicationName)",
                              "Open the latest report in \(.applicationName)",
                              "Latest report \(.applicationName)"],
                    shortTitle: "Dernier rapport",
                    systemImageName: "doc.text")
        AppShortcut(intent: SummarizeReportIntent(),
                    phrases: ["Résume un rapport dans \(.applicationName)",
                              "Résumé \(.applicationName)",
                              "Summarise a report in \(.applicationName)",
                              "Summarize a report in \(.applicationName)"],
                    shortTitle: "Résumer un rapport",
                    systemImageName: "sparkles")
        // 1.7 : « Ouvre un rapport » cède sa phrase à « Prépare un modèle » (dix phrases au plus) ;
        // l'action reste dans Raccourcis.
        AppShortcut(intent: PreparerModeleIntent(),
                    phrases: ["Prépare un modèle dans \(.applicationName)",
                              "Prépare un modèle avec \(.applicationName)",
                              "Crée un modèle dans \(.applicationName)",
                              "Prepare a template in \(.applicationName)",
                              "Make a template with \(.applicationName)"],
                    shortTitle: "Préparer un modèle",
                    systemImageName: "doc.badge.gearshape")
        // Option Analytic (1.4, fonction Mac n° 6).
        AppShortcut(intent: ImporterDocumentsIntent(),
                    phrases: ["Importe dans \(.applicationName)",
                              "Import into \(.applicationName)"],
                    shortTitle: "Importer",
                    systemImageName: "square.and.arrow.down.on.square")
        AppShortcut(intent: FichePageWebIntent(),
                    phrases: ["Fais la fiche d’une page avec \(.applicationName)",
                              "Fiche de page \(.applicationName)",
                              "Make a web page brief with \(.applicationName)"],
                    shortTitle: "Fiche d’une page",
                    systemImageName: "safari")
        AppShortcut(intent: AnalyserDocumentIntent(),
                    phrases: ["Analyse le document dans \(.applicationName)",
                              "Analyze the document in \(.applicationName)"],
                    shortTitle: "Analyser",
                    systemImageName: "person.2")
        // 1.6 (point 10) : le coffre dans Siri.
        AppShortcut(intent: InterrogerCoffreIntent(),
                    phrases: ["Demande à \(.applicationName)",
                              "Interroge le coffre de \(.applicationName)",
                              "Pose une question à \(.applicationName)",
                              "Ask \(.applicationName)",
                              "Ask my vault in \(.applicationName)"],
                    shortTitle: "Interroger le coffre",
                    systemImageName: "sparkles")
        AppShortcut(intent: EnvoyerAssistantIntent(),
                    phrases: ["Envoie le document à un assistant avec \(.applicationName)",
                              "Send the document to an assistant with \(.applicationName)"],
                    shortTitle: "Envoyer à un assistant",
                    systemImageName: "paperplane")
        // 1.7 : insérer au curseur de l'éditeur. ⚠️ La dixième, le maximum d'une app.
        AppShortcut(intent: InsererDansDocumentIntent(),
                    phrases: ["Insère dans \(.applicationName)",
                              "Ajoute dans \(.applicationName)",
                              "Écris dans \(.applicationName)",
                              "Insert into \(.applicationName)",
                              "Write in \(.applicationName)"],
                    shortTitle: "Insérer",
                    systemImageName: "text.badge.plus")
        // 1.7 : « Note une pensée » prend la place de « Exporte en PDF » (Patrick, 15/12/2026) ;
        // l'export en PDF annoté reste dans Raccourcis.
        AppShortcut(intent: NoterPenseeIntent(),
                    phrases: ["Note une pensée dans \(.applicationName)",
                              "Nouvelle pensée dans \(.applicationName)",
                              "Note a thought in \(.applicationName)",
                              "New thought in \(.applicationName)"],
                    shortTitle: "Noter une pensée",
                    systemImageName: "note.text")
    }
}

#if DEBUG && targetEnvironment(macCatalyst)
/// Le relevé de la barre des menus du Mac (harnais OKIA_RELEVE_MENUS) : NSApp.mainMenu, lu par le
/// runtime Objective-C — AppKit n'est pas importable depuis Mac Catalyst.
enum ReleveMenus {
    /// L'app au premier plan : la barre des menus ne prend les commandes d'un écran que de la
    /// fenêtre active (`focusedSceneValue`).
    static func activer() {
        guard let classe = NSClassFromString("NSApplication") as AnyObject?,
              let app = classe.perform(NSSelectorFromString("sharedApplication"))?.takeUnretainedValue() as? NSObject else { return }
        _ = app.perform(NSSelectorFromString("activateIgnoringOtherApps:"), with: NSNumber(value: true))
    }

    static func journaliser() {
        let log = Logger(subsystem: "ch.ok-ia.markdownviewer", category: "menus")
        guard let classe = NSClassFromString("NSApplication") as AnyObject?,
              let app = classe.perform(NSSelectorFromString("sharedApplication"))?.takeUnretainedValue() as? NSObject,
              let barre = app.value(forKey: "mainMenu") as? NSObject else {
            log.error("RELEVE pas de NSApp.mainMenu"); return
        }
        func parcourir(_ menu: NSObject, _ niveau: Int) {
            // Les entrées actives ou grisées comme à l'ouverture du menu.
            _ = menu.perform(NSSelectorFromString("update"))
            for item in (menu.value(forKey: "itemArray") as? [NSObject]) ?? [] {
                let titre = item.value(forKey: "title") as? String ?? ""
                let cache = (item.value(forKey: "hidden") as? Bool) == true ? " [masqué]" : ""
                let gris = (item.value(forKey: "enabled") as? Bool) == false ? " [grisé]" : ""
                let alt = (item.value(forKey: "alternate") as? Bool) == true ? " [alternative]" : ""
                let touche = item.value(forKey: "keyEquivalent") as? String ?? ""
                let masque = (item.value(forKey: "keyEquivalentModifierMask") as? Int) ?? 0
                let raccourci = touche.isEmpty ? "" : " ⟨\((masque & (1 << 20)) != 0 ? "⌘" : "")\((masque & (1 << 17)) != 0 ? "⇧" : "")\((masque & (1 << 19)) != 0 ? "⌥" : "")\(touche)⟩"
                let sep = (item.value(forKey: "separatorItem") as? Bool) == true ? "———" : titre + raccourci
                log.info("RELEVE \(String(repeating: "  ", count: niveau), privacy: .public)\(sep, privacy: .public)\(cache, privacy: .public)\(gris, privacy: .public)\(alt, privacy: .public)")
                if niveau < 3, let sous = item.value(forKey: "submenu") as? NSObject { parcourir(sous, niveau + 1) }
            }
        }
        parcourir(barre, 0)
        log.info("RELEVE fin")
    }

    static func choisir(_ chemin: String) {
        let log = Logger(subsystem: "ch.ok-ia.markdownviewer", category: "menus")
        guard let classe = NSClassFromString("NSApplication") as AnyObject?,
              let app = classe.perform(NSSelectorFromString("sharedApplication"))?.takeUnretainedValue() as? NSObject,
              var menu = app.value(forKey: "mainMenu") as? NSObject else { return }
        let noms = chemin.split(separator: ">").map(String.init)
        for (i, nom) in noms.enumerated() {
            _ = menu.perform(NSSelectorFromString("update"))
            let items = (menu.value(forKey: "itemArray") as? [NSObject]) ?? []
            guard let index = items.firstIndex(where: { ($0.value(forKey: "title") as? String) == nom }) else {
                log.error("RELEVE ACTION introuvable : \(nom, privacy: .public)"); return
            }
            if i == noms.count - 1 {
                // Un entier, pas un objet : `perform(_:with:)` ne passe que des objets.
                let sel = NSSelectorFromString("performActionForItemAtIndex:")
                typealias Choix = @convention(c) (AnyObject, Selector, Int) -> Void
                unsafeBitCast(menu.method(for: sel), to: Choix.self)(menu, sel, index)
                log.info("RELEVE ACTION choisie : \(chemin, privacy: .public)")
            } else if let sous = items[index].value(forKey: "submenu") as? NSObject {
                menu = sous
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            var chaine: [String] = []
            for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
                for w in scene.windows where !w.isHidden {
                    var vc = w.rootViewController
                    var maillons = [String(describing: type(of: w))]
                    while let p = vc?.presentedViewController { maillons.append(String(describing: type(of: p))); vc = p }
                    chaine.append(maillons.joined(separator: " > "))
                }
            }
            log.info("RELEVE APRES : \(chaine.isEmpty ? "rien de présenté" : chaine.joined(separator: " | "), privacy: .public)")
        }
    }
}
#endif
