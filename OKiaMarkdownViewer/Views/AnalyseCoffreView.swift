import SwiftUI

/// Option Analytic (1.4) — l'analyse de tout le coffre (`AnalyseCoffre`) : les entités de tous les
/// rapports, les plus répandues d'abord, et leur carte. Une entité ouvre ses documents et les noms
/// qui l'accompagnent le plus souvent.
struct AnalyseCoffreView: View {
    /// L'accord Wikidata, pour les photos des entités (1.6).
    @AppStorage(ConsentementWikidata.cle) private var consentementWikidata = ConsentementWikidata.jamaisDemande.rawValue
    @ObservedObject var vault: VaultStore
    /// Ouvre un document de l'index — rapport du coffre ou document analysé —, par l'identifiant
    /// qu'`ouvrirTrouve` attend (`AnalyseCoffre.idTrouve`). La feuille se ferme.
    var ouvrir: (String) -> Void
    /// 1.6 : ouvre un document et y cherche un texte (la date d'un événement de la frise).
    var ouvrirPhrase: ((String, String) -> Void)? = nil
    /// 1.6 : l'entité d'un lien `mdviewer://entite/<qid ou nom>`, dont la fiche s'ouvre d'emblée.
    var entiteInitiale: String? = nil
    @ObservedObject private var analyse = AnalyseCoffre.partage
    @ObservedObject private var loc = Localization.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var tailleHorizontale
    @State private var vue: Vue = .galerie
    /// La dernière visite, lue à l'ouverture : le point de la semaine part de là (1.7). Elle est
    /// renouvelée à la fermeture, si le point a été regardé.
    @State private var derniereVisite = PointSemaine.derniereVisite ?? Date().addingTimeInterval(-7 * 86_400)
    @State private var semaineVue = false
    /// Le tri des entités dans chaque genre, retenu d'une ouverture à l'autre. Alphabétique d'abord
    /// (Patrick, 29/10/2026 : « il faut trier dans l'ordre alphabétique ») — clé nouvelle, pour que le
    /// tri par mentions, l'ancien défaut, ne reste pas retenu chez ceux qui ne l'ont jamais choisi.
    @AppStorage("okia.coffre.ordre") private var tri: Tri = .alphabetique
    @State private var recherche = ""
    @State private var genre: TypeEntite?
    @State private var chemin: [AnalyseCoffre.EntiteCoffre] = []
    /// Les entités retenues, par genre, triées : recalculées quand elles changent (entités, genre,
    /// tri, recherche), pas à chaque dessin de la vue.
    @State private var groupes: [(type: TypeEntite, entites: [AnalyseCoffre.EntiteCoffre])] = []
    private struct CleGroupes: Equatable { let revision: Int; let genre: TypeEntite?; let tri: Tri; let recherche: String }
    /// Les deux corrections qui demandent une liste (1.5), ouvertes depuis le menu contextuel.
    @State private var autreFiche: EntiteDocument?
    @State private var memeQue: EntiteDocument?
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    /// La liste, la galerie (grandes photos) et la carte ; liste et galerie groupées par genre (Patrick,
    /// 28/10/2026 : « groupées par genre, triées dans l'ordre alphabétique ou du nombre d'occurrences,
    /// en mode galerie avec une image plus grande »).
    enum Vue: String, CaseIterable, Identifiable {
        case semaine, liste, galerie, graphe, frise, carte
        var id: String { rawValue }
        var libelle: String {
            switch self {
            case .semaine: return tr("Semaine")
            case .liste: return tr("Liste")
            case .galerie: return tr("Galerie")
            case .graphe: return tr("Graphe")
            case .frise: return tr("Frise")
            case .carte: return tr("Carte")
            }
        }
        /// Le sélecteur montre une image, son nom reste pour VoiceOver (Patrick, 12/11/2026 : « replacer
        /// les textes dans les boutons par les images » ; « Semaine » était coupé sur l'iPhone).
        var symbole: String {
            switch self {
            case .semaine: return "calendar"
            case .liste: return "list.bullet"
            case .galerie: return "square.grid.2x2"
            case .graphe: return "point.3.connected.trianglepath.dotted"
            case .frise: return "calendar.day.timeline.left"
            case .carte: return "map"
            }
        }
    }

    enum Tri: String, CaseIterable, Identifiable {
        case mentions, alphabetique
        var id: String { rawValue }
        var libelle: String { self == .mentions ? tr("Par nombre de mentions") : tr("Par ordre alphabétique") }
        var symbole: String { self == .mentions ? "number" : "textformat.abc" }
    }

    var body: some View {
        NavigationStack(path: $chemin) {
            Group {
                switch vue {
                case .semaine:
                    PointSemaineView(analyse: analyse, derniereVisite: derniereVisite,
                                     ouvrir: { id in dismiss(); ouvrir(id) })
                        .onAppear { semaineVue = true }
                case .liste: liste
                case .galerie: galerie
                // 1.6 : les entités reliées par leurs documents communs (`GrapheCoffre`).
                case .graphe:
                    GrapheCoffreView(revision: analyse.revision, genre: genre, ouvrir: { chemin.append($0) })
                        .equatable()
                // 1.6 : les dates citées dans les documents (`FriseCoffre`).
                case .frise:
                    FriseView(ouvrir: { id, q in dismiss(); ouvrirSur(id, q) })
                case .carte: carte
                }
            }
            .navigationTitle(tr("Analyse du coffre"))
            .navigationBarTitleDisplayMode(.inline)
            // La barre ne se réduit pas au défilement, comme celle du lecteur (B120) : réduite, elle
            // déplaçait le résumé du haut et la grille avec lui, iOS y voyait un défilement inverse et
            // la rétablissait — la liste sautait sans fin (Patrick, 12/11/2026 : « il me semble que la
            // liste se rafraîchit et je ne peux pas bien naviguer »).
            .barreSansReduction()
            .toolbar { barre }
            .safeAreaInset(edge: .top, spacing: 0) { resume }
            .navigationDestination(for: AnalyseCoffre.EntiteCoffre.self) { e in
                DetailEntiteCoffre(depart: e, ouvrir: { id in dismiss(); ouvrir(id) },
                                   ouvrirSur: { id, q in dismiss(); ouvrirSur(id, q) })
            }
        }
        .sheet(item: $autreFiche) { e in ChoixFicheView(entite: e, analyse: analyse) }
        .sheet(item: $memeQue) { e in ChoixMemeEntiteView(entite: e, analyse: analyse) }
        .safeAreaInset(edge: .bottom) {
            // Les photos des entités viennent de Wikidata : la question, si elle n'a jamais été posée
            // sur cet appareil (1.6). Sans elle, la galerie restait sans photo.
            if consentementWikidata == ConsentementWikidata.jamaisDemande.rawValue, AchatAnalytic.partage.acces,
               !analyse.entites.isEmpty {
                carteWikidata
            }
        }
        .onChange(of: CleGroupes(revision: analyse.revision, genre: genre, tri: tri, recherche: recherche), initial: true) {
            groupes = calculerGroupes()
        }
        .onAppear {
            analyse.analyser(vault)
            if let cle = entiteInitiale {
                let e = analyse.entites.first { $0.entite.qid?.caseInsensitiveCompare(cle) == .orderedSame }
                    ?? analyse.entite(nommee: cle)
                if let e { vue = .galerie; chemin = [e]; return }
            }
            // Du nouveau depuis la dernière visite : l'analyse s'ouvre sur le point de la semaine.
            if !analyse.pointDeLaSemaine(depuis: derniereVisite).vide { vue = .semaine }
            #if DEBUG
            // Harnais : OKIA_VUE_COFFRE=graphe (ou une autre vue) ouvre l'analyse sur elle.
            if let v = ProcessInfo.processInfo.environment["OKIA_VUE_COFFRE"].flatMap(Vue.init(rawValue:)) { vue = v }
            #endif
        }
        .onDisappear { if semaineVue { PointSemaine.noterVisite() } }
        // La frise se prépare en arrière-plan : à son premier affichage, elle est déjà là.
        .task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            _ = await MemoireFrise.partage.calculer(noms: nil)
        }
        #if targetEnvironment(macCatalyst)
        .frame(minWidth: 640, minHeight: 620)
        #endif
    }

    /// Un document, et le texte à y chercher ; sans `ouvrirPhrase`, le document seul.
    private func ouvrirSur(_ id: String, _ texte: String) {
        if let ouvrirPhrase { ouvrirPhrase(id, texte) } else { ouvrir(id) }
    }

    private var carteWikidata: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(tr("Compléter par Wikidata ?"), systemImage: "globe")
                .font(.headline)
            Text(tr("Pour les entités que le document ne décrit pas, md Viewer peut chercher leur photo, leur description et leur position sur Wikidata. Seuls les noms partent, un par un — jamais le document, ni son titre."))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(tr("Compléter")) {
                    consentementWikidata = ConsentementWikidata.accepte.rawValue
                    analyse.completerFiches()
                }
                .buttonStyle(.borderedProminent).tint(orange)
                Button(tr("Pas maintenant")) { consentementWikidata = ConsentementWikidata.refuse.rawValue }
                    .buttonStyle(.bordered).tint(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }

    @ToolbarContentBuilder private var barre: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button(tr("Fermer")) { dismiss() }
        }
        // Sur Mac, la barre n'affiche pas l'élément central : le sélecteur passe dans le résumé
        // (Patrick, 30/10/2026 : « sur mac, je ne vois pas l'option liste, galerie, carte »).
        if !TailleAccueil.surMac {
            ToolbarItem(placement: .principal) { selecteur }
        }
        // Le tri d'un toucher, à côté du filtre : dans le menu seul, on ne le trouvait pas.
        ToolbarItem(placement: .topBarTrailing) {
            Button { tri = tri == .alphabetique ? .mentions : .alphabetique } label: {
                Image(systemName: tri.symbole)
            }
            .tint(orange)
            .accessibilityLabel(tr("Trier"))
            .accessibilityValue(tri.libelle)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Picker(tr("Genre"), selection: $genre) {
                    Text(tr("Tous les genres")).tag(TypeEntite?.none)
                    ForEach(genresPresents, id: \.self) { t in
                        Label(tr(t.libelle), systemImage: t.symbole).tag(TypeEntite?.some(t))
                    }
                }
                Picker(tr("Trier"), selection: $tri) {
                    ForEach(Tri.allCases) { t in Label(t.libelle, systemImage: t.symbole).tag(t) }
                }
                Divider()
                Button { analyse.lancer(.tout, origine: .app, vault: vault) } label: {
                    Label(tr("Relire tout le coffre"), systemImage: "arrow.clockwise")
                }
            } label: {
                Image(systemName: genre == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
            }
            .tint(orange)
            .accessibilityLabel(tr("Filtrer"))
        }
    }

    private var selecteur: some View {
        Picker(tr("Affichage"), selection: $vue) {
            ForEach(Vue.allCases) { v in Image(systemName: v.symbole).accessibilityLabel(v.libelle).tag(v) }
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: 420)
    }

    /// Ce que l'analyse couvre, et où elle en est.
    /// Toujours de la même hauteur : la lecture prend la ligne des chiffres, et sa progression un
    /// filet au pied du bandeau. Un bandeau qui grandit puis rapetisse déplaçait la grille dessous.
    private var resume: some View {
        VStack(spacing: 6) {
            if TailleAccueil.surMac { selecteur }
            HStack {
                if case .lecture(let fait, let total) = analyse.etat {
                    Text(tr("Lecture des documents… %d sur %d", fait, total))
                    // Lancée par MCP : l'utilisateur le voit, et peut l'arrêter (1.6).
                    if analyse.travail?.origine == .assistant {
                        Text("· " + tr("Analyse lancée par un assistant"))
                    }
                } else {
                    Text(tr("%d documents", analyse.nombreDocuments) + " · " + tr("%d entités", analyse.entites.count))
                    if analyse.nonTelecharges > 0 {
                        Text("· " + tr("%d dans iCloud, pas téléchargés", analyse.nonTelecharges))
                    }
                    // Les fiches Wikidata qui arrivent (1.6) : les photos de la galerie avec elles.
                    MentionFichesCoffre()
                }
                Spacer()
                if analyse.travail?.etat == .enCours {
                    Button { analyse.arreter() } label: {
                        Label(tr("Arrêter l’analyse"), systemImage: "stop.circle")
                    }
                    .labelStyle(.iconOnly)
                    .tint(orange)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.bar)
        .overlay(alignment: .bottom) {
            if case .lecture(let fait, let total) = analyse.etat {
                ProgressView(value: Double(fait), total: Double(max(total, 1)))
                    .tint(orange)
                    .padding(.horizontal, 16)
            }
        }
    }

    private var genresPresents: [TypeEntite] {
        let presents = Set(analyse.entites.map(\.entite.type))
        return TypeEntite.allCases.filter { presents.contains($0) }
    }

    private var filtrees: [AnalyseCoffre.EntiteCoffre] {
        let q = recherche.trimmingCharacters(in: .whitespaces)
        return analyse.entites.filter { e in
            (genre == nil || e.entite.type == genre)
                && (q.isEmpty || e.entite.nom.localizedCaseInsensitiveContains(q))
        }
    }

    /// Les entités retenues, par genre (dans l'ordre des genres), triées dans chacun.
    private func calculerGroupes() -> [(type: TypeEntite, entites: [AnalyseCoffre.EntiteCoffre])] {
        let parType = Dictionary(grouping: filtrees, by: \.entite.type)
        return TypeEntite.allCases.compactMap { t in
            guard let liste = parType[t], !liste.isEmpty else { return nil }
            let triees = liste.sorted { a, b in
                if tri == .mentions, a.mentions != b.mentions { return a.mentions > b.mentions }
                return a.entite.nom.localizedStandardCompare(b.entite.nom) == .orderedAscending
            }
            return (t, triees)
        }
    }

    /// Les corrections d'une entité, comme sur un document : elles valent pour tous les documents.
    private func menuCorrection(_ e: AnalyseCoffre.EntiteCoffre) -> some View {
        MenuSignalerErreur(entite: e.entite, analyse: analyse,
                           autreFiche: { autreFiche = e.entite }, memeQue: { memeQue = e.entite })
    }

    private func entete(_ t: TypeEntite, _ n: Int) -> some View {
        Label(tr(t.libelle) + " · \(n)", systemImage: t.symbole)
            .font(.headline)
            .foregroundStyle(t.couleur)
    }

    @ViewBuilder private var aucune: some View {
        ContentUnavailableView(tr("Aucune entité"), systemImage: "person.2",
                               description: Text(tr("Les rapports du coffre ne nomment encore personne.")))
    }

    @ViewBuilder private var liste: some View {
        if analyse.entites.isEmpty, analyse.etat == .fini {
            aucune
        } else {
            List {
                ForEach(groupes, id: \.type) { g in
                    Section {
                        ForEach(g.entites) { e in
                            NavigationLink(value: e) { LigneEntiteCoffre(entite: e) }
                                .contextMenu { menuCorrection(e) }
                        }
                    } header: {
                        entete(g.type, g.entites.count).textCase(nil)
                    }
                }
            }
            .listStyle(.plain)
            .searchable(text: $recherche, prompt: tr("Chercher un nom"))
        }
    }

    /// Des cartes de 170 à 240 points, la photo en grand. En largeur compacte, dès 150 points : le
    /// Duo replié en portrait n'en logeait qu'une par rangée, avec un vide à côté (Patrick,
    /// 29/10/2026 : « diminuer la taille pour en mettre 2 sur une ligne »).
    private var colonnes: [GridItem] {
        let etroit = tailleHorizontale == .compact
        return [GridItem(.adaptive(minimum: etroit ? 150 : 170, maximum: 240), spacing: etroit ? 14 : 16, alignment: .top)]
    }

    @ViewBuilder private var galerie: some View {
        if analyse.entites.isEmpty, analyse.etat == .fini {
            aucune
        } else {
            // Une seule grille, un genre par section, des cartes toutes de la même hauteur : une
            // grille par genre dans une pile paresseuse, aux cartes d'une ou deux lignes de nom,
            // corrigeait ses hauteurs estimées au défilement et ramenait la page vers le haut
            // (Patrick, 12/11/2026, sur le Duo : « La liste des entités ne permet pas de scroller :
            // elle change chaque fois et remonte »).
            ScrollView {
                LazyVGrid(columns: colonnes, alignment: .leading, spacing: 18) {
                    ForEach(groupes, id: \.type) { g in
                        Section {
                            ForEach(g.entites) { e in
                                NavigationLink(value: e) { CarteEntiteCoffre(entite: e) }
                                    .buttonStyle(.plain)
                                    .contextMenu { menuCorrection(e) }
                            }
                        } header: {
                            entete(g.type, g.entites.count)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, 8)
                        }
                    }
                }
                .padding(16)
            }
            .searchable(text: $recherche, prompt: tr("Chercher un nom"))
        }
    }

    @ViewBuilder private var carte: some View {
        let situees = analyse.situees.filter { genre == nil || $0.type == genre }
        if situees.isEmpty {
            ContentUnavailableView(tr("Aucun lieu situé"), systemImage: "map",
                                   description: Text(tr("Aucune entité du coffre n’a de position. Les fiches Wikidata déjà trouvées en donnent.")))
        } else {
            CarteWebView(cfg: AnalyseEntites.configurationCarte(situees),
                         surMarqueur: { nom in if let e = analyse.entite(nommee: nom) { chemin.append(e) } },
                         sousBoutonFermer: false)
                .overlay(alignment: .bottomLeading) {
                    Text(tr("%d lieux sur la carte", situees.count))
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .glassEffect(.regular, in: .capsule)
                        .padding(12)
                        .padding(.bottom, EntitesView.margeSources)
                }
        }
    }
}

/// « Wikidata complète … sur … » : seule à observer le progrès des fiches, pour que la galerie ne se
/// redessine pas à chaque réponse.
private struct MentionFichesCoffre: View {
    @ObservedObject private var progres = ProgresFichesCoffre.partage
    @ObservedObject private var loc = Localization.shared

    var body: some View {
        if let f = progres.valeur, !f.muet {
            Text("· " + tr("Wikidata complète %d sur %d…", f.fait, f.total))
        }
    }
}

/// Une carte de la galerie : la photo en grand, le nom, combien de documents, et ses mentions.
private struct CarteEntiteCoffre: View {
    let entite: AnalyseCoffre.EntiteCoffre

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            VignetteEntite(entite: entite.entite, taille: 170, rond: false)
                .overlay(alignment: .topTrailing) { PastilleMentions(n: entite.mentions).padding(6) }
                .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
            // Deux lignes réservées, même pour un nom court : toutes les cartes ont la même hauteur.
            Text(entite.entite.nom)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2, reservesSpace: true)
                .multilineTextAlignment(.leading)
            Text(tr("%d documents", entite.presences.count) + " · " + tr("depuis le %@", entite.premiere.dateCourte))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .contentShape(Rectangle())
    }
}

/// Une ligne : la vignette, le nom, combien de documents et depuis quand.
private struct LigneEntiteCoffre: View {
    let entite: AnalyseCoffre.EntiteCoffre

    var body: some View {
        HStack(spacing: 12) {
            VignetteEntite(entite: entite.entite, taille: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(entite.entite.nom).font(.body.weight(.medium)).lineLimit(1)
                Text(tr("%d documents", entite.presences.count) + " · "
                     + tr("depuis le %@", entite.premiere.dateCourte))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            PastilleMentions(n: entite.mentions)
        }
    }
}

/// Une entité du coffre : sa fiche, ses documents (du plus récent au plus ancien), et les noms qui
/// l'accompagnent le plus souvent.
private struct DetailEntiteCoffre: View {
    /// L'entité ouverte ; la fiche montre sa version courante dans l'analyse, une correction s'y
    /// voit aussitôt (Patrick, 1/12/2026 : la fiche gardait l'entité d'avant).
    let depart: AnalyseCoffre.EntiteCoffre
    var ouvrir: (String) -> Void
    /// 1.6 : la frise de l'entité ouvre un document sur une date.
    var ouvrirSur: (String, String) -> Void
    @ObservedObject private var analyse = AnalyseCoffre.partage
    private var entite: AnalyseCoffre.EntiteCoffre {
        analyse.entites.first { $0.id == depart.id } ?? depart
    }
    /// 1.6 : suivre ce nom (`NomsSuivis`).
    @ObservedObject private var suivis = NomsSuivis.partage
    @State private var notificationsRefusees = false
    @State private var autreFiche = false
    @State private var memeQue = false
    @Environment(\.dismiss) private var dismiss
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    VignetteEntite(entite: entite.entite, taille: 64)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tr(entite.entite.type.libelle)).font(.caption).foregroundStyle(.secondary)
                        if let d = entite.entite.description, !d.isEmpty {
                            Text(d).font(.subheadline)
                        }
                        Text(tr("Du %@ au %@",
                                entite.premiere.dateCourte,
                                entite.derniere.dateCourte))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                // L'article Wikipédia, dans le navigateur par défaut (1.6).
                if let qid = entite.entite.qid {
                    BoutonWikipedia(qid: qid, langueDocument: entite.presences.first.flatMap { analyse.indexLangue($0.document) })
                }
            }
            Section(tr("Documents") + " · \(entite.presences.count)") {
                ForEach(entite.presences) { p in
                    Button { ouvrir(AnalyseCoffre.idTrouve(p.document)) } label: {
                        // 1.6 : la vignette du document, comme dans le point de la semaine
                        // (Patrick, 1/12/2026).
                        HStack(spacing: 12) {
                            VignetteDocumentLigne(id: p.document, nom: p.nom)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.nom).lineLimit(2)
                                Text(p.date.dateCourte)
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            PastilleMentions(n: p.mentions)
                        }
                    }
                    .tint(.primary)
                }
            }
            // 1.6 : les dates des phrases qui la nomment (`FriseCoffre`).
            Section {
                NavigationLink {
                    FriseView(noms: [entite.entite.nom], ouvrir: ouvrirSur)
                        .navigationTitle(entite.entite.nom)
                } label: {
                    Label(tr("Frise chronologique"), systemImage: "calendar.day.timeline.left")
                }
            }
            let compagnons = analyse.compagnons(de: entite)
            if !compagnons.isEmpty {
                Section(tr("Souvent avec")) {
                    ForEach(compagnons, id: \.0.id) { autre, communs in
                        NavigationLink(value: autre) {
                            HStack(spacing: 12) {
                                VignetteEntite(entite: autre.entite, taille: 30)
                                Text(autre.entite.nom)
                                Spacer()
                                Text(tr("%d documents", communs)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(entite.entite.nom)
        // Les corrections, comme sur la fiche d'un document (1.5). Une entité retirée ou réunie à
        // une autre : retour à la galerie.
        .toolbar {
            // 1.6 : une notification quand un nouveau document cite ce nom.
            ToolbarItem(placement: .topBarTrailing) {
                let suivi = suivis.suit(entite)
                Button {
                    if ModeCoffre.courant == .client {
                        // Un appareil relié : les noms suivis vivent sur le Mac (1.6, build 223).
                        Task { notificationsRefusees = !(await suivis.basculerSurLeMac(entite)) }
                    } else if suivi { suivis.arreter(entite.id) } else {
                        Task { notificationsRefusees = !(await suivis.suivre(entite)) }
                    }
                } label: {
                    Label(suivi ? tr("Ne plus suivre") : tr("Suivre"),
                          systemImage: suivi ? "bell.fill" : "bell")
                }
                .labelStyle(.titleAndIcon)
                .tint(orange)
                .accessibilityHint(tr("Une notification quand un nouveau document cite ce nom."))
            }
            ToolbarItem(placement: .topBarTrailing) {
                MenuSignalerErreur(entite: entite.entite, analyse: analyse,
                                   autreFiche: { autreFiche = true }, memeQue: { memeQue = true },
                                   retiree: { dismiss() })
                    .labelStyle(.iconOnly)
                    .tint(orange)
            }
        }
        .sheet(isPresented: $autreFiche) { ChoixFicheView(entite: entite.entite, analyse: analyse) }
        .sheet(isPresented: $memeQue) { ChoixMemeEntiteView(entite: entite.entite, analyse: analyse, reunie: { dismiss() }) }
        .alert(tr("Notifications désactivées"), isPresented: $notificationsRefusees) {
            Button(tr("OK"), role: .cancel) {}
        } message: {
            Text(tr("Le nom est suivi : le point de la semaine montre ses nouveaux documents. Pour être averti, autorisez les notifications de md Viewer dans les Réglages."))
        }
    }
}
