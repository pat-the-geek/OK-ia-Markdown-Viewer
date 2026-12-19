import SwiftUI

/// La liste de l'accueil est-elle descendue de plus d'un écran ? Seule la flèche « Revenir en haut » la lit.
@MainActor @Observable
final class DefilementAccueil {
    var loin = false
}

/// La flèche « Revenir en haut » de l'accueil (Patrick, 12/12/2026 : « comme pour la liste d'articles de
/// fornews », en Liquid Glass) : un rond de verre clair, en bas à droite, qui n'apparaît qu'une fois la
/// liste descendue de plus d'un écran.
private struct FlecheHautAccueil: View {
    let etat: DefilementAccueil
    let action: () -> Void

    var body: some View {
        ZStack {
            if etat.loin {
                Button(action: action) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 48, height: 48)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .glassEffect(.clear.interactive(), in: Circle())
                .accessibilityLabel(tr("Revenir en haut de la liste"))
                .help(tr("Revenir en haut de la liste"))
                .padding(.trailing, 16)
                .padding(.bottom, 12)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: etat.loin)
    }
}

/// Shown when no document is loaded: OK-ia branded landing with open + sample
/// actions and a list of recently opened files.
struct EmptyStateView: View {
    @ObservedObject var recentsStore: RecentFilesStore
    @ObservedObject var vault: VaultStore
    var onOpen: () -> Void
    var onSample: () -> Void
    var onRecent: (RecentFile) -> Void
    var onPickVault: () -> Void
    var onOpenVault: (VaultReport) -> Void
    /// Un document analysé (option Analytic, 1.4) : « Documents analysés », à part du coffre.
    var onOpenAnalyse: (URL) -> Void = { _ in }

    @State private var showAbout = false
    @State private var analyses: [DocumentsAnalysesSection.DocumentAnalyse] = []
    /// La lecture des documents analysés en cours : seule la dernière demandée remplit la liste.
    @State private var lectureAnalyses = 0
    @Environment(\.scenePhase) private var phase
    @ObservedObject private var achat = AchatAnalytic.partage
    @ObservedObject private var annotes = DocumentsAnnotes.partage
    @EnvironmentObject private var store: DocumentStore
    @State private var showSettings = false
    /// La télécommande d'un diaporama (1.6, option Analytic).
    @State private var telecommande = false
    /// L'accueil montre des cartes avec vignettes, sauf aux tailles de texte d'accessibilité.
    @Environment(\.dynamicTypeSize) private var tailleTexte
    @Environment(\.horizontalSizeClass) private var largeur
    /// Le Duo (une charnière) : sa barre est une colonne, qui a la place que l'iPhone n'a pas.
    @State private var appareilPliable = false
    /// Le document dont on demande la suppression, en attente de confirmation.
    @State private var aSupprimer: Suppression?
    /// 1.6 : « Envoyer à un assistant », des documents choisis dans le coffre.
    @State private var dossierAssistant: DemandeDossier?
    @State private var erreurSuppression: String?
    @State private var erreurCoffre: String?
    @ObservedObject private var loc = Localization.shared
    /// La taille des cartes (`TailleAccueil`) ; sur Mac, celle de leur texte aussi.
    @AppStorage(TailleAccueil.cle) private var taille = 1.0
    /// 1.7 : celle du mur des pensées, à part (Patrick, 15/12/2026 : « La taille de l'affichage est
    /// indépendante coffre / pensée »).
    @AppStorage(TaillePensees.cle) private var taillePensees = 1.0
    /// La taille de la page affichée : le menu et les boutons − et + règlent celle-là.
    private var tailleDeLaPage: Binding<Double> { page == "pensees" ? $taillePensees : $taille }

    struct Suppression: Identifiable {
        let nom: String
        /// Ce qui distingue deux documents du même nom : sa date (et, au coffre, son dossier).
        let precision: String
        let duCoffre: Bool
        /// 1.7 : sur un appareil relié, ce qui arrive au document (la Corbeille du Mac).
        var message: String? = nil
        let action: () async throws -> Void
        let id = UUID()
    }

    /// La liste est-elle descendue de plus d'un écran ? Un objet à part, lu par la seule flèche.
    @State private var defileLoin = DefilementAccueil()
    /// 1.7 — Deux pages à l'accueil, « Coffre » et « Pensées », d'un balayage horizontal ; la
    /// dernière choisie revient au lancement suivant (Patrick, 15/12/2026).
    @AppStorage("okia.accueil.page") private var page = "coffre"
    @State private var penseeOuverte: EditionPensee?
    @State private var positionAccueil = ScrollPosition(edge: .top)

    private var recents: [RecentFile] { recentsStore.items }
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    var body: some View {
        // L'allure d'une app, pas d'une page : la barre du système porte les actions, et les
        // fichiers sont des listes groupées — la maison du Mac, de l'iPad et de l'iPhone.
        NavigationStack {
            // Les cartes hors d'une `List` : une rangée de cartes y est UNE ligne, et la liste ne
            // gardait qu'un menu contextuel pour toute la ligne, celui d'une seule carte — « Supprimer »
            // sur une carte supprimait sa voisine (Patrick, 31/10/2026, deux documents du même nom).
            TabView(selection: Binding(get: { page }, set: { p in withAnimation(.easeInOut(duration: 0.25)) { page = p } })) {
            Group {
                if enGrille {
                    ScrollView {
                        // Le premier en-tête, plus près du titre, comme dans la liste.
                        LazyVStack(alignment: .leading, spacing: 0) { sections }
                            .padding(.horizontal, 16)
                            .padding(.top, -19)
                            .padding(.bottom, 20)
                    }
                    .background(Color(uiColor: .systemGroupedBackground))
                    // Le bord du haut, pas la première carte : le grand titre « md Viewer » revient aussi.
                    .scrollPosition($positionAccueil)
                    .refreshable { await rechargerLeCoffre() }
                    // 1.7 : pincer agrandit ou réduit les vignettes, sur tous les appareils.
                    .simultaneousGesture(TailleAccueil.pincement($taille))
                    // Plus d'un écran sous le haut : la flèche apparaît. Un booléen, réévalué seulement
                    // quand il bascule, et lu par la seule flèche — défiler ne redessine pas l'accueil.
                    .onScrollGeometryChange(for: Bool.self) { g in
                        g.contentOffset.y + g.contentInsets.top > g.containerSize.height
                    } action: { _, loin in
                        defileLoin.loin = loin
                    }
                    .overlay(alignment: .bottomTrailing) {
                        FlecheHautAccueil(etat: defileLoin) {
                            withAnimation(.easeInOut(duration: 0.35)) { positionAccueil.scrollTo(edge: .top) }
                        }
                    }
                } else {
                    List { sections }
                        .listStyle(.insetGrouped)
                        .refreshable { await rechargerLeCoffre() }
                }
            }
            .modifier(TexteAccueil(taille: taille))
            .tag("coffre")
            MurPensees { p in rendreLeClavier(); penseeOuverte = EditionPensee(pensee: p) }
                .tag("pensees")
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .background(Color(uiColor: .systemGroupedBackground))
            .safeAreaInset(edge: .top, spacing: 0) { choixPage }
            // Une analyse du coffre lancée par un assistant (MCP, 1.6) se voit et s'arrête d'ici.
            .safeAreaInset(edge: .bottom) { BandeauAnalyseAssistant() }
            .environment(\.accueilEnGrille, enGrille)
            .navigationTitle("md Viewer")
            .toolbar { barreAccueil }
            #if DUO_SDK && !targetEnvironment(macCatalyst)
            .background {
                if #available(iOS 27.1, *) {
                    DetecteurCharniere { pliable, _, _ in appareilPliable = pliable }
                        .allowsHitTesting(false)
                }
            }
            #endif
        }
        // Hors du fil principal : le coffre peut être un partage réseau lent.
        .task { await vault.rafraichirEnArrierePlan() }
        // Les documents analysés, relus à chaque retour à l'accueil (un import vient peut-être d'y entrer).
        .task(id: achat.acces) { rechargerAnalyses() }
        .onAppear { rechargerAnalyses() }
        // L'accueil reste vivant sous un document (`RootView`) : au retour, il relit comme à
        // l'apparition.
        .onChange(of: store.document == nil) { _, accueil in
            guard accueil else { return }
            rechargerAnalyses()
            Task { await vault.rafraichirEnArrierePlan() }
        }
        // Revenir à l'app (sur Mac, à sa fenêtre) relit aussi : un document a pu arriver d'ailleurs.
        .onChange(of: phase) { _, p in if p == .active { rechargerAnalyses() } }
        .confirmationDialog(tr("Supprimer « %@ » ?", aSupprimer?.nom ?? ""),
                            isPresented: Binding(get: { aSupprimer != nil }, set: { if !$0 { aSupprimer = nil } }),
                            titleVisibility: .visible, presenting: aSupprimer) { s in
            Button(tr("Supprimer"), role: .destructive) {
                Task { do { try await s.action() } catch { erreurSuppression = error.localizedDescription } }
            }
            Button(tr("Annuler"), role: .cancel) {}
        } message: { s in
            Text(s.precision + "\n" + (s.message ?? (s.duCoffre
                 ? tr("Le rapport est retiré du coffre « %@ », sur tous vos appareils.", vault.folderName ?? "")
                 : tr("Le document est retiré du dossier « Documents analysés », sur tous vos appareils."))))
        }
        .alert(tr("Impossible de mettre le document dans le coffre."),
               isPresented: Binding(get: { erreurCoffre != nil }, set: { if !$0 { erreurCoffre = nil } })) {
            Button("OK") {}
        } message: {
            Text(erreurCoffre ?? "")
        }
        .alert(tr("Impossible de supprimer le document."),
               isPresented: Binding(get: { erreurSuppression != nil }, set: { if !$0 { erreurSuppression = nil } })) {
            Button("OK") {}
        } message: {
            Text(erreurSuppression ?? "")
        }
        .sheet(isPresented: $showAbout) { AboutLibrariesView().fermerEnTirant() }
        .sheet(item: $penseeOuverte) { e in EditeurPensee(existante: e.pensee).environmentObject(store) }
        .sheet(item: $dossierAssistant) { d in EnvoyerAssistantView(demande: d) }
        .sheet(isPresented: $showSettings) { SettingsView().fermerEnTirant() }
        // La barre des menus du Mac et de l'iPad (`MenusMac`), tant que l'accueil est en vue.
        .focusedSceneValue(\.menusAccueil, BarreDesMenus.presente && store.document == nil ? menusMac : nil)
        .fullScreenCover(isPresented: $telecommande) { TelecommandeView() }
        #if DEBUG
        // OKIA_TELECOMMANDE=1 : ouvre la télécommande au lancement (essai à deux simulateurs).
        .task {
            if ProcessInfo.processInfo.environment["OKIA_TELECOMMANDE"] != nil {
                try? await Task.sleep(for: .seconds(2))
                store.avecOption { telecommande = true }
            }
        }
        #endif
    }

    /// « Mettre dans le coffre » (1.5.1) : le document analysé passe dans « coffre md viewer », hors du
    /// fil principal (le coffre peut être un partage réseau) ; il quitte la liste des documents
    /// analysés et le coffre est relu.
    private func mettreDansCoffre(_ d: DocumentsAnalysesSection.DocumentAnalyse) {
        Task {
            let issue = await Task.detached(priority: .userInitiated) { () -> Result<URL, Error> in
                Result { try RangementDocuments.mettreDansCoffre(d.url) }
            }.value
            switch issue {
            case .success:
                // Son ancien signet ne mène plus nulle part : il quitte les récents.
                RecentFilesStore.partage.retirer(url: d.url)
                analyses.removeAll { $0.url == d.url }
                RechercheCoffre.partage.indexerSpotlight()
                await vault.rafraichirEnArrierePlan(forcee: true)
            case .failure(let e):
                erreurCoffre = e.localizedDescription
            }
        }
    }

    /// La date entière d'un document, dans la confirmation de sa suppression.
    private func dateComplete(_ date: Date) -> String {
        date.formatted(.dateTime.locale(Localization.shared.locale).day().month(.abbreviated).year().hour().minute())
    }

    /// Les sections de l'accueil, les mêmes en cartes et en liste.
    @ViewBuilder private var sections: some View {
        if recents.isEmpty && !vault.hasFolder && ModeCoffre.courant != .client {
            accueilVide
        }
        // Les dernières consultations, à part du coffre : un bandeau qu'on fait défiler de côté, sur
        // un fond teinté (Patrick, 15/12/2026 : « on doit mieux distinguer les dernières
        // consultations et les documents dans le coffre » — le bandeau, choisi parmi trois).
        if !recents.isEmpty {
            Section {
                if enGrille {
                    BandeauRepris { ForEach(recents) { item in carteRecente(item).id(item.id.uuidString + item.name) } }
                } else {
                    ForEach(recents) { item in ligneRecente(item) }
                        .onDelete { positions in positions.map { recents[$0] }.forEach(recentsStore.remove) }
                }
            } header: {
                Label(tr("Repris récemment"), systemImage: "clock.arrow.circlepath")
                    .foregroundStyle(.primary)
                    .enTeteAccueil()
            }
        }
        // 1.6, appareil client : le coffre du Mac relié, à la place de celui de l'appareil — ni
        // dossier à choisir, ni lecture du disque (`CoffreDuMacSection`).
        if ModeCoffre.courant == .client {
            // 1.7 : supprimer un document du Mac, qui va à la Corbeille du Mac (Patrick, 12/12/2026).
            CoffreDuMacSection(supprimer: { f in
                let mac = ClientMac.partage.lien?.nomMac ?? "Mac"
                aSupprimer = Suppression(nom: f.titre, precision: dateComplete(f.date), duCoffre: true,
                                         message: tr("Le document va à la Corbeille de « %@ », d’où vous pouvez le reprendre.", mac)) {
                    try await ClientMac.partage.mettreALaCorbeille(f.id)
                }
            })
        } else {
            sectionsDuCoffre
        }
        Section {
            EmptyView()
        } footer: {
            signature
        }
    }

    /// Les documents analysés et le coffre de l'appareil (autonome ou fournisseur).
    @ViewBuilder private var sectionsDuCoffre: some View {
        DocumentsAnalysesSection(documents: analyses, ouvrir: onOpenAnalyse, supprimer: { d in
            aSupprimer = Suppression(nom: d.nom, precision: dateComplete(d.date), duCoffre: false) {
                RecentFilesStore.partage.retirer(url: d.url)
                try SuppressionDocument.supprimer(d.url)
                analyses.removeAll { $0.url == d.url }
                RechercheCoffre.partage.indexerSpotlight()
            }
        }, mettreDansCoffre: vault.hasFolder ? { d in mettreDansCoffre(d) } : nil)
        VaultSectionView(vault: vault, dejaRepris: reprisAujourdhui, onPick: onPickVault, onOpen: onOpenVault, onDelete: { r in
            aSupprimer = Suppression(nom: (r.name as NSString).deletingPathExtension,
                                     precision: r.mentionDossier + dateComplete(r.modified),
                                     duCoffre: true) {
                try vault.supprimer(r)
            }
        }, onEnvoyer: { dossierAssistant = $0 }, onDupliquer: { dupliquer($0) })
    }

    @ToolbarContentBuilder private var barreAccueil: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Menu {
                Button { showSettings = true } label: { Label(tr("Réglages"), systemImage: "gearshape") }
                // 1.7 : la taille des vignettes sur iPhone et iPad (sur Mac, − et + dans la barre).
                if (enGrille || page == "pensees") && !TailleAccueil.surMac {
                    ReglageTailleVignettes(taille: tailleDeLaPage)
                }
                #if !targetEnvironment(macCatalyst)
                // La télécommande a quitté la barre de l'iPhone pour « Analyse » : ici, elle s'ouvre
                // d'un simple appui (Patrick, 4/12/2026 : « comment appeler la télécommande
                // maintenant »), l'appui long sur le dossier ne se devinait pas.
                Button { store.avecOption { telecommande = true } } label: {
                    Label(tr("Télécommande d’un diaporama…"), systemImage: "appletvremote.gen4")
                }
                #endif
                // 1.7 : l'aide de md Viewer, en ligne (Patrick, 13/12/2026).
                Button { NotificationCenter.default.post(name: .okiaAide, object: store) } label: {
                    Label(tr("Aide"), systemImage: "questionmark.circle")
                }
                // L'exemple quitte la barre pour faire place à la télécommande (Patrick, 13/11/2026).
                Button(action: onSample) { Label(tr("Voir un exemple"), systemImage: "doc.text.image") }
                Button { showAbout = true } label: {
                    Label(tr("Librairies & licences"), systemImage: "info.circle")
                }
            } label: {
                Image.barre("gearshape")
            }
            .teinteBarre()
            .accessibilityLabel(tr("Réglages"))
            .accessibilityIdentifier("accueil.reglages")
        }
        if barreEtroite { groupeFichiers }
        // Sur Mac : réduire et agrandir l'accueil, comme la taille des icônes du Finder.
        // À la taille extrême, le bouton ne fait rien : jamais `.disabled` dans la barre du Mac
        // (`inactifDansLaBarre`) — l'iMac plantait au changement d'apparence, accueil au plus petit
        // ou au plus grand (15, 16 et 17/12/2026, builds 324 à 343).
        if TailleAccueil.surMac {
            ToolbarItemGroup(placement: .primaryAction) {
                Button { tailleDeLaPage.wrappedValue = TailleAccueil.voisin(de: tailleDeLaPage.wrappedValue, plus: false) } label: {
                    Image.barre("minus.magnifyingglass")
                }
                .teinteBarre()
                .inactifDansLaBarre(tailleDeLaPage.wrappedValue <= TailleAccueil.crans.first!)
                .accessibilityLabel(tr("Réduire l’affichage"))
                .accessibilityIdentifier("accueil.reduire")
                Button { tailleDeLaPage.wrappedValue = TailleAccueil.voisin(de: tailleDeLaPage.wrappedValue, plus: true) } label: {
                    Image.barre("plus.magnifyingglass")
                }
                .teinteBarre()
                .inactifDansLaBarre(tailleDeLaPage.wrappedValue >= TailleAccueil.crans.last!)
                .accessibilityLabel(tr("Agrandir l’affichage"))
                .accessibilityIdentifier("accueil.agrandir")
            }
            ToolbarSpacer(.fixed, placement: .primaryAction)
        }
        // Option Analytic (1.4) : la recherche et l'analyse de tout le coffre, en vue dans la barre
        // plutôt que dans les en-têtes des listes (Patrick, 28/10/2026 : « les mettre en valeur »).
        // Sans l'option, elles mènent à la vitrine.
        // Sur un appareil relié, le coffre du Mac : la recherche et l'analyse viennent du Mac (1.6).
        if aDesFichiers || !analyses.isEmpty || !annotes.cles.isEmpty {
            ToolbarItemGroup(placement: .primaryAction) {
                Button { NotificationCenter.default.post(name: .okiaRechercheCoffre, object: store) } label: {
                    Image.barre("magnifyingglass")
                }
                .teinteBarre()
                .accessibilityLabel(tr("Rechercher dans le coffre"))
                .accessibilityIdentifier("accueil.recherche")
                // « Interroger le coffre » (1.6) est le troisième onglet de la recherche, après
                // « Par le sens » (Patrick, 1/12/2026) : plus de bouton à part.
                // Un libellé en vue (Patrick, 4/12/2026 : « Je ne trouve pas l'option analyse du
                // coffre ») : l'icône seule ne se devinait pas. Court sur iPhone, où la télécommande a
                // quitté la barre pour lui faire place (« Oui, retire-la »).
                Button { NotificationCenter.default.post(name: .okiaAnalyseCoffre, object: store) } label: {
                    // La barre ne garde que l'icône d'un `Label` : l'icône et le texte côte à côte.
                    HStack(spacing: 6) {
                        Image(systemName: "chart.dots.scatter")
                        Text(largeur == .compact ? tr("Analyse") : tr("Analyse du coffre")).lineLimit(1)
                    }
                }
                .teinteBarre()
                .accessibilityLabel(tr("Analyser le coffre"))
                .accessibilityIdentifier("accueil.analyse")
                // Toutes les annotations (1.5.1) : depuis la 1.7, le quatrième onglet de la recherche
                // (Patrick, 8/12/2026), plus de surligneur dans la barre.
            }
            ToolbarSpacer(.fixed, placement: .primaryAction)
        }
        if !barreEtroite { groupeFichiers }
    }

    /// « Nouveau document » et « Ouvrir un fichier ».
    @ToolbarContentBuilder private var groupeFichiers: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            boutonNouveau
            // La télécommande n'a plus de bouton dans la barre de l'iPhone (Patrick, 4/12/2026 : sa
            // place va au libellé « Analyse ») : elle reste dans le menu du bouton dossier.
            // Tous les fichiers du coffre, par dossier (1.6) : en vue partout depuis le build 329,
            // téléphones compris (Patrick, 15/12/2026, Duo replié : « il faut ajouter un bouton pour
            // ouvrir les fichiers du coffre ») ; il n'était que dans le menu du dossier.
            // Sauf sur l'iPhone : sa barre ne tenait plus tout, et iOS rangeait « Analyse » dans son
            // propre « … », sans rien dire, même sur un 18 Pro Max (test des barres, 19/12/2026 ;
            // Patrick : « Corrige »). Il y reste dans le menu du dossier, juste à côté.
            if aDesFichiers && (!barreEtroite || appareilPliable) {
                Button { NotificationCenter.default.post(name: .okiaFichiersCoffre, object: store) } label: {
                    Image.barre("list.bullet.rectangle")
                }
                .teinteBarre()
                .accessibilityLabel(tr("Fichiers du coffre"))
                .accessibilityIdentifier("accueil.fichiers")
            }
            Menu {
                // 1.7 : écrire un document, rangé dans le coffre au mois en cours, ou ailleurs : un
                // dossier choisi dans Fichiers (Patrick, 8/12/2026).
                ElementsNouveauDocument(store: store)
                Button(action: onOpen) { Label(tr("Ouvrir un fichier"), systemImage: "folder") }
                if aDesFichiers {
                    Button { NotificationCenter.default.post(name: .okiaFichiersCoffre, object: store) } label: {
                        Label(tr("Fichiers du coffre"), systemImage: "list.bullet.rectangle")
                    }
                }
                Button { ImportEnCours.demander(pour: store) } label: {
                    Label(tr("Importer un document…"), systemImage: "square.and.arrow.down.on.square")
                }
                #if !targetEnvironment(macCatalyst)
                // Piloter le diaporama du Mac ou de l'iPad depuis cet appareil (1.6, option Analytic).
                Button { store.avecOption { telecommande = true } } label: {
                    Label(tr("Télécommande d’un diaporama…"), systemImage: "appletvremote.gen4")
                }
                #endif
            } label: {
                Image.barre("folder")
            } primaryAction: {
                onOpen()
            }
                .teinteBarre()
                .accessibilityLabel(tr("Ouvrir un fichier"))
                .accessibilityIdentifier("accueil.dossier")
        }
    }

    /// 1.7 : l'écran étroit — iPhone tenu droit, Duo replié. Sur le Duo replié, la barre devient une
    /// colonne le long de l'heure, et le vrai appareil n'en montrait que les trois premiers boutons :
    /// « Nouveau document » et le dossier n'y étaient plus (Patrick, 8/12/2026 : « Je ne vois pas le
    /// bouton du dessous »). Ils passent juste après les réglages ; les annotations sont un onglet de
    /// la recherche.
    private var barreEtroite: Bool {
        largeur == .compact && !TailleAccueil.surMac
    }

    /// 1.7 : « Nouveau document » en vue dans la barre (Patrick, 9/12/2026 : « Je ne vois pas
    /// comment créer un nouveau fichier ») — il n'était que dans le menu du bouton dossier, qui
    /// s'ouvre par un appui long (le toucher ouvre un fichier). Le menu s'ouvre au toucher.
    /// Un « + » (Patrick, 8/12/2026, Duo replié) : le ✎ se confondait avec le surligneur, juste au-dessus.
    /// Relié au Mac (client) : « Dans le coffre » le fait créer par le Mac, dans son coffre (Patrick,
    /// 8/12/2026 : « On doit pouvoir créer un fichier dans le coffre »).
    /// 1.7 : les modèles (TACHES-1.7.md point 2) — le menu propose le document vide et les modèles.
    @ViewBuilder private var boutonNouveau: some View {
        // 1.7 : sur la page « Pensées », le « + » écrit une pensée.
        if page == "pensees" {
            Button { rendreLeClavier(); penseeOuverte = EditionPensee(pensee: nil) } label: { Image.barre("plus") }
                .teinteBarre()
                // Sur Mac et sur iPad, ⇧⌘N est dans Fichier (`MenusMac`).
                                .keyboardShortcut(BarreDesMenus.presente ? nil : KeyboardShortcut("n", modifiers: [.command, .shift]))
                .accessibilityLabel(tr("Nouvelle pensée"))
                .accessibilityIdentifier("accueil.nouveau")
        } else {
        Menu {
            ContenuNouveauDocument(store: store)
        } label: {
            Image.barre("plus")
        }
        .teinteBarre()
        .accessibilityLabel(tr("Nouveau document"))
        .accessibilityIdentifier("accueil.nouveau")
        }
    }

    /// Tirer l'accueil vers le bas relit le coffre, comme le mur des Pensées (Patrick, 15/12/2026) :
    /// le même travail que le bouton « Recharger le coffre » — le Mac relié, ou le dossier de
    /// l'appareil. La roue reste tant que la relecture n'est pas finie.
    private func rechargerLeCoffre() async {
        // Un appareil relié : la roue n’attend pas le Mac. La relecture du coffre par le Mac part
        // en arrière-plan ; l'en-tête du coffre montre qu'elle travaille (« Demande au Mac… ») et la
        // liste se met à jour à son retour. Attendre ne serait-ce que la synchronisation simple —
        // plusieurs allers-retours par Tailscale, le disque du Mac relu — faisait tourner la roue
        // longtemps (Patrick, 15/12/2026 : « je trouve lent », puis « rafraîchissement est long »).
        if ModeCoffre.courant == .client {
            Task { await ClientMac.partage.synchroniser(forcee: true) }
            try? await Task.sleep(for: .milliseconds(400))
        } else if vault.hasFolder {
            await vault.rafraichirEnArrierePlan(forcee: true)
        }
    }

    /// La recherche du mur rend le clavier avant qu'une pensée s'ouvre : sinon, la feuille refermée,
    /// il revenait sur la recherche et n'en partait plus (Patrick, 15/12/2026, Duo replié).
    private func rendreLeClavier() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    /// 1.7 : « Coffre » ou « Pensées », en haut de l'accueil ; un balayage horizontal fait de même.
    private var choixPage: some View {
        Picker(tr("Page de l’accueil"), selection: Binding(get: { page }, set: { p in withAnimation(.easeInOut(duration: 0.25)) { page = p } })) {
            Text(tr("Coffre")).tag("coffre")
            Text(tr("Pensées")).tag("pensees")
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(maxWidth: 300)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    /// 1.7 : « Dupliquer pour modifier » — « nom copie.md » à côté, ouvert dans l'éditeur.
    private func dupliquer(_ r: VaultReport) {
        guard let racine = vault.resolveFolder() else { return }
        let u = r.url(dans: racine)
        let suffixe = tr("copie")
        Task {
            let resultat = await Task.detached(priority: .userInitiated) { () -> Result<URL, Error> in
                Result { try EditionDocument.dupliquer(u, racine: racine, suffixe: suffixe) }
            }.value
            switch resultat {
            case .success(let copie):
                store.editionDemandee = copie
                store.ouvrirHorsFil(url: copie)
                vault.refresh()
            case .failure(let e):
                store.errorMessage = e.localizedDescription
            }
        }
    }

    /// Un coffre à parcourir : celui de l'appareil, ou celui du Mac relié.
    private var aDesFichiers: Bool {
        !vault.reports.isEmpty || ModeCoffre.courant == .client
    }

    /// Rien d'ouvert encore : l'écran vide du système, avec les deux premiers gestes.
    private var accueilVide: some View {
        Section {
            ContentUnavailableView {
                Label("OK-ia Markdown Viewer", systemImage: "flowchart")
            } description: {
                Text(tr("Ce que les algorithmes ignorent encore."))
            } actions: {
                Button(tr("Ouvrir un fichier"), action: onOpen)
                    .buttonStyle(.borderedProminent)
                Button(tr("Voir un exemple"), action: onSample)
                // Option Analytic : un Word, un PDF, un PowerPoint devient un document md Viewer.
                Button(tr("Importer un document…")) { ImportEnCours.demander(pour: store) }
                    .font(.subheadline)
            }
            .tint(orange)
        }
        .listRowBackground(Color.clear)
    }

    /// La signature, au pied de la liste : la devise et le logo OK-ia.
    private var signature: some View {
        VStack(spacing: 8) {
            Image("OKiaWideLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 64)
                .opacity(0.6)
                .accessibilityLabel("OK-ia")
            // La devise, sauf quand l'écran vide la porte déjà.
            if !(recents.isEmpty && !vault.hasFolder) {
                Text(tr("Ce que les algorithmes ignorent encore."))
                    .font(.caption)
                    .italic()
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
    }

    /// Les récents, découpés par date d'ouverture. Une liste de douze noms ne dit pas
    /// d'elle-même ce qui date d'aujourd'hui et ce qui remonte au mois dernier ; les
    /// intitulés le disent, et la mention de chaque ligne n'a plus qu'à préciser l'heure.
    /// (Jusqu'au build 328, découpés par date ; le bandeau les montre d'un seul tenant, chaque carte
    /// disant son jour.)

    /// Les cartes partout, l'iPhone compris (Patrick, 28/10/2026 : « il faut utiliser des
    /// thumbnails aussi sur iPhone petit écran ») ; la liste revient aux tailles de texte
    /// d'accessibilité, où deux cartes côte à côte ne laissent plus lire les noms.
    private var enGrille: Bool { !tailleTexte.isAccessibilitySize }

    /// La mention d'un récent : sa date, précédée de son dossier quand un autre récent porte le même
    /// nom — comme le coffre, qui donne toujours le sien.
    private func mentionRecente(_ item: RecentFile) -> String {
        // Le jour et l'heure de la consultation, toujours (Patrick, 15/12/2026 : « on indiquera
        // l'heure et la date de consultation dans le bandeau ») : « 15 déc. · 19:14 ».
        let o = item.openedAt
        let locale = Localization.shared.locale
        let memeAnnee = Calendar.current.isDate(o, equalTo: Date(), toGranularity: .year)
        let jour = memeAnnee ? o.formatted(.dateTime.locale(locale).day().month(.abbreviated))
                             : o.formatted(.dateTime.locale(locale).day().month(.abbreviated).year())
        let date = jour + " · " + o.formatted(.dateTime.locale(locale).hour().minute())
        guard recents.contains(where: { $0.id != item.id && $0.name == item.name }),
              let dossier = recentsStore.dossier(item) else { return date }
        return dossier + " · " + date
    }

    /// Les documents repris aujourd'hui (leur chemin) : le coffre ne les montre pas une deuxième fois
    /// juste en dessous du bandeau.
    private var reprisAujourdhui: Set<String> {
        Set(recents.filter { Calendar.current.isDateInToday($0.openedAt) }
            .compactMap { recentsStore.cheminNote($0)?.cheminSansDisque })
    }

    /// D'où un récent a été ouvert (Patrick, 15/12/2026 : « indiquer si le document consulté l'a été
    /// depuis le coffre ou depuis l'extérieur du coffre »). Sans toucher au disque.
    private func origineRecente(_ item: RecentFile) -> (symbole: String, texte: String) {
        let horsCoffre = (symbole: "folder", texte: tr("Hors du coffre"))
        if item.isRemote { return (symbole: "globe", texte: tr("Hors du coffre")) }
        guard let chemin = recentsStore.cheminNote(item) else { return horsCoffre }
        let duCoffre = ModeCoffre.courant == .client ? ClientMac.estCopieDuCoffre(chemin) : vault.contientSansDisque(chemin)
        return duCoffre ? (symbole: "archivebox", texte: tr("Coffre")) : horsCoffre
    }

    /// Un récent en carte : mêmes gestes que la ligne.
    private func carteRecente(_ item: RecentFile) -> some View {
        CarteDocument(nom: (item.name as NSString).deletingPathExtension,
                      mention: mentionRecente(item),
                      origine: origineRecente(item),
                      resoudre: { await recentsStore.cheminPourVignette(item).map { ($0, $0) } },
                      action: { onRecent(item) }) {
            BoutonNouvelleFenetre {
                DocumentAOuvrir(nom: item.name, signet: item.bookmark, adresse: item.remoteURLString)
            }
            boutonSupprimerRecent(item)
            Button(role: .destructive) { recentsStore.remove(item) } label: {
                Label(tr("Retirer de la liste"), systemImage: "minus.circle")
            }
        }
    }

    /// « Supprimer » sur un récent du coffre. Un document qu'on vient de créer arrive en tête des
    /// récents, où il n'y avait que « Retirer de la liste » (Patrick, 13/12/2026 : « On ne peut pas
    /// supprimer un fichier qu'on vient de créer »). Seulement pour un fichier du coffre : un fichier
    /// ouvert depuis Fichiers n'est pas à md Viewer.
    ///
    /// 1.7 — Sur un appareil relié aussi : le fichier va à la Corbeille du Mac, et le récent s'en va
    /// avec lui (Patrick, 16/12/2026 : « 2 options : supprimer le signet et supprimer le fichier (ce
    /// qui supprimera aussi le signet) » ; il n'y avait que « Retirer de la liste »).
    @ViewBuilder private func boutonSupprimerRecent(_ item: RecentFile) -> some View {
        if ModeCoffre.courant == .client, !item.isRemote, let chemin = recentsStore.cheminNote(item),
           ClientMac.estCopieDuCoffre(chemin), let id = ClientMac.idDuCache(chemin), id.hasPrefix("coffre:") {
            Button(role: .destructive) {
                let mac = ClientMac.partage.lien?.nomMac ?? "Mac"
                aSupprimer = Suppression(nom: (item.name as NSString).deletingPathExtension,
                                         precision: dateComplete(item.openedAt), duCoffre: true,
                                         message: tr("Le document va à la Corbeille de « %@ », d’où vous pouvez le reprendre.", mac)) {
                    do {
                        try await ClientMac.partage.mettreALaCorbeille(id)
                    } catch where error.localizedDescription.hasPrefix("Document inconnu") {
                        // Déjà parti du Mac (supprimé là-bas) : il ne reste que le récent à retirer.
                    }
                    recentsStore.remove(item)
                }
            } label: {
                Label(tr("Supprimer le fichier"), systemImage: "trash")
            }
        } else if ModeCoffre.courant != .client, !item.isRemote,
           let chemin = recentsStore.cheminNote(item), vault.contientSansDisque(chemin) {
            Button(role: .destructive) {
                aSupprimer = Suppression(nom: (item.name as NSString).deletingPathExtension,
                                         precision: dateComplete(item.openedAt), duCoffre: true) {
                    guard let url = await recentsStore.resoudrePourOuvrir(item) else {
                        throw CocoaError(.fileNoSuchFile)
                    }
                    let racine = await vault.porteeHorsFil(de: url)
                    let ouvert = racine?.startAccessingSecurityScopedResource() ?? false
                    defer { if ouvert { racine?.stopAccessingSecurityScopedResource() } }
                    try SuppressionDocument.supprimer(url)
                    recentsStore.remove(item)
                    RechercheCoffre.partage.indexerSpotlight()
                    await vault.rafraichirEnArrierePlan(forcee: true)
                }
            } label: {
                Label(tr("Supprimer le fichier"), systemImage: "trash")
            }
        }
    }

    /// Relit les documents analysés. Au lancement, la liste restait vide sur Mac alors que la
    /// recherche les trouvait (Patrick, 30/10/2026 : pas de section « Documents analysés ») : une
    /// lecture partie avant les droits ou avant le conteneur iCloud ne trouvait rien, et rien ne la
    /// refaisait. Désormais la dernière lecture demandée l'emporte, et une liste vide alors qu'iCloud
    /// est là est relue un peu plus tard, le temps que le conteneur réponde.
    private func rechargerAnalyses() {
        lectureAnalyses += 1
        let lecture = lectureAnalyses
        Task {
            var lus = await DocumentsAnalysesSection.charger()
            var essai = 0
            while lus.isEmpty, essai < 3, achat.acces, FileManager.default.ubiquityIdentityToken != nil {
                essai += 1
                try? await Task.sleep(for: .seconds(2 * essai))
                guard lecture == lectureAnalyses else { return }
                lus = await DocumentsAnalysesSection.charger()
            }
            guard lecture == lectureAnalyses else { return }
            analyses = lus
        }
    }

    private func ligneRecente(_ item: RecentFile) -> some View {
        Button { onRecent(item) } label: {
            Label {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(mentionRecente(item))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    MarqueAnnoteeLigne(resoudre: { await recentsStore.cheminPourVignette(item).map { ($0, $0) } })
                }
            } icon: {
                Image(systemName: item.isRemote ? "arrow.down.doc" : "doc.richtext")
                    .foregroundStyle(orange)
            }
        }
        // Le nom en noir, l'icône seule en orange : un bouton de liste prendrait sinon la couleur
        // de l'app pour tout son libellé.
        .tint(.primary)
        .contextMenu {
            // Pour comparer (1.4) : le document dans une autre fenêtre, à côté de celle-ci.
            BoutonNouvelleFenetre {
                DocumentAOuvrir(nom: item.name, signet: item.bookmark, adresse: item.remoteURLString)
            }
            boutonSupprimerRecent(item)
            Button(role: .destructive) { recentsStore.remove(item) } label: {
                Label(tr("Retirer de la liste"), systemImage: "minus.circle")
            }
        }
    }
}

// MARK: - À propos des librairies

/// One third-party component the viewer relies on.
private struct LibraryInfo: Identifiable {
    let id = UUID()
    let name: String
    let version: String?
    let role: String
    let license: String
    let availability: Availability
    let url: URL?

    enum Availability {
        case offline    // bundled in the app, works with no network
        case network    // needs a connection (map tiles)
        case system     // provided by the OS

        var label: String {
            switch self {
            case .offline: return tr("Hors-ligne")
            case .network: return tr("En ligne")
            case .system:  return tr("Système")
            }
        }
        var icon: String {
            switch self {
            case .offline: return "wifi.slash"
            case .network: return "wifi"
            case .system:  return "apple.logo"
            }
        }
    }
}

/// Information panel listing the libraries the viewer uses, with versions,
/// roles, licenses and whether they run offline. Presented as a sheet.
struct AboutLibrariesView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var loc = Localization.shared
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    private var libraries: [LibraryInfo] {
        [
        LibraryInfo(name: "marked", version: "18.0.5",
                    role: tr("Conversion Markdown → HTML (le cœur du rendu)."),
                    license: "MIT", availability: .offline,
                    url: URL(string: "https://marked.js.org")),
        LibraryInfo(name: "Mermaid", version: "11.15.0",
                    role: tr("Diagrammes : flowchart, séquence, gantt, pie, mindmap."),
                    license: "MIT", availability: .offline,
                    url: URL(string: "https://mermaid.js.org")),
        LibraryInfo(name: "Leaflet", version: "1.9.4",
                    role: tr("Cartes géographiques interactives et marqueurs (blocs ```leaflet)."),
                    license: "BSD-2-Clause", availability: .offline,
                    url: URL(string: "https://leafletjs.com")),
        LibraryInfo(name: "MapLibre GL JS", version: "5.24.0",
                    role: tr("Rendu des fonds de carte vectoriels."),
                    license: "BSD-3-Clause", availability: .offline,
                    url: URL(string: "https://maplibre.org")),
        LibraryInfo(name: "maplibre-gl-leaflet", version: "0.1.4",
                    role: tr("Liaison entre Leaflet et MapLibre."),
                    license: "ISC", availability: .offline,
                    url: URL(string: "https://github.com/maplibre/maplibre-gl-leaflet")),
        LibraryInfo(name: "OpenFreeMap & OpenStreetMap", version: nil,
                    role: tr("Fonds de carte (tuiles) affichés par Leaflet."),
                    license: "ODbL", availability: .network,
                    url: URL(string: "https://www.openstreetmap.org/copyright")),
        LibraryInfo(name: "Nunito", version: nil,
                    role: tr("Police d'affichage des titres (charte OK-ia)."),
                    license: "SIL OFL 1.1", availability: .offline,
                    url: URL(string: "https://fonts.google.com/specimen/Nunito")),
        LibraryInfo(name: "WebKit · WKWebView", version: nil,
                    role: tr("Moteur web qui exécute le pipeline de rendu."),
                    license: "Apple", availability: .system,
                    url: nil)
        ]
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(libraries) { lib in row(lib) }
                } header: {
                    Text(tr("Librairies utilisées"))
                } footer: {
                    Text(tr("Le rendu Markdown, les diagrammes et les cartes fonctionnent **100 % hors-ligne** — seules les tuiles de fond de carte nécessitent une connexion."))
                        .padding(.top, 4)
                }
            }
            .navigationTitle(tr("Librairies & licences"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Fermer")) { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private func row(_ lib: LibraryInfo) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(lib.name)
                    .font(.headline)
                if let v = lib.version {
                    Text("v\(v)")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
                Spacer()
                availabilityBadge(lib.availability)
            }

            Text(lib.role)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Label(lib.license, systemImage: "checkmark.seal")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let url = lib.url {
                    Link(destination: url) {
                        Label(tr("Site"), systemImage: "arrow.up.right.square")
                            .font(.caption)
                    }
                    .tint(orange)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func availabilityBadge(_ a: LibraryInfo.Availability) -> some View {
        Label(a.label, systemImage: a.icon)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(badgeColor(a).opacity(0.15), in: Capsule())
            .foregroundStyle(badgeColor(a))
    }

    private func badgeColor(_ a: LibraryInfo.Availability) -> Color {
        switch a {
        case .offline: return .green
        case .network: return orange
        case .system:  return .secondary
        }
    }
}

/// Sur Mac, le texte de l'accueil suit la taille choisie ; ailleurs, celle du système.
private struct TexteAccueil: ViewModifier {
    let taille: Double

    func body(content: Content) -> some View {
        if TailleAccueil.surMac {
            content.dynamicTypeSize(TailleAccueil.texte(taille))
        } else {
            content
        }
    }
}

/// L'analyse du coffre lancée par un assistant (1.6) : sa progression et son arrêt, sur l'accueil.
private struct BandeauAnalyseAssistant: View {
    @ObservedObject private var analyse = AnalyseCoffre.partage
    @ObservedObject private var loc = Localization.shared
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    var body: some View {
        if let t = analyse.travail, t.etat == .enCours, t.origine == .assistant {
            HStack(spacing: 12) {
                ProgressView(value: Double(t.fait), total: Double(max(t.total, 1)))
                    .frame(maxWidth: 120)
                    .tint(orange)
                Text(tr("Analyse lancée par un assistant") + " · " + tr("Lecture des documents… %d sur %d", t.fait, t.total))
                    .font(.footnote)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button(tr("Arrêter l’analyse")) { analyse.arreter() }
                    .font(.footnote.weight(.semibold))
                    .tint(orange)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.bar)
        }
    }
}

/// 1.7 : « Nouveau document », le même menu partout — l'accueil, et le lecteur (Patrick, 8/12/2026,
/// sur le Duo replié : « Je ne vois pas comment créer un nouveau fichier »). Dans le coffre (au mois
/// en cours) ou ailleurs, un dossier choisi dans Fichiers ; sans coffre, droit à Fichiers. Relié au
/// coffre du Mac (client), « Dans le coffre » le fait créer par le Mac.
struct ElementsNouveauDocument: View {
    @ObservedObject var store: DocumentStore
    var body: some View {
        Menu {
            ContenuNouveauDocument(store: store)
        } label: {
            Label(tr("Nouveau document"), systemImage: "plus")
        }
    }
}

/// 1.7 : partir d'un modèle (TACHES-1.7.md point 2 ; Patrick, 8/12/2026 : « Les modèles »). Le
/// document vide, les cinq modèles livrés, puis ceux du dossier « Modèles » du coffre. Un toucher crée
/// le document dans le coffre (au mois en cours) ; « Ailleurs (Fichiers) » propose la même liste
/// pour un dossier choisi dans Fichiers. Sans coffre, la liste mène droit à Fichiers. Relié au coffre
/// du Mac (client), le Mac crée le document ; les modèles du coffre n'y sont pas proposés (leur
/// fichier est sur le Mac).
struct ContenuNouveauDocument: View {
    @ObservedObject var store: DocumentStore
    @ObservedObject private var vault: VaultStore

    init(store: DocumentStore) {
        self.store = store
        self._vault = ObservedObject(wrappedValue: store.vault)
    }

    private var avecCoffre: Bool { vault.folderName != nil || ModeCoffre.courant == .client }

    private var modelesDuCoffre: [ModeleDocument] {
        // Client d'un Mac (build 266) : les modèles du coffre du Mac.
        ModeCoffre.courant == .client ? ModeleDocument.duMac(Array(RechercheCoffre.partage.documents.keys))
                                      : ModeleDocument.duCoffre(vault.reports)
    }

    private func ailleurs(_ m: ModeleDocument) {
        store.modeleAilleurs = m
        NotificationCenter.default.post(name: .okiaNouveauAilleurs, object: store)
    }

    /// 1.7 : les modèles font partie de l'option Analytic (Patrick, 8/12/2026 : « Écriture par ia
    /// et modèle dans option ») ; le document vide reste à tous. Sans l'option, sa vitrine, puis le
    /// document se crée dès l'achat.
    private func choisir(_ m: ModeleDocument, _ action: @escaping (ModeleDocument) -> Void) {
        if case .vide = m.sorte { action(m) } else { store.avecOption { action(m) } }
    }

    /// Le dossier des modèles, tel que « Fichiers du coffre » le nomme : celui du premier modèle.
    private func dossierDesModeles(_ miens: [ModeleDocument]) -> String? {
        guard case .coffre(let chemin)? = miens.first?.sorte else { return nil }
        return (chemin.trimmingCharacters(in: CharacterSet(charactersIn: "/")) as NSString).deletingLastPathComponent
    }

    /// `avecDossier` : la section dit aussi où sont les modèles — le dossier à montrer, ou, sans
    /// modèle encore, comment en faire un (Patrick, 13/12/2026 : « Je ne vois pas où sont les
    /// fichiers de modèle depuis l'app »). Une seule fois dans le menu, pas dans « Ailleurs ».
    @ViewBuilder private func liste(_ action: @escaping (ModeleDocument) -> Void, avecDossier: Bool = false) -> some View {
        ForEach(ModeleDocument.livres) { m in
            Button { choisir(m, action) } label: { Label(m.nom, systemImage: m.icone) }
        }
        let miens = modelesDuCoffre
        if !miens.isEmpty || avecDossier {
            Section(tr("Mes modèles")) {
                ForEach(miens) { m in
                    Button { choisir(m, action) } label: { Label(m.nom, systemImage: m.icone) }
                }
                if avecDossier {
                    if let d = dossierDesModeles(miens) {
                        Button {
                            NotificationCenter.default.post(name: .okiaFichiersCoffre, object: store, userInfo: ["dossier": d])
                        } label: {
                            Label(tr("Montrer le dossier Modèles"), systemImage: "folder.badge.gearshape")
                        }
                    } else {
                        // Un titre et un sous-titre : la forme qu'un menu d'iOS dessine sur deux
                        // lignes (un `Label` à deux textes n'en montrait qu'un, vu au simulateur).
                        // Deux lignes courtes : un sous-titre plus long était coupé avant le nom du dossier.
                        Button {} label: {
                            Image(systemName: "info.circle")
                            Text(tr("Aucun modèle pour l’instant"))
                            Text(tr("Dans l’éditeur : Document › Enregistrer comme modèle"))
                        }
                        .disabled(true)
                        Button {} label: {
                            Image(systemName: "folder")
                            Text(RangementDocuments.dossierDuCoffre + "/" + tr("Modèles"))
                            Text(tr("Le dossier de vos modèles, dans le coffre"))
                        }
                        .disabled(true)
                    }
                }
            }
        }
    }

    var body: some View {
        if avecCoffre {
            Section(tr("Dans le coffre")) {
                liste({ store.nouveauDocument(modele: $0) }, avecDossier: true)
            }
            Menu {
                liste { ailleurs($0) }
            } label: {
                Label(tr("Ailleurs (Fichiers)…"), systemImage: "folder")
            }
        } else {
            Section(tr("Ailleurs (Fichiers)…")) {
                liste { ailleurs($0) }
            }
        }
    }
}

// MARK: La barre des menus du Mac et de l'iPad (`MenusMac`)
extension EmptyStateView {
    fileprivate var menusMac: MenusEcran { MenusEcran(presentation: AnyView(menuMacPresentation)) }

    /// Coffre ou Pensées, et la taille des cartes, comme celle des icônes du Finder (⌘− et ⌘+).
    @ViewBuilder private var menuMacPresentation: some View {
        Toggle(tr("Coffre"), isOn: Binding(get: { page == "coffre" }, set: { _ in page = "coffre" }))
        Toggle(tr("Pensées"), isOn: Binding(get: { page == "pensees" }, set: { _ in page = "pensees" }))
        // La taille des cartes, sur Mac seulement : l'iPad a la sienne dans le menu des réglages.
        if TailleAccueil.surMac {
        Divider()
        Button(tr("Réduire l’affichage")) {
            tailleDeLaPage.wrappedValue = TailleAccueil.voisin(de: tailleDeLaPage.wrappedValue, plus: false)
        }
        .keyboardShortcut("-", modifiers: .command)
        .disabled(tailleDeLaPage.wrappedValue <= TailleAccueil.crans.first!)
        Button(tr("Agrandir l’affichage")) {
            tailleDeLaPage.wrappedValue = TailleAccueil.voisin(de: tailleDeLaPage.wrappedValue, plus: true)
        }
        .keyboardShortcut("+", modifiers: .command)
        .disabled(tailleDeLaPage.wrappedValue >= TailleAccueil.crans.last!)
        }
    }
}
