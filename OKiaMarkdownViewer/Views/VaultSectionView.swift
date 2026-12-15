import SwiftUI

/// Home-screen section listing the Markdown reports found in the watched vault folder.
struct VaultSectionView: View {
    @ObservedObject var vault: VaultStore
    /// Les documents déjà dans le bandeau « Repris récemment » aujourd'hui (chemins) : pas en double.
    var dejaRepris: Set<String> = []
    var onPick: () -> Void
    var onOpen: (VaultReport) -> Void
    /// Demande la suppression d'un rapport (l'accueil confirme).
    var onDelete: (VaultReport) -> Void = { _ in }
    /// 1.6 : « Envoyer à un assistant », le choix dans tout le coffre. La feuille vit à la racine
    /// de l'accueil : posée sur cette section, dans une pile paresseuse, elle se fermait d'elle-même
    /// quand la liste se recalculait.
    var onEnvoyer: (DemandeDossier) -> Void = { _ in }
    /// 1.7 : « Dupliquer pour modifier » — une copie à côté, ouverte dans l'éditeur.
    var onDupliquer: ((VaultReport) -> Void)? = nil

    @State private var showSettings = false
    @State private var patternDraft = ""
    @ObservedObject private var loc = Localization.shared
    @ObservedObject private var achat = AchatAnalytic.partage
    @AppStorage(RangementDocuments.cleDansCoffre) private var importsDansCoffre = true
    /// 1.6 : le coffre expliqué aux assistants (AGENTS.md et un index), coupé par défaut.
    @AppStorage(CoffreExplique.cleReglage) private var coffreExplique = false
    /// 1.6 : quand l'analyse du coffre se met à jour (option Analytic).
    @AppStorage(ModeAnalyse.cle) private var modeAnalyse = ModeAnalyse.manuelle.rawValue
    /// Le coffre choisi sur un autre appareil (1.5).
    @ObservedObject private var partage = CoffrePartage.partage
    @ObservedObject private var lectures = LecturesCoffre.partage
    /// 1.7 : la date de chaque document, lue dans son en-tête (`RechercheCoffre.dateDuDocument`).
    @ObservedObject private var recherche = RechercheCoffre.partage
    @EnvironmentObject private var store: DocumentStore
    @State private var erreurICloud = false
    @Environment(\.accueilEnGrille) private var enGrille
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var ouvrirURL
    @Environment(\.horizontalSizeClass) private var classeH

    /// L'app Fichiers (iPhone, iPad).
    static let appFichiers = URL(string: "shareddocuments://")!

    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    /// Le coffre, en sections de la liste d'accueil : l'en-tête porte ses réglages, puis une
    /// section par tranche de dates.
    var body: some View {
        Section {
            if let e = partage.suggestion(coffreIci: vault.hasFolder ? vault.folderName : nil, dansICloud: vault.dansICloud) {
                suggestion(e)
            }
            if !vault.hasFolder {
                // Deux places pour le coffre (Patrick, 12/11/2026 : « on laisse ainsi le choix :
                // mettre le coffre dans icloud ou mettre le coffre dans un partage réseau »).
                VStack(alignment: .leading, spacing: 10) {
                    Button { mettreDansICloud() } label: {
                        Label(tr("Mettre le coffre dans iCloud Drive"), systemImage: "icloud")
                    }
                    Button(action: onPick) {
                        Label(tr("Choisir un dossier (partage réseau, disque)…"), systemImage: "folder.badge.gearshape")
                    }
                    Text(tr("Dans iCloud Drive, tous vos appareils retrouvent le coffre d’eux-mêmes. Un dossier partagé se choisit une fois sur chaque appareil."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                // Deux boutons dans une ligne de liste : sans bordure, chacun le sien.
                .buttonStyle(.borderless)
                .tint(orange)
                .ligneAccueil()
            } else if vault.injoignable {
                // Le plus souvent un dossier partagé d'un autre Mac, déconnecté (Patrick, 11/11/2026).
                VStack(alignment: .leading, spacing: 8) {
                    Text(tr("Le dossier du coffre ne répond pas. S’il est partagé par un autre ordinateur, vérifiez que celui-ci est allumé et que le partage est connecté, puis rechargez le coffre (↻)."))
                        .foregroundStyle(.secondary)
                    // Le repli (Patrick, 17/11/2026 : « Ajouter le repli ») : sur iPhone et iPad,
                    // c'est Fichiers qui tient la connexion au serveur, et ↻ peut ne pas suffire à
                    // la rétablir. Un toucher sur le serveur, dans Fichiers, la rétablit ; au retour
                    // dans md Viewer, le coffre est relu de lui-même.
                    HStack(spacing: 16) {
                        Button { Task { await vault.rafraichirEnArrierePlan(forcee: true) } } label: {
                            Label(tr("Reconnecter"), systemImage: "arrow.clockwise")
                        }
                        .disabled(vault.enLecture)
                        #if !targetEnvironment(macCatalyst)
                        Button { ouvrirURL(VaultSectionView.appFichiers) } label: {
                            Label(tr("Ouvrir Fichiers"), systemImage: "folder")
                        }
                        #endif
                    }
                    .buttonStyle(.borderless)
                    #if !targetEnvironment(macCatalyst)
                    Text(tr("Dans Fichiers, touchez le serveur pour le reconnecter, puis revenez ici."))
                        .foregroundStyle(.secondary)
                    #endif
                }
                .font(.footnote)
                .tint(orange)
                .ligneAccueil()
            } else if vault.reports.isEmpty && vault.enLecture {
                // Un partage lointain met du temps à répondre : on le dit, plutôt qu'un coffre vide.
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(tr("Lecture du coffre…"))
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .ligneAccueil()
            } else if vault.reports.isEmpty {
                Text(tr("Aucun fichier Markdown dans « %@ », ni dans ses dossiers « %@ ».",
                        vault.folderName ?? "", vault.pattern))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .ligneAccueil()
            } else if vault.tronque {
                // Un dossier partagé immense : la lecture s'est arrêtée à une borne.
                Text(tr("Le coffre est grand : la lecture s’est arrêtée à %d fichiers. Le motif des réglages vise les bons dossiers.",
                        vault.reports.count))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .ligneAccueil()
            }
        } header: {
            HStack(spacing: 12) {
                if vault.hasFolder {
                    BoutonDossier { [vault] in await vault.resolveFolder() }
                        .padding(.trailing, -4)
                }
                // « Coffre », et le nom du dossier sur la ligne du dessous, en plus petit (Patrick,
                // 13/11/2026 : « place le sur la ligne du dessous ») : un long nom ne se coupe plus
                // sur la même ligne que les boutons.
                VStack(alignment: .leading, spacing: 1) {
                    // 1.7 : un vrai titre, sous le bandeau « Repris récemment ».
                    Label(tr("Coffre"), systemImage: "archivebox")
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if let nom = vault.folderName, !nom.isEmpty {
                        Text(nom)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .layoutPriority(1)
                Spacer()
                if vault.hasFolder {
                    // Relire le coffre sans attendre la relecture suivante (Patrick, 12/11/2026) :
                    // un partage lointain n'est relu que toutes les 60 s, et un partage déconnecté
                    // ne se remonte qu'ici. Pendant une lecture, la roue tourne à sa place.
                    if vault.enLecture {
                        ProgressView()
                            .controlSize(.small)
                            .accessibilityLabel(tr("Lecture du coffre…"))
                    } else {
                        Button { Task { await vault.rafraichirEnArrierePlan(forcee: true) } } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .accessibilityLabel(tr("Recharger le coffre"))
                        .help(tr("Recharger le coffre"))
                    }
                }
                if vault.hasFolder, vault.reports.contains(where: \.downloaded) {
                    Button { envoyer(nil) } label: { Image(systemName: "paperplane") }
                        .accessibilityLabel(tr("Envoyer à un assistant"))
                        .help(tr("Envoyer à un assistant"))
                }
                Button { patternDraft = vault.pattern; showSettings = true } label: {
                    Image(systemName: "slider.horizontal.3")
                }
                .accessibilityLabel(tr("Réglages du coffre"))
                .popover(isPresented: $showSettings) {
                    // Sur un écran étroit (iPhone, Duo plié), une feuille qui défile : en popover,
                    // les 320 points du contenu dépassaient l'écran et le texte était coupé des deux
                    // côtés, sans pouvoir défiler (Patrick, Duo, 26/11/2026).
                    if classeH == .compact {
                        ScrollView {
                            settingsControls.frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .presentationDetents([.medium, .large])
                        .presentationDragIndicator(.visible)
                        .presentationCompactAdaptation(.sheet)
                    } else {
                        settingsControls
                            // Une largeur fixe : le popover s'ajuste à son contenu, et ses textes
                            // passent à la ligne au lieu d'être coupés.
                            .frame(width: 320)
                            .presentationCompactAdaptation(.popover)
                    }
                }
                Menu {
                    Button { mettreDansICloud() } label: {
                        Label(tr("Dans iCloud Drive"), systemImage: "icloud")
                    }
                    .disabled(vault.dansICloud)
                    Button(action: onPick) {
                        Label(tr("Un dossier (partage réseau, disque)…"), systemImage: "folder")
                    }
                } label: {
                    Text(vault.hasFolder ? tr("Changer") : tr("Choisir…")).fontWeight(.regular)
                }
                // Le titre a la priorité pour la place : sans ceci, « Changer » s'écrase en une
                // colonne d'une lettre (Patrick, 13/11/2026).
                .fixedSize()
            }
            .tint(orange)
            .textCase(nil)
            .enTeteAccueil()
        }
        // De retour au premier plan (depuis Fichiers, le plus souvent), un coffre qui ne répondait
        // pas est relu, en laissant le système remonter le partage : l'utilisateur n'a plus à
        // toucher ↻.
        .onChange(of: phase) { _, p in
            guard p == .active, vault.hasFolder, vault.injoignable else { return }
            Task { await vault.rafraichirEnArrierePlan(forcee: true) }
        }
        .alert(tr("iCloud Drive n’est pas disponible"), isPresented: $erreurICloud) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(tr("Vérifiez que vous êtes connecté à iCloud et qu’iCloud Drive est activé pour md Viewer."))
        }
        if vault.hasFolder {
            let groupes = self.groupes
            ForEach(groupes) { groupe in
                Section {
                    if enGrille {
                        GrilleCartes { ForEach(groupe.elements) { report in carte(report) } }
                    } else {
                        ForEach(groupe.elements) { report in ligne(report) }
                    }
                } header: {
                    Text(groupe.titre).foregroundStyle(.secondary).enTeteAccueil()
                } footer: {
                    // 1.7 : les autres documents, au-delà des quinze de l'accueil — « Fichiers du
                    // coffre », comme sur un appareil relié (Patrick, 8/12/2026 : « on ne peut plus
                    // ouvrir tous les fichiers du coffre »).
                    if groupe.id == groupes.last?.id, vault.reports.count > plafond {
                        Button {
                            NotificationCenter.default.post(name: .okiaFichiersCoffre, object: store)
                        } label: {
                            Label(tr("Tous les fichiers du coffre (%d)", vault.reports.count),
                                  systemImage: "list.bullet.rectangle")
                                .font(enGrille ? .footnote : nil)
                        }
                        .tint(orange)
                    }
                }
            }
        }
    }

    private func mettreDansICloud() {
        Task { if !(await vault.mettreDansICloud()) { erreurICloud = true } }
    }

    /// Le coffre d'un autre appareil : dans iCloud Drive, un toucher le prend ; ailleurs, on le
    /// nomme et l'on ouvre le sélecteur.
    @ViewBuilder private func suggestion(_ e: CoffrePartage.Emplacement) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if e.genre == .icloud {
                Label(tr("Sur votre %@, le coffre est dans iCloud Drive.", e.appareil), systemImage: "icloud")
            } else {
                Label(tr("Sur votre %@, le coffre est « %@ » (%@).", e.appareil, e.nom, e.lieu), systemImage: "folder")
            }
            HStack(spacing: 16) {
                if e.genre == .icloud {
                    Button(tr("Utiliser le même")) { mettreDansICloud() }
                } else {
                    Button(tr("Choisir ce dossier…"), action: onPick)
                }
                Button(tr("Ignorer")) { partage.ignorer(e) }
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
        }
        .font(.footnote)
        .tint(orange)
        .ligneAccueil()
    }

    /// Les rapports du coffre, découpés comme les récents. Le coffre montre les quinze
    /// derniers ; sans intitulé de date, rien ne distingue un rapport du matin d'un rapport
    /// de mai. 1.7 : par la date du document (son en-tête, son nom), pas celle du fichier, que
    /// l'app change en y écrivant des annotations (Patrick, 8/12/2026 : « les plus récents
    /// d'abord »).
    private var groupes: [GroupeDate<VaultReport>] {
        // 1.7 : les pensées ont leur page à l'accueil ; elles ne remplissent pas celle du coffre.
        let noms = PenseesStore.partage.noms
        let rapports = vault.reports.filter { r in
            !FichiersPensees.estPensee(r.id, noms: noms)
                && !(vault.cheminSansDisque(r).map(dejaRepris.contains) ?? false)
        }
        let dates = Dictionary(rapports.map { ($0.id, recherche.dateDuRapport($0)) }, uniquingKeysWith: { a, _ in a })
        let tries = rapports.sorted { (dates[$0.id] ?? $0.modified) > (dates[$1.id] ?? $1.modified) }
        return DecoupageParDate.grouper(Array(tries.prefix(plafond)), date: { dates[$0.id] ?? $0.modified })
    }

    private let plafond = 15

    private func dateDe(_ r: VaultReport) -> Date { recherche.dateDuRapport(r) }

    private func carte(_ report: VaultReport) -> some View {
        CarteDocument(nom: (report.name as NSString).deletingPathExtension,
                      mention: report.mentionDossier + DecoupageParDate.mention(pour: dateDe(report)),
                      nonLu: lectures.nonLu("coffre:" + report.id, modifie: report.modified),
                      resoudre: { await resoudre(report) },
                      action: { onOpen(report) }) {
            boutonEnvoyer(report)
            Button(role: .destructive) { onDelete(report) } label: { Label(tr("Supprimer"), systemImage: "trash") }
        }
    }

    /// Le fichier d'une carte et la racine dont il faut ouvrir l'accès, résolus hors du fil principal.
    private func resoudre(_ report: VaultReport) async -> (url: URL, portee: URL?)? {
        guard report.downloaded, let r = await vault.racinePourVignettes() else { return nil }
        return (report.url(dans: r), r)
    }

    private func ligne(_ report: VaultReport) -> some View {
        Button { onOpen(report) } label: {
            Label {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            if lectures.nonLu("coffre:" + report.id, modifie: report.modified) {
                                Circle().fill(orange).frame(width: 8, height: 8)
                                    .accessibilityLabel(tr("Non lu"))
                            }
                            Text(report.name)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                        }
                        Text(report.mentionDossier + DecoupageParDate.mention(pour: dateDe(report)))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    MarqueAnnoteeLigne(resoudre: { await resoudre(report) })
                }
            } icon: {
                Image(systemName: report.libere ? "arrow.down.doc" : "doc.text")
                    .foregroundStyle(orange)
            }
        }
        .tint(.primary)
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { onDelete(report) } label: { Label(tr("Supprimer"), systemImage: "trash") }
        }
        .contextMenu {
            boutonEnvoyer(report)
            Button(role: .destructive) { onDelete(report) } label: { Label(tr("Supprimer"), systemImage: "trash") }
        }
    }

    @ViewBuilder private func boutonEnvoyer(_ report: VaultReport) -> some View {
        if let onDupliquer, report.downloaded {
            Button { onDupliquer(report) } label: { Label(tr("Dupliquer pour modifier"), systemImage: "plus.square.on.square") }
        }
        if report.downloaded {
            Button { envoyer(report) } label: { Label(tr("Envoyer à un assistant"), systemImage: "paperplane") }
        }
        // 1.6 : le lien qui rouvre ce document (`LiensCoffre`).
        Button { UIPasteboard.general.string = LiensCoffre.lien(report) } label: {
            Label(tr("Copier le lien md Viewer"), systemImage: "link")
        }
    }

    /// Tout le coffre à cocher, filtrable ; depuis une carte, ce document coché d'avance.
    private func envoyer(_ report: VaultReport?) {
        let sources = DossierAssistant.sources(vault: vault)
        guard !sources.isEmpty else { return }
        let titre = (vault.folderName?.isEmpty == false ? vault.folderName! : tr("Coffre"))
        onEnvoyer(DemandeDossier(titre: titre, sources: sources,
                                          cochesDAvance: report.map { ["coffre:" + $0.id] } ?? [],
                                          filtrable: true))
    }

    private var settingsControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("Dossiers à inclure"))
                .font(.headline)
            Text(tr("Les fichiers à la racine du coffre sont toujours lus. Le motif choisit les sous-dossiers à lire, à tous leurs niveaux (jokers * et ? ; * : tous)."))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            TextField(VaultStore.defaultPattern, text: $patternDraft)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
                .onSubmit { apply() }
            HStack {
                Button(tr("Par défaut")) { patternDraft = VaultStore.defaultPattern }
                    .font(.caption)
                Spacer()
                Button(tr("Appliquer")) { apply() }
                    .buttonStyle(.borderedProminent)
            }
            // Les imports de l'option dans le coffre (1.5.1).
            if achat.acces {
                Divider()
                Toggle(isOn: $importsDansCoffre) {
                    Text(tr("Ranger les imports dans le coffre"))
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(tr("Les documents et les pages web importés vont dans le dossier « coffre md viewer » du coffre, rangés par année et par mois. Si le coffre n’est pas joignable, dans « Documents analysés »."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // L'analyse du coffre (option Analytic, 1.6) : manuelle, à l'ouverture, en continu.
            if achat.acces {
                Divider()
                Picker(selection: $modeAnalyse) {
                    ForEach(ModeAnalyse.allCases) { m in Text(m.libelle).tag(m.rawValue) }
                } label: {
                    Text(tr("Mise à jour de l’analyse")).font(.headline)
                }
                .pickerStyle(.menu)
                Text(tr("À l’ouverture : md Viewer analyse les documents nouveaux ou modifiés quand il s’ouvre. En continu : quelques minutes après chaque changement du coffre ; sur iPhone et iPad, seulement sur secteur."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // Pour tous (1.6) : le coffre lisible par Claude, Codex, Copilot ou Cursor.
            Divider()
            Toggle(isOn: $coffreExplique) {
                Text(tr("Expliquer le coffre aux assistants"))
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .onChange(of: coffreExplique) { _, actif in if actif { CoffreExplique.mettreAJour(vault) } }
            Text(tr("md Viewer écrit dans le coffre un fichier AGENTS.md et un index des documents (dossier caché .mdviewer). Ouvert dans Claude, Codex, Copilot ou Cursor, le coffre s’y comprend tout de suite. md Viewer n’envoie rien : c’est vous qui choisissez l’assistant."))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .tint(orange)
        .padding(16)
    }

    private func apply() {
        vault.setPattern(patternDraft)
        showSettings = false
    }
}
