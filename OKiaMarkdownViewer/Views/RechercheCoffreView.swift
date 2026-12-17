import SwiftUI

/// Option Analytic (1.4) — chercher dans tout le coffre et les documents analysés
/// (`RechercheCoffre`). Un document trouvé s'ouvre sur sa première occurrence, surlignée.
struct RechercheCoffreView: View {
    /// Ouvre un document trouvé, et y cherche le texte donné (la feuille se ferme).
    var ouvrir: (RechercheCoffre.Resultat) -> Void
    @ObservedObject private var recherche = RechercheCoffre.partage
    @ObservedObject private var loc = Localization.shared
    @Environment(\.dismiss) private var dismiss
    @State var requete = ""
    @State private var portee: Portee = .tout
    /// Les documents trouvés, du plus récent au plus ancien (Patrick, 30/11/2026 : « on doit
    /// afficher les documents du plus récent au plus ancien, donc par l'ordre chronologique
    /// inverse »), par les mots comme par le sens.
    @State private var resultats: [RechercheCoffre.Resultat] = []
    /// Les mêmes, les plus pertinents d'abord : ce qu'« Envoyer à un assistant » coche en premier.
    @State private var pertinents: [RechercheCoffre.Resultat] = []
    @State private var cherche = false
    /// 1.6 : la recherche par le sens (`RechercheSens`), et ses termes avec leurs voisins.
    @AppStorage("okia.recherche.sens") private var parLeSens = false
    @State private var termesSens: [RechercheSens.Terme] = []
    /// 1.6 : « Envoyer à un assistant », les documents trouvés.
    @State private var dossierAssistant: DemandeDossier?
    /// 1.6 : « Interroger le coffre », la troisième manière de chercher, après « Par le sens »
    /// (Patrick, 1/12/2026 : « que l'option interroger le coffre soit une 3ème partie de
    /// rechercher dans le coffre ») : la requête devient une question, posée à Apple Intelligence
    /// sur l'appareil. Pas gardée d'une ouverture à l'autre : la recherche rouvre par les mots ou
    /// par le sens, comme on l'a laissée.
    @State private var interrogerActif: Bool
    /// 1.7 : « Annotations », la quatrième manière de chercher (Patrick, 8/12/2026) : la liste de
    /// toutes les annotations, avec sa propre recherche. Le surligneur a quitté la barre de l'accueil.
    @State private var annotationsActif: Bool
    /// La liste des annotations, avec le sélecteur donné en tête ; nil : pas d'onglet.
    var listeAnnotations: ((AnyView) -> AnyView)?
    @StateObject private var moteur = InterrogerCoffre()
    @FocusState private var champ: Bool
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)
    /// Apple Intelligence est-elle là : demandé une fois, pas à chaque dessin de la feuille.
    @State private var iaDisponible = false

    enum Portee: Hashable { case tout, coffre, analyse }
    enum Mode: Hashable { case mots, sens, interroger, annotations }

    /// `interroger` : ouvrir sur « Interroger » (le menu du Mac, ⌘⇧J), la question posée si elle est
    /// donnée.
    init(ouvrir: @escaping (RechercheCoffre.Resultat) -> Void, requete: String = "", interroger: Bool = false,
         annotations: Bool = false, listeAnnotations: ((AnyView) -> AnyView)? = nil) {
        self.ouvrir = ouvrir
        self.listeAnnotations = listeAnnotations
        _requete = State(initialValue: requete)
        _interrogerActif = State(initialValue: interroger)
        _annotationsActif = State(initialValue: annotations && listeAnnotations != nil)
    }

    private var mode: Binding<Mode> {
        Binding(get: { annotationsActif ? .annotations : interrogerActif ? .interroger : (parLeSens ? .sens : .mots) },
                set: { m in
                    annotationsActif = m == .annotations
                    interrogerActif = m == .interroger
                    if m == .mots || m == .sens { parLeSens = m == .sens }
                })
    }

    /// Par les mots, par le sens, interroger, annotations : en tête de chaque onglet.
    private var selecteur: some View {
        Picker(tr("Chercher"), selection: mode) {
            Text(tr("Par les mots")).tag(Mode.mots)
            Text(tr("Par le sens")).tag(Mode.sens)
            if iaDisponible || interrogerActif {
                Text(tr("Interroger")).tag(Mode.interroger)
            }
            if listeAnnotations != nil {
                Text(tr("Annotations")).tag(Mode.annotations)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .padding(.horizontal)
        .padding(.vertical, 6)
        .background(.bar)
    }

    var body: some View {
        if annotationsActif, let listeAnnotations {
            listeAnnotations(AnyView(selecteur))
                .onAppear { iaDisponible = DocumentSummarizer.isAvailable }
        } else {
            ongletsRecherche
        }
    }

    private var ongletsRecherche: some View {
        NavigationStack {
            Group {
                if interrogerActif { interrogation } else { contenu }
            }
                .safeAreaInset(edge: .top, spacing: 0) { selecteur }
                .navigationTitle(interrogerActif ? tr("Interroger le coffre") : tr("Rechercher dans le coffre"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button(tr("Fermer")) { dismiss() } }
                    if !interrogerActif {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button { envoyer() } label: { Label(tr("Envoyer à un assistant"), systemImage: "paperplane") }
                                .inactifDansLaBarre(resultats.isEmpty || RechercheCoffre.termes(requete).isEmpty)
                        }
                    }
                }
                .sheet(item: $dossierAssistant) { d in EnvoyerAssistantView(demande: d) }
                // Interroger : la question se tape dans le même champ, et part au retour.
                .searchable(text: $requete, placement: .navigationBarDrawer(displayMode: .always),
                            prompt: interrogerActif ? tr("Votre question") : tr("Mots, ou « expression exacte »"))
                .searchFocused($champ)
                .onSubmit(of: .search) { if interrogerActif { demander() } }
                .textInputAutocapitalization(.never)
                .searchScopes($portee, activation: .onSearchPresentation) {
                    if deuxSources, !interrogerActif {
                        Text(tr("Tout")).tag(Portee.tout)
                        Text(tr("Coffre")).tag(Portee.coffre)
                        Text(tr("Documents analysés")).tag(Portee.analyse)
                    }
                }
        }
        .tint(orange)
        .onAppear {
            iaDisponible = DocumentSummarizer.isAvailable
            // Ouverte sur « Interroger » : la question donnée part tout de suite, sinon on la tape.
            if interrogerActif {
                if RechercheCoffre.termes(requete).isEmpty { champ = true } else { demander() }
            }
            // Une lecture déjà en cours se poursuit : la relancer la recommençait. Bloquée, elle repart.
            if !recherche.lectureEnCours { recherche.actualiser() }
        }
        // Une recherche par pause dans la frappe, et de nouveau quand la lecture avance.
        // Pendant la lecture, la recherche ne se refait que toutes les vingt fournées de documents.
        .task(id: Cle(requete: requete, portee: portee,
                      documents: recherche.lectureEnCours ? recherche.documents.count / 20 : recherche.documents.count,
                      sens: parLeSens, interroger: interrogerActif)) {
            // Interroger ne cherche pas à chaque frappe : la question part au retour.
            guard !interrogerActif else { return }
            try? await Task.sleep(for: .milliseconds(parLeSens ? 400 : 250))
            guard !Task.isCancelled else { return }
            let source: RechercheCoffre.Source? = switch portee { case .tout: nil; case .coffre: .coffre; case .analyse: .analyse }
            let q = requete
            cherche = true
            guard parLeSens else {
                termesSens = []
                // La base locale (`BaseCoffre`) choisit les candidats ; seuls leurs textes se chargent.
                let trouves = await recherche.chercher(q, source: source)
                guard !Task.isCancelled else { return }
                poser(trouves)
                cherche = false
                return
            }
            // Par le sens : d'abord les voisins des mots, tout de suite ; puis, si l'appareil a
            // Apple Intelligence, les expressions proches de la requête entière.
            let langues = [loc.code]
            let termes = await Task.detached { RechercheSens.termes(q, languesAussi: langues) }.value
            let trouves = await recherche.chercher(termes: termes, source: source)
            guard !Task.isCancelled else { return }
            termesSens = termes
            poser(trouves)
            let expressions = await RechercheSens.expressionsProches(q)
            if !expressions.isEmpty, !Task.isCancelled {
                let termes2 = await Task.detached { RechercheSens.termes(q, languesAussi: langues, expressions: expressions) }.value
                let trouves2 = await recherche.chercher(termes: termes2, source: source)
                guard !Task.isCancelled else { return }
                termesSens = termes2
                poser(trouves2)
            }
            cherche = false
        }
        #if targetEnvironment(macCatalyst)
        .frame(minWidth: 560, minHeight: 600)
        #endif
    }

    private struct Cle: Equatable { let requete: String; let portee: Portee; let documents: Int; let sens: Bool; let interroger: Bool }

    private var questionVide: Bool { requete.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var reflexion: Bool { moteur.etat == .recherche || moteur.etat == .redaction }

    private func demander() {
        guard !questionVide, !reflexion else { return }
        champ = false
        moteur.demander(requete)
    }

    /// « Interroger » : la réponse d'Apple Intelligence et ses sources (`InterrogerCoffreView.swift`).
    /// Avant la première question, la même page que « Par les mots » et « Par le sens » : l'icône,
    /// le titre et ce que fait l'onglet, au milieu (Patrick, 1/12/2026 : « il faut utiliser la même
    /// mise en page pour les instructions de interroger »).
    @ViewBuilder private var interrogation: some View {
        if moteur.etat == .attente {
            ContentUnavailableView {
                Label(tr("Interroger le coffre"), systemImage: "sparkles")
            } description: {
                Text(tr("Posez une question à tout le coffre. md Viewer cherche les passages qui en parlent, et Apple Intelligence répond sur cet appareil en citant ses documents."))
            } actions: {
                if !questionVide {
                    Button(action: demander) {
                        Label(tr("Demander"), systemImage: "sparkles")
                    }
                    .buttonStyle(.borderedProminent)
                }
                lecture
            }
        } else {
            List {
                Section {
                    Button(action: demander) {
                        Label(tr("Demander"), systemImage: "sparkles")
                    }
                    .disabled(questionVide || reflexion)
                }
                ReponseInterrogation(moteur: moteur, ouvrir: { r in dismiss(); ouvrir(r) })
            }
        }
    }

    /// Les voisins cherchés en plus des mots de la requête, pour la ligne « Aussi cherché ».
    private var voisins: [String] {
        termesSens.flatMap(\.voisins)
    }

    /// Du plus récent au plus ancien à l'écran ; à égalité de date, le plus pertinent d'abord.
    private func poser(_ trouves: [RechercheCoffre.Resultat]) {
        pertinents = trouves
        resultats = trouves.enumerated()
            .sorted { $0.element.date != $1.element.date ? $0.element.date > $1.element.date : $0.offset < $1.offset }
            .map(\.element)
    }

    /// Les documents trouvés, les plus pertinents d'abord ; les vingt premiers cochés.
    private func envoyer() {
        guard !resultats.isEmpty, !RechercheCoffre.termes(requete).isEmpty else { return }
        let sources = pertinents.prefix(50).compactMap { r in
            DossierAssistant.source(id: r.id, titre: r.titre, date: r.date, vault: VaultStore.partage)
        }
        guard !sources.isEmpty else { return }
        let titre = DossierAssistant.Textes.pour(loc.code).recherche
            .replacingOccurrences(of: "{Q}", with: requete.trimmingCharacters(in: .whitespaces))
        dossierAssistant = DemandeDossier(titre: titre, sources: sources)
    }

    private var deuxSources: Bool {
        let sources = Set(recherche.documents.values.map(\.source))
        return sources.count > 1
    }

    @ViewBuilder private var contenu: some View {
        let vide = RechercheCoffre.termes(requete).isEmpty
        if recherche.documents.isEmpty, recherche.etat == .pret {
            ContentUnavailableView(tr("Rien à chercher"), systemImage: "tray",
                                   description: Text(tr("Ni le coffre ni les documents analysés ne contiennent de document.")))
        } else if vide {
            ContentUnavailableView {
                Label(tr("Chercher dans tous les documents"), systemImage: "magnifyingglass")
            } description: {
                if parLeSens {
                    Text(tr("Par le sens : les mots de la recherche, et leurs voisins (« hausse » trouve aussi « augmentation », « inflation »). Un document n’a pas besoin de les porter tous. Les voisins existent en français, anglais, allemand, espagnol, italien et portugais."))
                } else {
                    Text(tr("Plusieurs mots : chacun doit se trouver dans le document. Entre guillemets : l’expression exacte. Sans tenir compte des majuscules ni des accents."))
                }
            } actions: {
                lecture
            }
        } else if resultats.isEmpty, !cherche, recherche.etat == .pret {
            ContentUnavailableView.search(text: requete)
        } else {
            List {
                Section {
                    ForEach(resultats) { r in ligne(r) }
                } header: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(resultats.count == 1 ? tr("1 document") : tr("%d documents", resultats.count))
                            Spacer()
                            lecture
                        }
                        if parLeSens, !voisins.isEmpty {
                            Text(tr("Aussi cherché : %@", voisins.prefix(14).joined(separator: ", ")))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(3)
                        }
                    }
                    .textCase(nil)
                }
            }
        }
    }

    /// Où en est la lecture des documents.
    @ViewBuilder private var lecture: some View {
        if case .lecture(let fait, let total) = recherche.etat {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(tr("Lecture des documents… %d sur %d", fait, total))
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        } else if !recherche.documents.isEmpty {
            Text(recherche.documents.count == 1 ? tr("1 document lu") : tr("%d documents lus", recherche.documents.count))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func ligne(_ r: RechercheCoffre.Resultat) -> some View {
        Button { dismiss(); ouvrir(r) } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Image(systemName: r.source == .coffre ? "doc.text" : "doc.text.magnifyingglass")
                        .foregroundStyle(orange)
                    Text(r.titre).font(.headline).foregroundStyle(.primary).lineLimit(2)
                    Spacer()
                    Text("\(r.occurrences)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(r.occurrences == 1 ? tr("1 occurrence") : tr("%d occurrences", r.occurrences))
                }
                Text((r.source == .coffre ? tr("Coffre") : tr("Documents analysés")) + " · "
                     + DecoupageParDate.mention(pour: r.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(surligne(r.extrait))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
            .padding(.vertical, 2)
        }
        .tint(.primary)
    }

    /// L'extrait, les termes cherchés en gras sur fond orange pâle.
    private func surligne(_ extrait: String) -> AttributedString {
        var a = AttributedString(extrait)
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let formes = parLeSens && !termesSens.isEmpty
            ? termesSens.flatMap { $0.variantes.map(\.texte) }
            : RechercheCoffre.termes(requete)
        for t in formes {
            var debut = extrait.startIndex
            while let r = extrait.range(of: t, options: options, range: debut..<extrait.endIndex) {
                if let ar = Range(r, in: a) {
                    a[ar].foregroundColor = .primary
                    a[ar].backgroundColor = orange.opacity(0.25)
                    a[ar].inlinePresentationIntent = .stronglyEmphasized
                }
                debut = r.upperBound
            }
        }
        return a
    }
}
