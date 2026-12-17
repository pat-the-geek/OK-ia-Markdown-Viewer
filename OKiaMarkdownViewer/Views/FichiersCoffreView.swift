import SwiftUI

/// Un document dans le panneau « Fichiers du coffre ».
struct FichierCoffre: Identifiable, Hashable {
    /// `coffre:sous-dossier/nom` ou `analyse:…`, comme la recherche du coffre.
    let id: String
    let nom: String
    /// Son dossier depuis la racine du coffre (« » à la racine), ou `FichiersCoffreView.analyses`.
    let dossier: String
    let modifie: Date
    /// Libéré dans iCloud : il se télécharge à l'ouverture.
    var libere = false
    /// 1.7 : la date du document — son en-tête, son nom (`RechercheCoffre.dateDuDocument`) —,
    /// qui le range dans la liste ; `modifie` reste celle du fichier (lu, non lu).
    var date: Date? = nil
    var quand: Date { date ?? modifie }

    var titre: String { (nom as NSString).deletingPathExtension }
    /// L'identifiant que prennent les vignettes (`VignetteDocumentLigne`) : celui du rapport.
    var vignette: String { id.hasPrefix("coffre:") ? String(id.dropFirst("coffre:".count)) : id }
}

/// 1.6 — « Fichiers du coffre » (Patrick, 1/12/2026, capture de l'app Fichiers : « on devrait
/// ajouter un panel pour afficher tous les fichiers du coffre comme dans un format liste de
/// fichier ») : tous les documents du coffre, rangés par dossier.
///
/// - **iPad et Mac** : trois colonnes, comme Fichiers — les dossiers, les documents du dossier
///   choisi (groupés par date, ou par nom), l'aperçu du document touché.
/// - **iPhone et Duo plié** : une liste qui descend de dossier en dossier ; un document ouvre son
///   aperçu.
/// - **« Sélectionner »** : cocher des documents, de plusieurs dossiers, et les envoyer ensemble à
///   un assistant (« comment choisir plusieurs fichiers à envoyer à un agent ??? »).
///
/// Sur un appareil relié, la liste est celle du Mac (`RechercheCoffre.documents`, remplie par
/// `ClientMac`) : rien ne se lit sur le disque.
struct FichiersCoffreView: View {
    let ouvrir: (String) -> Void
    /// 1.7 : le dossier où s'ouvrir — « Montrer le dossier Modèles » de « Nouveau document »
    /// (Patrick, 13/12/2026 : « Je ne vois pas où sont les fichiers de modèle depuis l'app »).
    var dossierInitial: String? = nil

    static let racine = ""
    static let recents = "\u{1}recents"
    static let analyses = "\u{1}analyses"

    enum Tri: String { case date, nom }
    enum Etape: Hashable { case dossier(String), document(String) }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var classe
    @ObservedObject private var vault = VaultStore.partage
    @ObservedObject private var recherche = RechercheCoffre.partage
    @ObservedObject private var client = ClientMac.partage
    @ObservedObject private var loc = Localization.shared
    @ObservedObject private var lectures = LecturesCoffre.partage

    /// 1.7 : la taille des vignettes des lignes, gardée sur l'appareil (`TailleAccueil.cleListe`).
    @AppStorage(TailleAccueil.cleListe) private var tailleListe = 1.0
    @State private var fichiers: [FichierCoffre] = []
    @State private var parId: [String: FichierCoffre] = [:]
    /// Tous les dossiers du coffre, dans l'ordre de l'arbre.
    @State private var dossiers: [String] = []
    /// Les documents de chaque dossier, sous-dossiers compris.
    @State private var comptes: [String: Int] = [:]
    @State private var dossier = FichiersCoffreView.racine
    @State private var choisi: String?
    @State private var chemin: [Etape] = []
    @State private var selection = false
    /// Le coffre en cours de rechargement (le bouton ↻ de la barre).
    @State private var recharge = false
    @State private var coches: Set<String> = []
    @State private var filtre = ""
    @AppStorage("okia.fichiersCoffre.tri") private var tri: Tri = .date
    /// Les non lus seulement (1.6, `LecturesCoffre`), dans tous les dossiers.
    @AppStorage("okia.fichiersCoffre.nonLus") private var nonLusSeulement = false
    @State private var dossierAssistant: DemandeDossier?
    @State private var rienAEnvoyer = false
    /// Exporter : des copies des fichiers choisis, par la feuille de partage (un dossier sur Mac).
    @State private var export: ExportFichiers?
    @State private var exportEnCours = false
    /// Supprimer : les documents à confirmer, puis ceux déjà retirés (la liste du coffre suit).
    @State private var aSupprimer: [FichierCoffre] = []
    @State private var supprimes: Set<String> = []
    @State private var echecSuppression: String?
    @State private var dossierInitialPose = false

    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)
    private var enColonnes: Bool { classe == .regular }

    var body: some View {
        Group {
            if enColonnes { colonnes } else { pile }
        }
        .tint(orange)
        .onAppear {
            reconstruire()
            poserDossierInitial()
        }
        .onChange(of: vault.reports) { _, _ in reconstruire() }
        .onChange(of: recherche.documents.count) { _, _ in reconstruire() }
        // 1.7 : les dates lues dans les en-têtes, à la fin d'une lecture du coffre.
        .onChange(of: recherche.etat == .pret) { _, _ in reconstruire() }
        .onChange(of: selection) { _, oui in if !oui { coches = [] } }
        .sheet(item: $dossierAssistant) { d in EnvoyerAssistantView(demande: d) }
        .alert(tr("Rien à envoyer"), isPresented: $rienAEnvoyer) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(tr("Ces documents sont dans iCloud ou dans un dossier à l’abri des assistants."))
        }
        .sheet(item: $export) { e in
            ShareSheet(items: e.urls, enregistrer: true) { export = nil }
        }
        .confirmationDialog(aSupprimer.count == 1 ? tr("Supprimer « %@ » ?", aSupprimer[0].titre)
                                                  : tr("Supprimer %d documents ?", aSupprimer.count),
                            isPresented: Binding(get: { !aSupprimer.isEmpty }, set: { if !$0 { aSupprimer = [] } }),
                            titleVisibility: .visible) {
            Button(tr("Supprimer"), role: .destructive) {
                let liste = aSupprimer
                Task { await supprimer(liste) }
            }
            Button(tr("Annuler"), role: .cancel) {}
        } message: {
            if ModeCoffre.courant == .client {
                Text(tr("Les fichiers vont à la Corbeille de « %@ », d’où vous pouvez les reprendre.", client.lien?.nomMac ?? "Mac"))
            } else {
                Text(tr("Les fichiers sont retirés du coffre, sur tous vos appareils. Sur Mac, ils vont à la corbeille."))
            }
        }
        .alert(tr("Suppression impossible"), isPresented: Binding(get: { echecSuppression != nil },
                                                                  set: { if !$0 { echecSuppression = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(echecSuppression ?? "")
        }
    }

    struct ExportFichiers: Identifiable {
        let id = UUID()
        let urls: [URL]
    }

    /// 1.7 : un appareil relié supprime aussi, vers la Corbeille du Mac (Patrick, 12/12/2026) —
    /// sauf si le Mac garde son coffre en lecture seule.
    private var peutSupprimer: Bool {
        ModeCoffre.courant != .client || (client.lien != nil && !UserDefaults.standard.bool(forKey: ClientMac.cleMacLectureSeule))
    }

    // MARK: - Les deux mises en page

    private var colonnes: some View {
        NavigationStack {
            HStack(spacing: 0) {
                barreLaterale.frame(width: 250)
                Divider()
                liste(dossier).frame(maxWidth: .infinity)
                Divider()
                colonneApercu.frame(width: 320)
            }
            #if targetEnvironment(macCatalyst)
            // macOS 27.3 : le flou que le système pose sous la barre dès que la liste défile
            // (ScrollEdgeEffectView) se rendait sur toute la liste, pas seulement sous la barre —
            // des lignes floues et assombries (Patrick, 17/12/2026, iMac et MacBook Air). Retiré ici.
            .scrollEdgeEffectHidden(true, for: .all)
            #endif
            .navigationTitle(filtre.isEmpty ? nomDossier(dossier) : tr("Fichiers du coffre"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { barre(fermer: true) }
            .searchable(text: $filtre, placement: .toolbar, prompt: tr("Rechercher"))
            .safeAreaInset(edge: .bottom) { barreSelectionSiBesoin }
        }
        #if targetEnvironment(macCatalyst)
        .frame(minWidth: 900, minHeight: 560)
        #endif
    }

    private var pile: some View {
        NavigationStack(path: $chemin) {
            page(Self.racine, titre: tr("Fichiers du coffre"), fermer: true)
                .navigationDestination(for: Etape.self) { e in destination(e) }
        }
    }

    private func page(_ cle: String, titre: String, fermer: Bool) -> some View {
        liste(cle)
            .navigationTitle(titre)
            .toolbar { barre(fermer: fermer) }
            .searchable(text: $filtre, prompt: tr("Rechercher"))
            .safeAreaInset(edge: .bottom) { barreSelectionSiBesoin }
    }

    @ViewBuilder private func destination(_ e: Etape) -> some View {
        switch e {
        case .dossier(let cle):
            page(cle, titre: nomDossier(cle), fermer: false)
        case .document(let id):
            if let f = parId[id] {
                ApercuFichierCoffre(fichier: f, dossier: nomDossier(f.dossier),
                                    ouvrir: { ouvrirDocument(id) }, envoyer: { envoyer([id]) })
                    .navigationTitle(f.titre)
                    .navigationBarTitleDisplayMode(.inline)
            }
        }
    }

    @ToolbarContentBuilder private func barre(fermer: Bool) -> some ToolbarContent {
        if fermer {
            ToolbarItem(placement: .topBarLeading) { Button(tr("Fermer")) { dismiss() } }
        }
        // Recharger le coffre (Patrick, 15/12/2026 : « une option à droite pour rafraîchir le coffre
        // sur le client et aussi sur le serveur d'abord ») : sur un appareil relié, le Mac relit son
        // coffre sur le disque, puis l'appareil reprend ce qui a changé ; sinon, le coffre de
        // l'appareil est relu. L'icône tourne jusqu'à la fin.
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                guard !recharge else { return }
                recharge = true
                Task {
                    if ModeCoffre.courant == .client { await ClientMac.partage.synchroniser(forcee: true) }
                    else if vault.hasFolder { await vault.rafraichirEnArrierePlan(forcee: true) }
                    reconstruire()
                    recharge = false
                }
            } label: {
                // Toujours la même icône, qui tourne pendant le rechargement : passer d'une roue à
                // l'icône reconstruisait la barre, et refermait le menu de tri ouvert entre-temps
                // (Patrick, 15/12/2026, vidéo du Duo relié à l'iMac, où la relecture dure).
                Image(systemName: "arrow.clockwise")
                    .symbolEffect(.rotate, options: .repeat(.continuous), isActive: recharge)
            }
            .accessibilityLabel(ModeCoffre.courant == .client ? tr("Recharger le coffre du Mac") : tr("Recharger le coffre"))
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { nonLusSeulement.toggle() } label: {
                Image(systemName: nonLusSeulement ? "line.3.horizontal.decrease.circle.fill"
                                                  : "line.3.horizontal.decrease.circle")
            }
            .accessibilityLabel(tr("Non lus seulement"))
            .accessibilityAddTraits(nonLusSeulement ? .isSelected : [])
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Picker(tr("Trier par"), selection: $tri) {
                    Label(tr("Date"), systemImage: "calendar").tag(Tri.date)
                    Label(tr("Nom"), systemImage: "textformat").tag(Tri.nom)
                }
                Toggle(isOn: $nonLusSeulement) {
                    Label(tr("Non lus seulement"), systemImage: "circle.fill")
                }
                Button {
                    lectures.marquer(documents(dans: dossierCourant).map(\.id), lu: true)
                } label: {
                    Label(tr("Tout marquer comme lu"), systemImage: "checkmark.circle")
                }
                .disabled(!documents(dans: dossierCourant).contains { lectures.nonLu($0.id, modifie: $0.modifie) })
                ReglageTailleVignettes(taille: $tailleListe, crans: TailleAccueil.cransListe)
            } label: {
                Image(systemName: "arrow.up.arrow.down")
            }
            .accessibilityLabel(tr("Trier par"))
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button(selection ? tr("OK") : tr("Sélectionner")) { selection.toggle() }
        }
    }

    // MARK: - Les dossiers

    private var barreLaterale: some View {
        List {
            Section {
                ligneLaterale(Self.recents)
                ligneLaterale(Self.racine)
                ForEach(dossiers, id: \.self) { ligneLaterale($0) }
                if (comptes[Self.analyses] ?? 0) > 0 { ligneLaterale(Self.analyses) }
            }
        }
        .listStyle(.sidebar)
    }

    private func ligneLaterale(_ cle: String) -> some View {
        Button {
            dossier = cle
            choisi = nil
            filtre = ""
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icone(cle)).foregroundStyle(orange).frame(width: 22)
                Text(nomDossier(cle)).lineLimit(1)
                Spacer(minLength: 4)
                Text("\(nonLusSeulement ? nonLus(dans: cle) : comptes[cle] ?? 0)")
                    .font(.caption.monospacedDigit()).foregroundStyle(nonLusSeulement ? orange : .secondary)
            }
            .padding(.leading, CGFloat(profondeur(cle)) * 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(dossier == cle ? orange.opacity(0.2) : nil)
        .accessibilityAddTraits(dossier == cle ? .isSelected : [])
    }

    // MARK: - Les documents d'un dossier

    private func liste(_ cle: String) -> some View {
        let docs = documents(dans: cle)
        let sous = filtre.isEmpty && !nonLusSeulement ? sousDossiers(de: cle) : []
        let lieu = cle == Self.recents || !filtre.isEmpty || nonLusSeulement
        return List {
            // 1.7 : le filtre reste d'une ouverture à l'autre — il le dit, et se lève d'un toucher
            // (Patrick, 8/12/2026 : « on ne peut plus ouvrir tous les fichiers du coffre »).
            if nonLusSeulement && filtre.isEmpty {
                Section {
                    HStack(spacing: 10) {
                        Image(systemName: "line.3.horizontal.decrease.circle.fill").foregroundStyle(orange)
                        Text(tr("Seuls les documents non lus sont affichés."))
                            .font(.footnote).foregroundStyle(.secondary)
                        Spacer(minLength: 4)
                        Button(tr("Tout afficher")) { nonLusSeulement = false }
                            .font(.footnote.weight(.semibold))
                            .buttonStyle(.borderless)
                    }
                }
            }
            if !sous.isEmpty {
                Section { ForEach(sous, id: \.self) { ligneDossier($0) } }
            }
            if docs.isEmpty {
                if sous.isEmpty {
                    Text(!filtre.isEmpty ? tr("Aucun résultat")
                         : nonLusSeulement ? tr("Aucun document non lu") : tr("Ce dossier est vide."))
                        .foregroundStyle(.secondary)
                }
            } else if tri == .date {
                ForEach(DecoupageParDate.grouper(docs, date: \.quand)) { g in
                    Section(g.titre) { ForEach(g.elements) { ligneDocument($0, lieu: lieu) } }
                }
            } else {
                Section { ForEach(docs) { ligneDocument($0, lieu: lieu) } }
            }
        }
        .modifier(StyleListe(colonnes: enColonnes))
        .simultaneousGesture(TailleAccueil.pincement($tailleListe, crans: TailleAccueil.cransListe))
    }

    /// Sans cadre dans la colonne du milieu ; en cartes sur la pile.
    private struct StyleListe: ViewModifier {
        let colonnes: Bool
        func body(content: Content) -> some View {
            if colonnes { content.listStyle(.plain) } else { content.listStyle(.insetGrouped) }
        }
    }

    @ViewBuilder private func ligneDossier(_ cle: String) -> some View {
        let contenu = HStack(spacing: 12) {
            Image(systemName: icone(cle)).font(.title2).foregroundStyle(orange).frame(width: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(nomDossier(cle)).foregroundStyle(.primary).lineLimit(1)
                Text(compte(comptes[cle] ?? 0)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        if enColonnes {
            Button {
                dossier = cle
                choisi = nil
            } label: { contenu }
            .buttonStyle(.plain)
        } else {
            NavigationLink(value: Etape.dossier(cle)) { contenu }
        }
    }

    @ViewBuilder private func ligneDocument(_ f: FichierCoffre, lieu: Bool) -> some View {
        let coche = coches.contains(f.id)
        let nonLu = lectures.nonLu(f.id, modifie: f.modifie)
        let contenu = HStack(spacing: 12) {
            if selection {
                Image(systemName: coche ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(coche ? orange : .secondary)
            } else {
                // La pastille des non lus, comme dans Mail ; la place reste quand il est lu.
                Circle().fill(nonLu ? orange : .clear).frame(width: 9, height: 9).padding(.trailing, -4)
            }
            VignetteDocumentLigne(id: f.vignette, nom: f.titre, largeur: 44 * tailleListe)
            VStack(alignment: .leading, spacing: 2) {
                Text(f.titre).fontWeight(nonLu ? .semibold : .regular).foregroundStyle(.primary).lineLimit(2)
                Text(sousTitre(f, lieu: lieu)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if f.libere {
                Image(systemName: "icloud.and.arrow.down").foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(nonLu ? tr("Non lu") : "")
        Group {
            if selection {
                Button { if coche { coches.remove(f.id) } else { coches.insert(f.id) } } label: { contenu }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(coche ? .isSelected : [])
            } else if enColonnes {
                Button { choisi = f.id } label: { contenu }
                    .buttonStyle(.plain)
                    .listRowBackground(choisi == f.id ? orange.opacity(0.2) : nil)
            } else {
                NavigationLink(value: Etape.document(f.id)) { contenu }
            }
        }
        .contextMenu {
            Button { ouvrirDocument(f.id) } label: { Label(tr("Ouvrir"), systemImage: "doc.text") }
            Button { envoyer([f.id]) } label: { Label(tr("Envoyer à un assistant"), systemImage: "paperplane") }
            Button { exporter([f.id]) } label: { Label(tr("Exporter"), systemImage: "square.and.arrow.up") }
            if nonLu {
                Button { lectures.marquerLu(f.id) } label: { Label(tr("Marquer comme lu"), systemImage: "checkmark.circle") }
            } else {
                Button { lectures.marquerNonLu(f.id) } label: { Label(tr("Marquer comme non lu"), systemImage: "circle.fill") }
            }
            if peutSupprimer {
                Button(role: .destructive) { aSupprimer = [f] } label: { Label(tr("Supprimer"), systemImage: "trash") }
            }
        }
    }

    @ViewBuilder private var colonneApercu: some View {
        if let id = choisi, let f = parId[id] {
            ApercuFichierCoffre(fichier: f, dossier: nomDossier(f.dossier),
                                ouvrir: { ouvrirDocument(id) }, envoyer: { envoyer([id]) })
                .id(id)
        } else {
            ContentUnavailableView(tr("Aucun document choisi"), systemImage: "doc.text",
                                   description: Text(tr("Touchez un document pour en voir l’aperçu.")))
        }
    }

    // MARK: - La sélection

    @ViewBuilder private var barreSelectionSiBesoin: some View {
        if selection { barreSelection }
    }

    /// En bas, pendant la sélection : tout cocher, le nombre, l'envoi. Sur le Duo plié, la barre
    /// est étroite et les mots se coupaient (« En-voye-r », Patrick, 1/12/2026, build 228) : rien ne
    /// passe à la ligne, et faute de place « Tout sélectionner » devient une icône.
    private var barreSelection: some View {
        let visibles = documents(dans: dossierCourant).map(\.id)
        let tous = !visibles.isEmpty && Set(visibles).isSubset(of: coches)
        return ViewThatFits(in: .horizontal) {
            ligneSelection(visibles: visibles, tous: tous, icone: false)
            ligneSelection(visibles: visibles, tous: tous, icone: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    private func ligneSelection(visibles: [String], tous: Bool, icone: Bool) -> some View {
        HStack(spacing: 12) {
            Button {
                if tous { coches.subtract(visibles) } else { coches.formUnion(visibles) }
            } label: {
                if icone {
                    Image(systemName: tous ? "circle.dashed" : "checkmark.circle")
                        .font(.title3)
                        .accessibilityLabel(tous ? tr("Tout désélectionner") : tr("Tout sélectionner"))
                } else {
                    Text(tous ? tr("Tout désélectionner") : tr("Tout sélectionner")).lineLimit(1)
                }
            }
            .disabled(visibles.isEmpty)
            .fixedSize()
            Spacer(minLength: 4)
            Text(coches.count == 1 ? tr("1 document") : tr("%d documents", coches.count))
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize()
            Spacer(minLength: 4)
            Button { exporter(Array(coches)) } label: {
                if exportEnCours { ProgressView().controlSize(.small) } else { Image(systemName: "square.and.arrow.up") }
            }
            .disabled(coches.isEmpty || exportEnCours)
            .accessibilityLabel(tr("Exporter"))
            .fixedSize()
            if peutSupprimer {
                Button(role: .destructive) {
                    aSupprimer = coches.compactMap { parId[$0] }.sorted { $0.quand > $1.quand }
                } label: {
                    Image(systemName: "trash")
                }
                .disabled(coches.isEmpty)
                .accessibilityLabel(tr("Supprimer"))
                .fixedSize()
            }
            Button { envoyer(Array(coches)) } label: {
                Label(enColonnes ? tr("Envoyer à un assistant") : tr("Envoyer"), systemImage: "paperplane")
                    .lineLimit(1)
            }
            .buttonStyle(.borderedProminent)
            .fixedSize()
            .disabled(coches.isEmpty)
        }
    }

    /// Ouvre sur `dossierInitial` s'il est dans la liste : en colonnes, le dossier choisi ; en pile,
    /// une page par niveau, pour que « retour » remonte l'arbre.
    private func poserDossierInitial() {
        guard !dossierInitialPose, let d = dossierInitial, comptes[d] != nil else { return }
        dossierInitialPose = true
        dossier = d
        var niveaux: [String] = []
        var c = d
        while !c.isEmpty {
            niveaux.insert(c, at: 0)
            c = (c as NSString).deletingLastPathComponent
        }
        chemin = niveaux.map { .dossier($0) }
    }

    /// Le dossier affiché : la colonne du milieu, ou la dernière page de la pile.
    private var dossierCourant: String {
        if enColonnes { return dossier }
        for e in chemin.reversed() { if case .dossier(let c) = e { return c } }
        return Self.racine
    }

    // MARK: - Les gestes

    private func ouvrirDocument(_ id: String) {
        ouvrir(id)
        dismiss()
    }

    /// Les documents choisis, du plus récent au plus ancien, tous cochés.
    private func envoyer(_ ids: [String]) {
        let tries = ids.compactMap { parId[$0] }.sorted { $0.quand > $1.quand }
        let sources = tries.compactMap {
            DossierAssistant.source(id: $0.id, titre: $0.titre, date: $0.modifie, vault: vault)
        }
        guard !sources.isEmpty else { rienAEnvoyer = true; return }
        let courant = dossierCourant == Self.recents ? Self.racine : dossierCourant
        let titre = sources.count == 1 ? sources[0].titre : nomDossier(courant)
        dossierAssistant = DemandeDossier(titre: titre, sources: sources, cochesDAvance: Set(sources.map(\.id)))
    }

    // MARK: - Exporter, supprimer

    /// Des copies des fichiers, rangées dans un dossier temporaire, puis la feuille de partage — ou,
    /// sur Mac, un dossier à choisir. Sur un appareil relié, la copie reçue du Mac, sinon le texte
    /// de la base.
    private func exporter(_ ids: [String]) {
        let choisis = ids.compactMap { parId[$0] }
        guard !choisis.isEmpty else { return }
        exportEnCours = true
        let client = ModeCoffre.courant == .client
        let sources: [(nom: String, url: URL?, id: String)] = choisis.map { f in
            if client { return (f.nom, ClientMac.cheminCache(f.id), f.id) }
            if f.id.hasPrefix("analyse:") { return (f.nom, nil, f.id) }
            let rid = String(f.id.dropFirst("coffre:".count))
            return (f.nom, vault.reports.first { $0.id == rid }.flatMap { vault.reportURL($0) }, f.id)
        }
        Task {
            let racine = await vault.racineHorsFil()
            let urls = await Task.detached(priority: .userInitiated) { () -> [URL] in
                let dossier = FileManager.default.temporaryDirectory
                    .appendingPathComponent("Exporter", isDirectory: true)
                    .appendingPathComponent(UUID().uuidString, isDirectory: true)
                try? FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
                let acces = racine?.startAccessingSecurityScopedResource() ?? false
                defer { if acces { racine?.stopAccessingSecurityScopedResource() } }
                var pris = Set<String>()
                var faits: [URL] = []
                for s in sources {
                    // Deux fichiers du même nom, de dossiers différents : « nom 2.md ».
                    var nom = s.nom
                    var n = 2
                    while pris.contains(nom.lowercased()) {
                        nom = (s.nom as NSString).deletingPathExtension + " \(n)." + ((s.nom as NSString).pathExtension.isEmpty ? "md" : (s.nom as NSString).pathExtension)
                        n += 1
                    }
                    let cible = dossier.appendingPathComponent(nom)
                    var donnees: Data?
                    let origine = s.url ?? (s.id.hasPrefix("analyse:") && !client ? RechercheCoffre.urlAnalyse(s.id) : nil)
                    if let u = origine {
                        var e: NSError?
                        NSFileCoordinator().coordinate(readingItemAt: u, options: [], error: &e) { lu in
                            donnees = try? Data(contentsOf: lu)
                        }
                    }
                    if donnees == nil, client, let t = BaseCoffre.partage.textes([s.id]).first?.texte {
                        donnees = Data(t.utf8)
                    }
                    guard let d = donnees, (try? d.write(to: cible, options: .atomic)) != nil else { continue }
                    pris.insert(nom.lowercased())
                    faits.append(cible)
                }
                return faits
            }.value
            exportEnCours = false
            if !urls.isEmpty { export = ExportFichiers(urls: urls) }
        }
    }

    /// Les rapports du coffre par le coffre (il relit sa liste) ; les documents analysés par leur
    /// fichier. Sur Mac, à la corbeille. Sur un appareil relié, à la Corbeille du Mac (1.7).
    private func supprimer(_ liste: [FichierCoffre]) async {
        var echecs: [String] = []
        var analyses = false
        for f in liste {
            do {
                if ModeCoffre.courant == .client {
                    try await client.mettreALaCorbeille(f.id)
                } else if f.id.hasPrefix("analyse:") {
                    guard let url = RechercheCoffre.urlAnalyse(f.id) else { echecs.append(f.titre); continue }
                    RecentFilesStore.partage.retirer(url: url)
                    try SuppressionDocument.supprimer(url)
                    analyses = true
                } else {
                    let rid = String(f.id.dropFirst("coffre:".count))
                    guard let r = vault.reports.first(where: { $0.id == rid }) else { echecs.append(f.titre); continue }
                    try vault.supprimer(r)
                }
                supprimes.insert(f.id)
                coches.remove(f.id)
                if choisi == f.id { choisi = nil }
            } catch {
                // Sur un appareil relié, la raison compte (le Mac injoignable, en lecture seule…).
                echecs.append(ModeCoffre.courant == .client ? f.titre + " (" + error.localizedDescription + ")" : f.titre)
            }
        }
        if analyses { RechercheCoffre.partage.indexerSpotlight() }
        reconstruire()
        if !echecs.isEmpty { echecSuppression = echecs.joined(separator: ", ") }
    }

    // MARK: - La liste

    private func reconstruire() {
        var liste: [FichierCoffre] = []
        if ModeCoffre.courant == .client {
            for f in recherche.documents.values {
                if f.id.hasPrefix("analyse:") {
                    liste.append(FichierCoffre(id: f.id, nom: (f.id as NSString).lastPathComponent,
                                               dossier: Self.analyses, modifie: f.modifie, date: f.date))
                } else {
                    let c = DossierAssistant.lieuDuMac(f.id)
                    liste.append(FichierCoffre(id: f.id, nom: (c as NSString).lastPathComponent,
                                               dossier: (c as NSString).deletingLastPathComponent, modifie: f.modifie, date: f.date))
                }
            }
        } else {
            for r in vault.reports {
                liste.append(FichierCoffre(id: "coffre:" + r.id, nom: r.name, dossier: r.subfolder,
                                           modifie: r.modified, libere: r.libere, date: recherche.dateDuRapport(r)))
            }
            for f in recherche.documents.values where f.source == .analyse {
                liste.append(FichierCoffre(id: f.id, nom: (f.id as NSString).lastPathComponent,
                                           dossier: Self.analyses, modifie: f.modifie, date: f.date))
            }
        }
        liste.removeAll { supprimes.contains($0.id) }
        liste.sort { $0.quand > $1.quand }

        var tous = Set<String>()
        var n: [String: Int] = [:]
        for f in liste {
            n[Self.recents, default: 0] += 1
            if f.dossier == Self.analyses { n[Self.analyses, default: 0] += 1; continue }
            n[Self.racine, default: 0] += 1
            var d = f.dossier
            while !d.isEmpty {
                tous.insert(d)
                n[d, default: 0] += 1
                d = (d as NSString).deletingLastPathComponent
            }
        }
        fichiers = liste
        parId = Dictionary(liste.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        comptes = n
        // L'ordre de l'arbre : morceau par morceau, comme le Finder.
        dossiers = tous.sorted { a, b in
            let x = a.split(separator: "/"), y = b.split(separator: "/")
            for (p, q) in zip(x, y) where p != q {
                return String(p).localizedStandardCompare(String(q)) == .orderedAscending
            }
            return x.count < y.count
        }
        if choisi.map({ parId[$0] == nil }) == true { choisi = nil }
        coches = coches.filter { parId[$0] != nil }
    }

    private func documents(dans cle: String) -> [FichierCoffre] {
        let q = Self.plier(filtre.trimmingCharacters(in: .whitespaces))
        var docs: [FichierCoffre]
        if !q.isEmpty {
            docs = fichiers.filter { dansOuSous($0.dossier, cle) && Self.plier($0.nom + " " + $0.dossier).contains(q) }
        } else if cle == Self.recents {
            docs = fichiers
        } else if nonLusSeulement {
            // Filtrés, les non lus des sous-dossiers remontent : rien ne reste caché plus bas.
            docs = fichiers.filter { dansDossier($0.dossier, cle) }
        } else {
            docs = fichiers.filter { $0.dossier == cle }
        }
        if nonLusSeulement { docs = docs.filter { lectures.nonLu($0.id, modifie: $0.modifie) } }
        guard tri == .nom else { return docs }
        return docs.sorted { $0.titre.localizedStandardCompare($1.titre) == .orderedAscending }
    }

    /// Comme les comptes du panneau : la racine sans les documents analysés.
    private func dansDossier(_ d: String, _ cle: String) -> Bool {
        switch cle {
        case Self.recents: return true
        case Self.racine: return d != Self.analyses
        case Self.analyses: return d == Self.analyses
        default: return d == cle || d.hasPrefix(cle + "/")
        }
    }

    private func nonLus(dans cle: String) -> Int {
        fichiers.filter { dansDossier($0.dossier, cle) && lectures.nonLu($0.id, modifie: $0.modifie) }.count
    }

    private func dansOuSous(_ d: String, _ cle: String) -> Bool {
        switch cle {
        case Self.recents, Self.racine: return true
        case Self.analyses: return d == Self.analyses
        default: return d == cle || d.hasPrefix(cle + "/")
        }
    }

    private func sousDossiers(de cle: String) -> [String] {
        guard cle != Self.recents, cle != Self.analyses else { return [] }
        var sous = dossiers.filter { ($0 as NSString).deletingLastPathComponent == cle }
        if cle == Self.racine {
            if (comptes[Self.analyses] ?? 0) > 0 { sous.append(Self.analyses) }
            // Sur la pile, « Récents » en tête, comme dans Fichiers.
            if !enColonnes { sous.insert(Self.recents, at: 0) }
        }
        return sous
    }

    // MARK: - Les mots

    private func nomDossier(_ cle: String) -> String {
        switch cle {
        case Self.recents: return tr("Récents")
        case Self.analyses: return tr("Documents analysés")
        case Self.racine:
            if ModeCoffre.courant == .client { return tr("Coffre de %@", client.lien?.nomMac ?? "Mac") }
            return vault.folderName.flatMap { $0.isEmpty ? nil : $0 } ?? tr("Coffre")
        default: return (cle as NSString).lastPathComponent
        }
    }

    private func icone(_ cle: String) -> String {
        switch cle {
        case Self.recents: return "clock"
        case Self.analyses: return "sparkle.magnifyingglass"
        case Self.racine: return ModeCoffre.courant == .client ? "desktopcomputer" : "archivebox"
        default: return "folder"
        }
    }

    private func profondeur(_ cle: String) -> Int {
        guard cle != Self.recents, cle != Self.analyses, cle != Self.racine else { return 0 }
        return cle.split(separator: "/").count
    }

    private func compte(_ n: Int) -> String {
        n == 1 ? tr("1 document") : tr("%d documents", n)
    }

    private func sousTitre(_ f: FichierCoffre, lieu: Bool) -> String {
        let date = DecoupageParDate.mention(pour: f.quand)
        guard lieu else { return date }
        let d = f.dossier == Self.analyses ? tr("Documents analysés") : f.dossier
        return d.isEmpty ? date : d + " · " + date
    }

    static func plier(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}

/// L'aperçu d'un document du panneau : sa vignette, son titre, ce qu'on en sait, son début, et
/// les deux gestes — l'ouvrir, l'envoyer à un assistant.
struct ApercuFichierCoffre: View {
    let fichier: FichierCoffre
    let dossier: String
    var ouvrir: () -> Void
    var envoyer: () -> Void

    @State private var extrait = ""
    @State private var mots: Int?
    @ObservedObject private var lectures = LecturesCoffre.partage

    private var format: Date.FormatStyle {
        Date.FormatStyle(date: .long, time: .shortened).locale(Localization.shared.locale)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                VignetteDocumentLigne(id: fichier.vignette, nom: fichier.titre, largeur: 240)
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                    .padding(.top, 8)
                VStack(spacing: 4) {
                    Text(fichier.titre).font(.headline).multilineTextAlignment(.center)
                    Text(fichier.nom).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                HStack(spacing: 10) {
                    Button(action: ouvrir) {
                        Label(tr("Ouvrir"), systemImage: "doc.text").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    Button(action: envoyer) {
                        Label(tr("Envoyer"), systemImage: "paperplane").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                .controlSize(.large)
                VStack(alignment: .leading, spacing: 0) {
                    Text(tr("Informations")).font(.subheadline.weight(.semibold)).padding(.bottom, 6)
                    info(tr("Dossier"), dossier)
                    info(tr("Modifié"), fichier.modifie.formatted(format))
                    lecture
                    if let mots {
                        info(tr("Mots"), DossierAssistant.environ(mots, langue: Localization.shared.code))
                    }
                    if fichier.libere {
                        Label(tr("Dans iCloud : il se télécharge à l’ouverture."), systemImage: "icloud.and.arrow.down")
                            .font(.footnote).foregroundStyle(.secondary).padding(.top, 8)
                    }
                }
                if !extrait.isEmpty {
                    Text(extrait)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(20)
        }
        .task(id: fichier.id) { await charger() }
    }

    /// Lu ou non lu, et quand (1.6, `LecturesCoffre`) ; le geste pour changer d'avis.
    @ViewBuilder private var lecture: some View {
        let nonLu = lectures.nonLu(fichier.id, modifie: fichier.modifie)
        let le = lectures.luLe(fichier.id)
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(tr("Statut de lecture")).foregroundStyle(.secondary)
                Spacer(minLength: 12)
                if nonLu {
                    Label(tr("Non lu"), systemImage: "circle.fill")
                        .labelStyle(PastilleAvant())
                        .fontWeight(.semibold)
                } else if let le {
                    Text(tr("Lu le %@", le.formatted(format))).multilineTextAlignment(.trailing)
                } else {
                    Text(tr("Lu")).multilineTextAlignment(.trailing)
                }
            }
            .font(.footnote)
            .padding(.vertical, 7)
            if let le, !nonLu, fichier.modifie.timeIntervalSince(le) > 60 {
                Text(tr("Modifié depuis votre dernière lecture."))
                    .font(.footnote).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 7)
            }
            Button {
                if nonLu { lectures.marquerLu(fichier.id) } else { lectures.marquerNonLu(fichier.id) }
            } label: {
                Label(nonLu ? tr("Marquer comme lu") : tr("Marquer comme non lu"),
                      systemImage: nonLu ? "checkmark.circle" : "circle.fill")
                    .font(.footnote)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.borderless)
            .padding(.bottom, 7)
            Divider()
        }
    }

    /// La pastille orange devant « Non lu ».
    private struct PastilleAvant: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 6) {
                Circle().fill(Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)).frame(width: 8, height: 8)
                configuration.title
            }
        }
    }

    private func info(_ titre: String, _ valeur: String) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(titre).foregroundStyle(.secondary)
                Spacer(minLength: 12)
                Text(valeur).multilineTextAlignment(.trailing)
            }
            .font(.footnote)
            .padding(.vertical, 7)
            Divider()
        }
    }

    /// Le texte que la base garde du document : son nombre de mots et son début.
    private func charger() async {
        let id = fichier.id
        let texte = await Task.detached(priority: .userInitiated) {
            BaseCoffre.partage.textes([id]).first?.texte ?? ""
        }.value
        guard !texte.isEmpty else { extrait = ""; mots = nil; return }
        mots = await Task.detached { DossierAssistant.compterMots(texte) }.value
        extrait = texte.count > 600 ? String(texte.prefix(600)) + "…" : texte
    }
}
