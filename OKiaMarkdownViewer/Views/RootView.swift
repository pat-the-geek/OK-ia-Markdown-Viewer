import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct RootView: View {
    @EnvironmentObject private var store: DocumentStore
    @State private var showImporter = false
    /// Which kind of item the single importer is currently picking.
    /// SwiftUI does not reliably support two `.fileImporter`s on one view, so we
    /// drive both the file-open and the vault-folder pickers through one importer.
    @State private var importFolder = false
    /// Le même sélecteur, pour un document Word, PDF ou PowerPoint à importer (option Analytic).
    @State private var importOffice = false
    /// L'analyse de tout le coffre (option Analytic, 1.4).
    @State private var analyseCoffre = false
    /// 1.6 : l'entité d'un lien `mdviewer://entite/…`, à ouvrir dans l'analyse du coffre.
    @State private var entiteDuLien: String?
    /// La recherche dans tout le coffre (option Analytic, 1.4), et la requête qu'elle reçoit en
    /// s'ouvrant. Une feuille `item` : avec `isPresented`, la feuille gardait la requête d'avant.
    @State private var rechercheCoffre: DemandeRecherche?
    private struct DemandeRecherche: Identifiable {
        let id = UUID()
        let requete: String
        /// 1.6 : ouvrir sur « Interroger » (le troisième onglet).
        var interroger = false
        /// 1.7 : ouvrir sur « Annotations » (le quatrième).
        var annotations = false
    }
    /// Le dossier d'import surveillé (option Analytic, Mac) : son réglage, puis le choix du dossier.
    @State private var reglageSurveille = false
    @State private var choisirSurveille = false
    /// 1.7 : le même sélecteur de dossier, pour y créer un document (« Nouveau document » ailleurs).
    @State private var nouveauIci = false
    @ObservedObject private var surveille = DossierSurveille.partage
    /// La barre des menus du Mac et de l'iPad (`MenusMac`) : réglages, licences et nouvelle pensée, ouverts d'ici —
    /// l'accueil, désactivé sous un document, ne les présenterait pas par-dessus le lecteur.
    @State private var reglagesMac = false
    @State private var licencesMac = false
    @State private var penseeMac = false
    @ObservedObject private var achat = AchatAnalytic.partage

    /// UTTypes we accept in the in-app importer.
    static let importedTypes: [UTType] = {
        var types: [UTType] = [.plainText, .text]
        if let md = UTType("net.daringfireball.markdown") { types.insert(md, at: 0) }
        if let mdAlt = UTType(filenameExtension: "md") { types.append(mdAlt) }
        if let markdown = UTType(filenameExtension: "markdown") { types.append(markdown) }
        return types
    }()

    var body: some View {
        // L'accueil reste vivant sous le document, masqué et désactivé (ses raccourcis ⌘+ et ⌘−
        // compris) : reconstruit à chaque retour, toutes ses sections et ses cartes, il collait
        // (Patrick, 30/11/2026 : « Lorsque depuis un document je presse sur le bouton home : ça
        // colle »). Au retour, il relit le coffre et les documents analysés (`EmptyStateView`).
        let lecture = store.document != nil
        ZStack {
            EmptyStateView(
                recentsStore: store.recents,
                vault: store.vault,
                onOpen: { importFolder = false; importOffice = false; showImporter = true },
                onSample: { store.openSample() },
                onRecent: { store.openRecent($0) },
                onPickVault: { importFolder = true; importOffice = false; nouveauIci = false; showImporter = true },
                onOpenVault: { store.ouvrirRapportHorsFil($0) },
                onOpenAnalyse: { store.ouvrirHorsFil(url: $0) }
            )
            // 1.7 : « Nouveau document » ailleurs — le dossier où le créer. Ici, et pas avec les
            // autres : la chaîne du corps dépasse ce que le compilateur vérifie à temps.
            .onReceive(NotificationCenter.default.publisher(for: .okiaNouveauAilleurs)) { n in
                guard n.estPour(store) else { return }
                importFolder = true; importOffice = false; choisirSurveille = false; nouveauIci = true
                showImporter = true
            }
            .opacity(lecture ? 0 : 1)
            .allowsHitTesting(!lecture)
            .disabled(lecture)
            .accessibilityHidden(lecture)
            if let doc = store.document {
                ReaderView(document: doc,
                           onOpen: { importFolder = false; importOffice = false; showImporter = true },
                           onHome: { store.document = nil })
            }
        }
        // Un document en cours d'ouverture (lu hors du fil principal) : on le dit, au lieu d'une liste
        // qui semble coller (Patrick, 12/11/2026) — au centre de l'écran depuis le 19/12/2026.
        .overlay {
            if let nom = store.ouverture {
                IndicateurOuverture(nom: nom, progression: store.progressionPartage, retard: 0)
                    .transition(.opacity)
            }
        }
        // Un fichier reçu d'un partage (versions 2 et 3) : le panneau d'enregistrement du système,
        // Téléchargements d'abord sur Mac, le dossier md Viewer de l'appareil sur iPhone et iPad. La copie temporaire s'efface ensuite, quoi qu'il arrive.
        // ⚠️ Chaque feuille efface SA copie, et seulement quand le panneau a fini : à la fermeture,
        // SwiftUI remet `fichierRecu` à nil avant tout rappel (un effacement passé par le store ne
        // trouvait plus rien), et le panneau disparaît AVANT d'avoir écrit (un effacement à
        // `onDisappear` perdait le fichier). Pas de geste pour fermer : Annuler, ou Enregistrer.
        .sheet(isPresented: $reglagesMac) { SettingsView().fermerEnTirant() }
        .sheet(isPresented: $licencesMac) { AboutLibrariesView().fermerEnTirant() }
        .sheet(isPresented: $penseeMac) { EditeurPensee(existante: nil).environmentObject(store) }
        .focusedSceneValue(\.menusGlobaux, !BarreDesMenus.presente ? nil : MenusGlobaux(
            reglages: { reglagesMac = true }, licences: { licencesMac = true },
            exemple: { store.openSample() }, nouvellePensee: { penseeMac = true },
            nouveauDocument: AnyView(ContenuNouveauDocument(store: store))))
        .sheet(item: $store.fichierRecu) { recu in
            EnregistrerFichier(url: recu.url) { recu.effacer(); store.fichierRecu = nil }
                .ignoresSafeArea()
                .interactiveDismissDisabled()
        }
        // One importer for both modes — `importFolder` selects file vs. vault folder.
        .fileImporter(
            isPresented: $showImporter,
            // « Ouvrir un fichier » montre aussi les Word, PowerPoint et PDF : on les voyait grisés,
            // sans pouvoir les choisir (Patrick, 31/10/2026). Choisis là, ils s'importent.
            allowedContentTypes: importFolder ? [.folder] : importOffice ? ImportEnCours.types + [.folder]
                : RootView.importedTypes + ImportEnCours.types,
            // L'import (1.4) : plusieurs fichiers d'un coup, ou un dossier entier.
            allowsMultipleSelection: importOffice
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                if choisirSurveille { choisirSurveille = false; surveille.choisir(url) }
                else if nouveauIci { nouveauIci = false; store.nouveauDocument(dans: url, modele: store.modeleAilleurs) }
                else if importFolder {
                    // ⚠️ Le coffre choisi s'arrête ici. La condition `importFolder, !setFolder(url)`
                    // laissait un choix RÉUSSI glisser jusqu'à `store.open(url:)`, qui lisait le
                    // dossier comme un fichier : « Impossible de lire le fichier « md-viewers » »
                    // après chaque changement de coffre (Patrick, 26/11/2026).
                    if !store.vault.setFolder(url) {
                        store.errorMessage = tr("Ce dossier ne peut pas devenir le coffre : le système refuse d’en garder l’accès. Pour un dossier partagé, connectez le partage, puis choisissez-le de nouveau.")
                    }
                }
                else if importOffice { store.importerLot(urls) }
                else if ImportEnCours.estImportable(url) { store.handleIncoming(url) }   // l'import, avec l'option
                else { store.open(url: url) }
            case .failure(let error):
                store.errorMessage = error.localizedDescription
            }
        }
        .alert(tr("Erreur"),
               isPresented: Binding(
                get: { store.errorMessage != nil },
                set: { if !$0 { store.errorMessage = nil } })) {
            Button("OK", role: .cancel) { store.errorMessage = nil }
        } message: {
            Text(store.errorMessage ?? "")
        }
        // macOS: File ▸ Open (⌘O) menu command.
        .onReceive(NotificationCenter.default.publisher(for: .okiaOpenFile)) { n in
            guard n.estPour(store) else { return }
            importFolder = false
            importOffice = false
            showImporter = true
        }
        // Importer Word, PDF ou PowerPoint, réservé à l'option Analytic : Fichier ▸ Importer (⇧⌘I)
        // sur Mac, le menu « … » et l'accueil sur iPhone et iPad.
        .onReceive(NotificationCenter.default.publisher(for: .okiaImporter)) { n in
            guard n.estPour(store) else { return }
            store.avecOption {
                importFolder = false
                importOffice = true
                showImporter = true
            }
        }
        // Le dossier d'import surveillé : le choisir, ou arrêter.
        .onReceive(NotificationCenter.default.publisher(for: .okiaDossierSurveille)) { n in
            guard n.estPour(store) else { return }
            store.avecOption { reglageSurveille = true }
        }
        .confirmationDialog(surveille.nom.map { tr("Dossier surveillé : « %@ »", $0) } ?? tr("Aucun dossier surveillé"),
                            isPresented: $reglageSurveille, titleVisibility: .visible) {
            Button(surveille.nom == nil ? tr("Choisir un dossier…") : tr("Choisir un autre dossier…")) {
                importFolder = true; importOffice = false; nouveauIci = false; choisirSurveille = true; showImporter = true
            }
            if surveille.nom != nil {
                Button(tr("Arrêter la surveillance"), role: .destructive) { surveille.arreter() }
            }
        } message: {
            Text(tr("Chaque document qui arrive dans ce dossier (Word, PDF, PowerPoint, Excel, CSV, Pages, Keynote, Numbers) est importé et rangé, tant que md Viewer est ouvert. Ce qui s’y trouve déjà n’est pas importé."))
        }
        // Un rapport du coffre demandé par la fiche d'une entité. Dans son propre modificateur
        // (16/12/2026) : avec Xcode 27.3, la chaîne de cette vue dépassait de nouveau ce que le
        // compilateur vérifie en temps raisonnable.
        .modifier(BrancheOuvrirRapport(store: store))
        // L'analyse de tout le coffre (option Analytic).
        .onReceive(NotificationCenter.default.publisher(for: .okiaAnalyseCoffre)) { n in
            guard n.estPour(store) else { return }
            store.avecOption { analyseCoffre = true }
        }
        // La recherche dans tout le coffre (option Analytic).
        .onReceive(NotificationCenter.default.publisher(for: .okiaRechercheCoffre)) { note in
            guard note.estPour(store) else { return }
            let requete = note.userInfo?["requete"] as? String ?? ""
            let interroger = note.userInfo?["interroger"] as? Bool ?? false
            let annotations = note.userInfo?["annotations"] as? Bool ?? false
            store.avecOption {
                rechercheCoffre = DemandeRecherche(requete: requete, interroger: interroger, annotations: annotations)
            }
        }
        // Interroger le coffre sur l'appareil (option Analytic, 1.6) : dans son propre modificateur,
        // la chaîne de cette vue dépassait ce que le compilateur vérifie en temps raisonnable.
        .modifier(BrancheInterrogerCoffre(store: store))
        .modifier(BrancheFichiersCoffre(store: store))
        // Les modes « à l'ouverture » et « en continu » de l'analyse du coffre (1.6).
        .modifier(AnalyseAutomatique(store: store))
        .modifier(LienMacPropose())
        // Plein écran sur iPad et Mac, une page sur iPhone : les extraits ont besoin de largeur.
        .feuilleOuFenetreEntiere(item: $rechercheCoffre) { demande in
            RechercheCoffreView(ouvrir: { r in store.ouvrirTrouve(r.id, chercher: r.aChercher) },
                                requete: demande.requete, interroger: demande.interroger,
                                annotations: demande.annotations,
                                listeAnnotations: { entete in
                AnyView(ListeAnnotationsView(vault: store.vault, recents: store.recents, ouvrir: { lieu, annotation in
                    store.ouvrirHorsFil(nom: lieu.url.lastPathComponent, annotation: annotation) {
                        (lieu.url, lieu.portee)
                    }
                }, entete: entete))
            })
        }
        // Spotlight suit le coffre et l'option : un rapport arrivé, l'option achetée ou perdue.
        .onChange(of: store.vault.reports) { _, _ in RechercheCoffre.partage.indexerSpotlight() }
        .onChange(of: achat.acces) { _, _ in RechercheCoffre.partage.indexerSpotlight() }
        // Sur Mac, toute la fenêtre, par-dessus l'accueil (Patrick, 28/10/2026 : « de la même taille que
        // l'écran d'en dessous, et se superposer ») ; ailleurs, une page entière.
        .feuilleOuFenetreEntiere(isPresented: $analyseCoffre) {
            AnalyseCoffreView(vault: store.vault, ouvrir: { store.ouvrirTrouve($0) },
                              ouvrirPhrase: { store.ouvrirTrouve($0, chercher: $1) }, entiteInitiale: entiteDuLien)
        }
        // 1.7 : un lien mdviewer://coffre/… vers une pensée l'ouvre sur son papier.
        // 1.6 : un lien mdviewer://entite/… ouvre la fiche de l'entité dans l'analyse du coffre.
        .onChange(of: store.entiteDemandee) { _, cle in
            guard let cle else { return }
            store.entiteDemandee = nil
            entiteDuLien = cle
            store.avecOption { analyseCoffre = true }
        }
        // Le bilan d'un import par lot.
        .alert(tr("Import terminé"),
               isPresented: Binding(get: { store.bilanLot != nil }, set: { if !$0 { store.bilanLot = nil } })) {
            Button("OK", role: .cancel) { store.bilanLot = nil }
        } message: {
            Text(store.bilanLot ?? "")
        }
        .sheet(item: $store.importEnCours) { i in
            ImportView(import_: i, annuler: { store.annulerImport() })
                .interactiveDismissDisabled()
        }
        .sheet(isPresented: $store.vitrineImport, onDismiss: { store.repriseApresVitrine() }) {
            // Un bouton pour la refermer (Patrick, 27/10/2026, sur l'iPhone : « je ne peux pas
            // quitter ») : glisser vers le bas s'y confondait avec le défilement, et le Mac n'a pas
            // ce geste. La barre de navigation la décolle aussi du haut de l'écran.
            NavigationStack {
                ScrollView { OptionAnalyticView().padding(24) }
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(tr("Fermer")) { store.vitrineImport = false }
                                .tint(Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255))
                        }
                    }
            }
            // Dix apports depuis le 27/10 : la feuille de taille ordinaire coupait le bouton d'achat.
            .presentationSizing(.page)
            #if targetEnvironment(macCatalyst)
            .frame(minWidth: 460, minHeight: 680)
            #endif
        }
        .modifier(RepriseApresAchat(store: store, achat: achat))
        .modifier(ListeDesAnnotations(store: store))
        // macOS: auto-open new reports landing in the vault folder.
        .task {
            store.startVaultWatch()
            // Spotlight : ce qui a changé depuis le dernier lancement.
            await store.vault.rafraichirEnArrierePlan()
            RechercheCoffre.partage.indexerSpotlight()
            #if targetEnvironment(macCatalyst)
            // Le dossier d'import surveillé : ses nouveaux fichiers rejoignent la file d'import.
            surveille.demarrer { urls in if AchatAnalytic.partage.acces { store.importerLot(urls) } }
            #endif
        }
        .onChange(of: store.vault.folderName) { _, _ in store.startVaultWatch() }
        // Drag a .md from Finder onto the window to open it.
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            // Des Word, PDF, PowerPoint déposés — ou un dossier qui en contient — s'importent, à la
            // suite, avec l'option.
            let estDossier = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
            if estDossier || urls.contains(where: ImportEnCours.estImportable) {
                store.avecOption { store.importerLot(urls) }
                return true
            }
            store.open(url: url)
            return true
        }
        .onAppear(perform: configureMacWindow)
    }

    private func configureMacWindow() {
        #if targetEnvironment(macCatalyst)
        for scene in UIApplication.shared.connectedScenes {
            if let windowScene = scene as? UIWindowScene {
                windowScene.sizeRestrictions?.minimumSize = CGSize(width: 480, height: 600)
                windowScene.title = "md Viewer"
                #if DEBUG
                // Harnais de capture : fenêtre figée, pour une capture aux pixels près.
                // La valeur donne la taille en points, « 1660x1036 » — l'écran de capture
                // décide de ce qui tient, et un point ne vaut pas partout le même nombre de
                // pixels. Sans valeur lisible, on garde l'ancienne taille.
                if let demande = ProcessInfo.processInfo.environment["OKIA_SHOT_SIZE"] {
                    let parts = demande.split(separator: "x").compactMap { Double($0) }
                    let fixed = parts.count == 2 ? CGSize(width: parts[0], height: parts[1])
                                                 : CGSize(width: 1360, height: 860)
                    windowScene.sizeRestrictions?.minimumSize = fixed
                    windowScene.sizeRestrictions?.maximumSize = fixed
                }
                #endif
            }
        }
        #endif
    }
}

/// L'option achetée depuis la vitrine : elle se referme, et ce qui était demandé se fait une fois la
/// feuille partie (`DocumentStore.repriseApresVitrine`). À part : le corps de `RootView` dépassait ce
/// que le compilateur vérifie en un temps raisonnable.
private struct RepriseApresAchat: ViewModifier {
    @ObservedObject var store: DocumentStore
    @ObservedObject var achat: AchatAnalytic

    func body(content: Content) -> some View {
        content
            .onChange(of: achat.acces) { _, ouverte in
                guard ouverte, store.vitrineImport, store.actionApresAchat != nil else { return }
                store.vitrineImport = false
            }
    }
}

extension View {
    /// Les panneaux du coffre (analyse, recherche, Interroger, annotations) sur tout l'écran : sur
    /// Mac (l'app Mac comme l'app iPad sur Mac), toute la fenêtre ; sur iPad aussi depuis le
    /// 30/11/2026 (Patrick, captures d'« Interroger le coffre » et de l'analyse en feuille au
    /// milieu de l'écran : « Il faut ouvrir ces panels en plein écran »). Sur iPhone, la feuille
    /// couvre déjà l'écran et se ferme d'un glissé.
    static var panneauxEnPleinEcran: Bool {
        AchatAnalytic.surMac || ProcessInfo.processInfo.isiOSAppOnMac || UIDevice.current.userInterfaceIdiom == .pad
    }

    @ViewBuilder func feuilleOuFenetreEntiere<Contenu: View>(isPresented: Binding<Bool>,
                                                            @ViewBuilder contenu: @escaping () -> Contenu) -> some View {
        if Self.panneauxEnPleinEcran {
            fullScreenCover(isPresented: isPresented) { contenu().fermerEnTirant() }
        } else {
            sheet(isPresented: isPresented) { contenu().presentationSizing(.page).fermerEnTirant() }
        }
    }

    @ViewBuilder func feuilleOuFenetreEntiere<Element: Identifiable, Contenu: View>(item: Binding<Element?>,
                                                                                @ViewBuilder contenu: @escaping (Element) -> Contenu) -> some View {
        if Self.panneauxEnPleinEcran {
            fullScreenCover(item: item) { contenu($0).fermerEnTirant() }
        } else {
            sheet(item: item) { contenu($0).presentationSizing(.page).fermerEnTirant() }
        }
    }
}

/// « Ouverture en cours… » : un engrenage qui tourne au centre de l'écran (Patrick, 19/12/2026), le
/// temps que le document se lise (un partage réseau, un fichier iCloud encore dans le nuage, le Mac
/// du coffre) puis que sa page se dessine dans le lecteur. Il n'apparaît qu'après `retard` : un
/// document local s'ouvre avant, sans clignoter. `plafond` : il s'efface de lui-même passé ce délai,
/// pour ne jamais rester sur une page qui ne dirait pas qu'elle est prête.
struct IndicateurOuverture: View {
    var nom: String? = nil
    /// La part reçue d'un partage, quand le serveur annonce la taille.
    var progression: Double? = nil
    var retard: Double = 0.25
    var plafond: Double? = nil
    @State private var visible = false

    /// Le nom sans « .md », comme sur les cartes — mais seulement « .md » : « Partage d'ok-ia.ch »
    /// perdait son « .ch ».
    private var sansExtension: String? {
        guard let nom else { return nil }
        let ext = (nom as NSString).pathExtension.lowercased()
        return ["md", "markdown", "txt"].contains(ext) ? (nom as NSString).deletingPathExtension : nom
    }

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "gearshape")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.secondary)
                .symbolEffect(.rotate, options: .repeat(.continuous))
                .padding(.bottom, 2)
            Text(tr("Ouverture en cours…"))
                .font(.headline)
            if let n = sansExtension {
                Text(n)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            if let progression {
                HStack(spacing: 8) {
                    ProgressView(value: progression)
                    Text(progression, format: .percent.precision(.fractionLength(0)))
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .frame(width: 200)
            }
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 24)
        .frame(maxWidth: 320)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.15), radius: 14, y: 4)
        .padding(.horizontal, 24)
        .opacity(visible ? 1 : 0)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityHidden(!visible)
        .task {
            if retard > 0 { try? await Task.sleep(for: .seconds(retard)) }
            withAnimation(.easeOut(duration: 0.2)) { visible = true }
            if let plafond {
                try? await Task.sleep(for: .seconds(plafond))
                withAnimation(.easeOut(duration: 0.2)) { visible = false }
            }
        }
    }
}

/// La liste de toutes les annotations (option Analytic, 1.5.1) : la barre de l'accueil, Fichier ▸
/// Toutes les annotations sur Mac. Toucher une annotation ouvre son document, qui y défile.
private struct ListeDesAnnotations: ViewModifier {
    @ObservedObject var store: DocumentStore
    /// La liste ouverte, et si elle s'ouvre sur « Revoir » (1.6, le rappel du matin touché). Portée
    /// par la présentation elle-même : avec `sheet(isPresented:)` et un second état, la feuille se
    /// construisait avec l'ancienne valeur et restait sur la liste.
    private struct Ouverture: Identifiable {
        let id = UUID()
        let revoir: Bool
    }
    @State private var ouverture: Ouverture?

    func body(content: Content) -> some View {
        content
            // 1.7 : toutes les annotations, le quatrième onglet de la recherche du coffre.
            .onReceive(NotificationCenter.default.publisher(for: .okiaAnnotations)) { n in
                guard n.estPour(store) else { return }
                NotificationCenter.default.post(name: .okiaRechercheCoffre, object: store,
                                                userInfo: ["annotations": true])
            }
            .onReceive(NotificationCenter.default.publisher(for: .okiaRevision)) { n in
                guard n.estPour(store) else { return }
                store.avecOption { ouverture = Ouverture(revoir: true) }
            }
            // Plein écran sur iPad et Mac : les extraits ont besoin de largeur.
            .feuilleOuFenetreEntiere(item: $ouverture) { o in
                ListeAnnotationsView(vault: store.vault, recents: store.recents, ouvrir: { lieu, annotation in
                    store.ouvrirHorsFil(nom: lieu.url.lastPathComponent, annotation: annotation) {
                        (lieu.url, lieu.portee)
                    }
                }, revoir: o.revoir)
            }
    }
}

/// Le panneau « Enregistrer » du système pour un fichier reçu d'un partage : il le déplace là où
/// l'utilisateur le veut (Téléchargements d'abord sur Mac, le dossier md Viewer de l'appareil sur
/// iPhone et iPad). `fini` : enregistré ou annulé.
private struct EnregistrerFichier: UIViewControllerRepresentable {
    let url: URL
    let fini: () -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        // Déplacé, pas copié : jusqu'à 2 Go, on n'en fait pas deux exemplaires. Le panneau a fini
        // quand il rappelle ; le dossier temporaire s'efface alors.
        let p = UIDocumentPickerViewController(forExporting: [url], asCopy: false)
        p.directoryURL = FichierRecu.dossierPropose
        p.shouldShowFileExtensions = true
        p.delegate = context.coordinator
        return p
    }

    func updateUIViewController(_ p: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinateur { Coordinateur(fini: fini) }

    final class Coordinateur: NSObject, UIDocumentPickerDelegate {
        let fini: () -> Void
        init(fini: @escaping () -> Void) { self.fini = fini }
        func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { fini() }
        func documentPickerWasCancelled(_ c: UIDocumentPickerViewController) { fini() }
    }
}

/// « Interroger le coffre » (1.6) : la notification du menu du Mac (⌘⇧J) ouvre la recherche du
/// coffre sur son troisième onglet, « Interroger » (Patrick, 1/12/2026).
/// Un rapport du coffre demandé par la fiche d'une entité (sorti de la chaîne de `RootView`).
private struct BrancheOuvrirRapport: ViewModifier {
    let store: DocumentStore

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .okiaOuvrirRapport)) { note in
                guard note.estPour(store) else { return }
                guard let id = note.userInfo?["id"] as? String else { return }
                // Un document analysé (importé, fiche d'une page web) : il n'est pas dans le coffre.
                if id.hasPrefix("analyse:") { store.ouvrirTrouve(id); return }
                // La liste du coffre ne se charge qu'à l'accueil : ouvert directement sur un document,
                // elle est encore vide.
                if !store.vault.reports.contains(where: { $0.id == id }) { store.vault.refresh() }
                guard let r = store.vault.reports.first(where: { $0.id == id }) else { return }
                store.ouvrirRapportHorsFil(r)
            }
    }
}

private struct BrancheInterrogerCoffre: ViewModifier {
    let store: DocumentStore

    /// Harnais : OKIA_INTERROGER pose cette question au lancement (mesurer la recherche des passages).
    static var questionHarnais: String {
        #if DEBUG
        return ProcessInfo.processInfo.environment["OKIA_INTERROGER"] ?? ""
        #else
        return ""
        #endif
    }

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .okiaInterrogerCoffre)) { note in
                guard note.estPour(store) else { return }
                NotificationCenter.default.post(name: .okiaRechercheCoffre, object: store,
                                                userInfo: ["requete": Self.questionHarnais, "interroger": true])
            }
    }
}

/// « Fichiers du coffre » (1.6) : tous les documents, par dossier, à ouvrir ou à envoyer ensemble à
/// un assistant (Patrick, 1/12/2026). Pour tous : la liste du coffre n'est pas réservée à l'option.
private struct BrancheFichiersCoffre: ViewModifier {
    let store: DocumentStore
    /// 1.7 : une ouverture porte le dossier où s'ouvrir (`userInfo["dossier"]`), ou la racine. Par
    /// `item` : avec `isPresented` et un état à part, la feuille partait avec l'ancien dossier (vu
    /// au simulateur).
    struct Ouverture: Identifiable {
        let id = UUID()
        let dossier: String?
    }
    @State private var ouverture: Ouverture?

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .okiaFichiersCoffre)) { note in
                guard note.estPour(store) else { return }
                ouverture = Ouverture(dossier: note.userInfo?["dossier"] as? String)
            }
            .feuilleOuFenetreEntiere(item: $ouverture) { o in
                FichiersCoffreView(ouvrir: { id in store.ouvrirTrouve(id) }, dossierInitial: o.dossier)
            }
            // L'aide (1.7) se branche ici : un modificateur de plus dans la chaîne de RootView
            // dépassait ce que le compilateur du Mac vérifie en temps raisonnable.
            .modifier(BrancheAide(store: store))
            .modifier(BrancheNouveautes(store: store))
    }
}

/// 1.7 : l'aide de md Viewer (Réglages de l'accueil, menu Aide du Mac). Une feuille, pas le plein
/// écran : on y pose une question en gardant l'app derrière. Réservée à l'option Analytic
/// (Patrick, 13/12/2026 : « L'aide intégrée est possible uniquement avec l'option ») : sans elle,
/// la vitrine, puis l'aide après l'achat. La garde est ici, pour les deux chemins.
private struct BrancheAide: ViewModifier {
    let store: DocumentStore
    @State private var ouverte = false

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .okiaAide)) { note in
                guard note.estPour(store) else { return }
                store.avecOption { ouverte = true }
            }
            .sheet(isPresented: $ouverte) { AideView().fermerEnTirant() }
            #if DEBUG
            // Captures et essais : `OKIA_AIDE=1` ouvre l'aide au lancement.
            .onAppear { if ProcessInfo.processInfo.environment["OKIA_AIDE"] != nil { ouverte = true } }
            #endif
    }
}

/// 1.6 : le code QR d'un Mac fournisseur a été visé (`mdviewer://relier`) : se relier, avec
/// l'accord de l'utilisateur.
private struct LienMacPropose: ViewModifier {
    @ObservedObject private var client = ClientMac.partage

    func body(content: Content) -> some View {
        // La proposition passe au bouton (`presenting`) : SwiftUI efface la liaison avant d'exécuter
        // l'action, et « Se relier » ne trouvait plus rien.
        content.alert(tr("Se relier à %@ ?", client.propose?.lien.nomMac ?? "Mac"),
                      isPresented: Binding(get: { client.propose != nil }, set: { if !$0 { client.propose = nil } }),
                      presenting: client.propose) { p in
            Button(tr("Se relier")) { client.relier(p.lien, jeton: p.jeton) }
            Button(tr("Annuler"), role: .cancel) {}
        } message: { _ in
            Text(tr("Cet appareil devient client de ce Mac : il reçoit du Mac le coffre, ses vignettes et son analyse, et ne lit plus le coffre lui-même."))
        }
    }
}

/// L'analyse du coffre qui se met à jour seule (1.6, `ModeAnalyse`) : chaque nouvelle lecture de la
/// liste du coffre le dit à l'analyse, qui décide selon le réglage.
private struct AnalyseAutomatique: ViewModifier {
    let store: DocumentStore
    func body(content: Content) -> some View {
        content.onChange(of: store.vault.reports) { _, _ in
            AnalyseCoffre.partage.surChangementDuCoffre(store.vault)
            RechercheCoffre.partage.surChangementDuCoffre()
        }
        // Au lancement, la liste est déjà lue : les fichiers changés depuis la dernière fois se lisent
        // aussi, en arrière-plan. Le widget repart de cette liste (1.6), et se remet à jour quand
        // l'app passe en arrière-plan — c'est là qu'on regarde l'écran d'accueil.
        .onAppear {
            RechercheCoffre.partage.surChangementDuCoffre()
            WidgetCoffre.publier()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            WidgetCoffre.publier()
        }
    }
}

/// 1.7 : la pensée d'un lien `mdviewer://coffre/…`, sur son papier, par-dessus ce qui est ouvert.
struct PenseeDuLien: ViewModifier {
    @ObservedObject var store: DocumentStore

    func body(content: Content) -> some View {
        content.sheet(item: Binding(get: { store.penseeDemandee.map { EditionPensee(pensee: $0) } },
                                    set: { if $0 == nil { store.penseeDemandee = nil } })) { e in
            EditeurPensee(existante: e.pensee).environmentObject(store)
        }
    }
}
