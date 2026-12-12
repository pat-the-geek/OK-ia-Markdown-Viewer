import SwiftUI
import Charts

// Le panneau des statistiques d'un document (1.7).
//
// Patrick, 12/12/2026 : « Fais le panneau statistiques mais très visuel. Intégrer le nombre de
// révisions, le nombre d'auteurs, date de début et date de dernière → nombre de jours en travail ».
//
// De haut en bas : les mots et le temps de lecture en grand ; le texte en tuiles ; de quoi il est
// fait (un anneau) ; où sont les mots (une barre par section) ; la structure ; les objets ; le code
// avec les badges des langages ; la vie du document — révisions, auteurs avec leurs badges, du
// début à la dernière modification, et les jours d'écriture en barres.

/// La vie d'un document, tirée de son journal de révisions et des dates du fichier.
struct VieDocument {
    struct Auteur: Identifiable {
        var id: String
        var nom: String
        var famille: FamilleIA
        var revisions: Int
    }
    struct Jour: Identifiable {
        var id: String { "\(jour.timeIntervalSince1970)-\(auteur)" }
        var jour: Date
        var auteur: String
        var revisions: Int
    }

    var revisions = 0
    var auteurs: [Auteur] = []
    var debut: Date?
    var debutEstCreation = false
    var derniere: Date?
    var joursDeTravail = 0
    var joursEcriture = 0
    var parJour: [Jour] = []
    var ajoutees = 0
    var retirees = 0
    var tronque = false

    init(journal: RevisionsDocument.Journal?, creation: Date?, modification: Date?) {
        let liste = journal?.revisions ?? []
        revisions = liste.count
        tronque = liste.count >= RevisionsDocument.maximum
        var parAuteur: [String: Auteur] = [:]
        var ordre: [String] = []
        let cal = Calendar.current
        var jours: [String: [Date: Int]] = [:]
        var joursVus = Set<Date>()
        for r in liste {
            let (cle, nom, famille) = Self.auteur(r)
            if parAuteur[cle] == nil { ordre.append(cle); parAuteur[cle] = Auteur(id: cle, nom: nom, famille: famille, revisions: 0) }
            parAuteur[cle]?.revisions += 1
            let j = cal.startOfDay(for: r.debut)
            jours[nom, default: [:]][j, default: 0] += 1
            joursVus.insert(j)
            ajoutees += r.ajoutees ?? 0
            retirees += r.retirees ?? 0
        }
        auteurs = ordre.compactMap { parAuteur[$0] }.sorted { $0.revisions > $1.revisions }
        parJour = jours.flatMap { a, js in js.map { Jour(jour: $0.key, auteur: a, revisions: $0.value) } }
            .sorted { $0.jour < $1.jour }
        joursEcriture = joursVus.count

        let premiere = liste.map(\.debut).min()
        if let c = creation, premiere.map({ c < $0 }) ?? true { debut = c; debutEstCreation = true } else { debut = premiere }
        derniere = [liste.map(\.fin).max(), modification].compactMap { $0 }.max()
        if let d = debut, let f = derniere {
            joursDeTravail = (cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: f)).day ?? 0) + 1
        }
    }

    /// Une personne par auteur : vous, sur tous vos appareils ; chaque assistant par son nom.
    static func auteur(_ r: RevisionsDocument.Revision) -> (String, String, FamilleIA) {
        switch r.qui {
        case .vous, .appareil: return ("vous", tr("Vous"), FamilleIA.personne)
        case .externe: return ("externe", tr("Hors de md Viewer"), FamilleIA.externe)
        case .assistant:
            let nom = r.nom.flatMap { $0.isEmpty ? nil : RevisionsView.nomAssistant($0) } ?? tr("Un assistant")
            return ("ia:" + nom.lowercased(), nom, FamilleIA.de(r.nom))
        }
    }
}

struct StatistiquesView: View {
    let texte: String
    var url: URL?
    /// Le texte sélectionné dans l'éditeur, s'il y en a un.
    var selection: String?

    @Environment(\.dismiss) private var fermer
    @State private var stats: StatistiquesDocument?
    @State private var statsSelection: StatistiquesDocument?
    @State private var vie: VieDocument?
    @State private var montre = false

    private var locale: Locale { Localization.shared.locale }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let s = stats {
                    VStack(spacing: 16) {
                        if let sel = statsSelection { carteSelection(sel) }
                        enTete(s)
                        carteTexte(s)
                        if s.mots > 0 { carteComposition(s) }
                        if s.sections.count >= 2 { carteSections(s) }
                        carteStructure(s)
                        carteObjets(s)
                        if !s.code.isEmpty { carteCode(s) }
                        if let vie { carteVie(vie) }
                    }
                    .padding(16)
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 80)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(tr("Statistiques"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Fermer")) { fermer() } }
            }
        }
        .task { await charger() }
    }

    private func charger() async {
        let t = texte, sel = selection
        let (s, ss) = await Task.detached(priority: .userInitiated) {
            (CalculStatistiques.calculer(t), sel.flatMap { $0.isEmpty ? nil : CalculStatistiques.calculer($0) })
        }.value
        var v: VieDocument?
        if let u = url, u.isFileURL {
            let racine = VaultStore.partage.resolveFolder()
            let (lu, creation) = await Task.detached(priority: .utility) {
                (RevisionsFichier.lire(u, racine: racine), RevisionsFichier.creation(u, racine: racine))
            }.value
            v = VieDocument(journal: lu.journal, creation: creation, modification: lu.date)
        }
        stats = s
        statsSelection = ss
        vie = v
        withAnimation(.smooth(duration: 0.9).delay(0.1)) { montre = true }
    }

    // MARK: - En tête : les mots, le temps

    private func enTete(_ s: StatistiquesDocument) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(tr("Mots"), systemImage: "text.word.spacing")
                .font(.subheadline.weight(.semibold))
                .opacity(0.9)
            Text(nombre(montre ? s.mots : 0))
                .font(.system(size: 60, weight: .heavy, design: .rounded))
                .contentTransition(.numericText(value: Double(montre ? s.mots : 0)))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
            HStack(spacing: 8) {
                pastille("book.fill", tr("%@ de lecture", duree(s.minutesLecture)))
                pastille("waveform", tr("%@ à voix haute", duree(s.minutesParole)))
            }
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(LinearGradient(colors: [Color(hexStat: 0xF5A623), Color(hexStat: 0xE5487D), Color(hexStat: 0x8E5CF7)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(alignment: .topTrailing) {
                    Text("Aa")
                        .font(.system(size: 150, weight: .black, design: .serif))
                        .foregroundStyle(.white.opacity(0.11))
                        .offset(x: 14, y: -26)
                }
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .shadow(color: Color(hexStat: 0xE5487D).opacity(0.35), radius: 14, y: 8)
        }
    }

    private func pastille(_ symbole: String, _ texte: String) -> some View {
        Label(texte, systemImage: symbole)
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(.white.opacity(0.2), in: Capsule())
    }

    private func carteSelection(_ s: StatistiquesDocument) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "highlighter")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Color.accentColor.gradient, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("Sélection")).font(.subheadline.weight(.semibold))
                Text(tr("%@ mots · %@ phrases · %@ caractères", nombre(s.mots), nombre(s.phrases), nombre(s.caracteres)))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    // MARK: - Le texte

    private func carteTexte(_ s: StatistiquesDocument) -> some View {
        carte(tr("Le texte"), "textformat", .blue) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                tuile(s.caracteres, tr("Caractères"), "character", .blue)
                tuile(s.caracteresSansEspaces, tr("Sans les espaces"), "character.cursor.ibeam", .indigo)
                tuile(s.phrases, tr("Phrases"), "text.quote", .purple)
                tuile(s.paragraphes, tr("Paragraphes"), "paragraphsign", .pink)
                tuile(s.lignes, tr("Lignes"), "list.number", .orange)
                tuile(s.motsDifferents, tr("Mots différents"), "textformat.abc", .teal)
            }
            if s.phrases > 0 { jaugePhrase(s.motsParPhrase) }
        }
    }

    /// La longueur moyenne d'une phrase : verte jusqu'à 20 mots, orange au-delà, rouge après 30.
    private func jaugePhrase(_ m: Double) -> some View {
        let couleur: Color = m <= 20 ? .green : m <= 30 ? .orange : .red
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(tr("Mots par phrase")).font(.subheadline.weight(.medium))
                Spacer()
                Text(m.formatted(.number.precision(.fractionLength(0...1)).locale(locale)))
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(couleur)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: [.green, .yellow, .orange, .red], startPoint: .leading, endPoint: .trailing))
                        .opacity(0.25)
                    Capsule().fill(LinearGradient(colors: [.green, couleur], startPoint: .leading, endPoint: .trailing))
                        .frame(width: g.size.width * (montre ? min(1, m / 40) : 0))
                }
            }
            .frame(height: 10)
            Text(m <= 20 ? tr("Des phrases courtes : le texte se lit facilement.")
                 : m <= 30 ? tr("Des phrases moyennes.") : tr("Des phrases longues : en couper quelques-unes ?"))
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(.top, 6)
    }

    // MARK: - De quoi il est fait

    private struct Part: Identifiable {
        var id: String { nom }
        let nom: String
        let mots: Int
        let couleur: Color
    }

    private func carteComposition(_ s: StatistiquesDocument) -> some View {
        let parts = [
            Part(nom: tr("Paragraphes"), mots: s.motsParagraphes, couleur: Color(hexStat: 0x3B8CF6)),
            Part(nom: tr("Listes"), mots: s.motsListes, couleur: Color(hexStat: 0x34C3A8)),
            Part(nom: tr("Titres"), mots: s.motsTitres, couleur: Color(hexStat: 0xF5A623)),
            Part(nom: tr("Tableaux"), mots: s.motsTableaux, couleur: Color(hexStat: 0x8E5CF7)),
            Part(nom: tr("Citations"), mots: s.motsCitations, couleur: Color(hexStat: 0xE5487D)),
        ].filter { $0.mots > 0 }
        let total = max(1, parts.reduce(0) { $0 + $1.mots })
        return carte(tr("De quoi il est fait"), "chart.pie.fill", .pink) {
            HStack(spacing: 20) {
                Chart(parts) { p in
                    SectorMark(angle: .value("Mots", montre ? p.mots : (p.id == parts.first?.id ? 1 : 0)),
                               innerRadius: .ratio(0.62), angularInset: 1.5)
                        .cornerRadius(5)
                        .foregroundStyle(p.couleur.gradient)
                }
                .chartLegend(.hidden)
                .frame(width: 140, height: 140)
                .overlay {
                    VStack(spacing: 0) {
                        Text(pourcent(parts.first?.mots ?? 0, total)).font(.title3.weight(.bold).monospacedDigit())
                        Text(parts.first?.nom ?? "").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .frame(width: 80)
                }
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(parts) { p in
                        HStack(spacing: 8) {
                            Circle().fill(p.couleur.gradient).frame(width: 10, height: 10)
                            Text(p.nom).font(.subheadline)
                            Spacer(minLength: 4)
                            Text(pourcent(p.mots, total)).font(.subheadline.weight(.semibold).monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Où sont les mots

    private func carteSections(_ s: StatistiquesDocument) -> some View {
        var vus: [String: Int] = [:]
        let liste = s.sections.prefix(14).map { sec -> (String, Int) in
            var t = sec.titre.isEmpty ? tr("Avant le premier titre") : sec.titre
            if t.count > 32 { t = String(t.prefix(30)) + "…" }
            vus[t, default: 0] += 1
            if let n = vus[t], n > 1 { t += " (\(n))" }
            return (t, sec.mots)
        }
        let reste = s.sections.count - liste.count
        return carte(tr("Où sont les mots"), "chart.bar.xaxis", .orange) {
            let plus = Double(liste.map(\.1).max() ?? 1)
            VStack(spacing: 10) {
                ForEach(Array(liste.enumerated()), id: \.offset) { _, sec in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(sec.0).font(.subheadline).lineLimit(1)
                            Spacer(minLength: 8)
                            Text(nombre(sec.1)).font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(.secondary)
                        }
                        GeometryReader { g in
                            Capsule()
                                .fill(LinearGradient(colors: [Color(hexStat: 0xF5A623), Color(hexStat: 0xE5487D)],
                                                     startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(6, g.size.width * (montre ? Double(sec.1) / max(1, plus) : 0)))
                        }
                        .frame(height: 8)
                    }
                }
            }
            if reste > 0 {
                Text(tr("Et %d autres sections.", reste)).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - La structure

    private func carteStructure(_ s: StatistiquesDocument) -> some View {
        carte(tr("La structure"), "list.bullet.indent", .teal) {
            if s.titres.contains(where: { $0 > 0 }) {
                HStack(spacing: 8) {
                    ForEach(0..<6, id: \.self) { i in
                        if s.titres[i] > 0 {
                            VStack(spacing: 2) {
                                Text("H\(i + 1)").font(.caption.weight(.heavy).monospaced())
                                Text(nombre(s.titres[i])).font(.title3.weight(.bold).monospacedDigit())
                            }
                            .foregroundStyle(.white)
                            .frame(minWidth: 48)
                            .padding(.vertical, 8)
                            .background(Color.teal.opacity(1 - Double(i) * 0.12).gradient,
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            if s.taches > 0 {
                HStack(spacing: 14) {
                    Gauge(value: montre ? Double(s.tachesFaites) : 0, in: 0...Double(s.taches)) {
                        EmptyView()
                    } currentValueLabel: {
                        Text("\(s.tachesFaites)/\(s.taches)").font(.caption.weight(.bold).monospacedDigit())
                    }
                    .gaugeStyle(.accessoryCircularCapacity)
                    .tint(.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("Tâches")).font(.subheadline.weight(.semibold))
                        Text(s.tachesFaites == s.taches ? tr("Toutes faites.")
                             : tr("%d faites, %d à faire", s.tachesFaites, s.taches - s.tachesFaites))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    tuile(s.elementsDeListe, tr("Éléments de liste"), "list.bullet", .teal)
                    tuile(s.citations, tr("Citations"), "quote.opening", .pink)
                    if s.encadres > 0 { tuile(s.encadres, tr("Encadrés"), "exclamationmark.bubble.fill", .orange) }
                    if s.notes > 0 { tuile(s.notes, tr("Notes"), "note.text", .brown) }
            }
        }
    }

    // MARK: - Les objets

    private func carteObjets(_ s: StatistiquesDocument) -> some View {
        let objets: [(Int, String, String, Color)] = [
            (s.tableaux, tr("Tableaux"), "tablecells.fill", .purple),
            (s.images, tr("Images"), "photo.fill", .green),
            (s.illustrationsSVG, tr("Illustrations SVG"), "scribble.variable", .mint),
            (s.liens, tr("Liens"), "link", .blue),
            (s.diagrammes, tr("Diagrammes"), "flowchart.fill", .pink),
            (s.cartes, tr("Cartes"), "map.fill", .teal),
            (s.formules, tr("Formules"), "function", .indigo),
            (s.diapositives >= 2 ? s.diapositives : 0, tr("Diapositives"), "rectangle.on.rectangle", .orange),
            (s.code.reduce(0) { $0 + $1.blocs }, tr("Blocs de code"), "curlybraces", .gray),
        ]
        let presents = objets.filter { $0.0 > 0 }
        return carte(tr("Les objets"), "square.on.square.fill", .purple) {
            if presents.isEmpty {
                Text(tr("Que du texte : ni tableau, ni image, ni lien.")).font(.subheadline).foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    ForEach(presents, id: \.1) { o in tuile(o.0, o.1, o.2, o.3) }
                }
            }
        }
    }

    // MARK: - Le code

    private func carteCode(_ s: StatistiquesDocument) -> some View {
        carte(tr("Le code"), "chevron.left.forwardslash.chevron.right", .gray) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 10)], spacing: 10) {
                ForEach(s.code, id: \.etiquette) { c in
                    let l = LangageCode.de(etiquette: c.etiquette)
                    HStack(spacing: 10) {
                        BadgeLangage(langage: l ?? .texte, taille: 40)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(l?.nom ?? c.etiquette).font(.subheadline.weight(.semibold)).lineLimit(1)
                            Text((c.blocs == 1 ? tr("1 bloc") : tr("%@ blocs", nombre(c.blocs))) + " · "
                                 + (c.lignes == 1 ? tr("1 ligne") : tr("%@ lignes", nombre(c.lignes))))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
    }

    // MARK: - La vie du document

    private func carteVie(_ v: VieDocument) -> some View {
        carte(tr("La vie du document"), "clock.arrow.circlepath", .orange) {
            HStack(spacing: 10) {
                grandChiffre(v.revisions, tr("Révisions"), [Color(hexStat: 0xF5A623), Color(hexStat: 0xFA520F)])
                grandChiffre(v.auteurs.count, tr("Auteurs"), [Color(hexStat: 0x8E5CF7), Color(hexStat: 0x3B8CF6)])
                grandChiffre(v.joursDeTravail, tr("Jours de travail"), [Color(hexStat: 0x34C3A8), Color(hexStat: 0x0B6E78)])
            }
            if let d = v.debut, let f = v.derniere { frise(v, d, f) }
            if !v.auteurs.isEmpty { auteurs(v) }
            if v.revisions > 0 { activite(v) }
            if v.ajoutees + v.retirees > 0 {
                HStack(spacing: 14) {
                    Label(tr("+%@ lignes", nombre(v.ajoutees)), systemImage: "plus.circle.fill").foregroundStyle(.green)
                    Label(tr("−%@ lignes", nombre(v.retirees)), systemImage: "minus.circle.fill").foregroundStyle(.red)
                    Spacer()
                }
                .font(.subheadline.weight(.semibold).monospacedDigit())
            }
            if v.revisions == 0 {
                Text(tr("Aucune révision pour l’instant : chaque écriture, la vôtre ou celle d’un assistant, s’inscrira ici."))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if v.tronque {
                Text(tr("md Viewer garde les %d dernières révisions : les plus anciennes ne sont plus comptées.", RevisionsDocument.maximum))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func grandChiffre(_ n: Int, _ libelle: String, _ couleurs: [Color]) -> some View {
        VStack(spacing: 2) {
            Text(nombre(montre ? n : 0))
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .contentTransition(.numericText(value: Double(montre ? n : 0)))
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(libelle).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).opacity(0.9)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(LinearGradient(colors: couleurs, startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// Du début à la dernière modification, et le nombre de jours entre les deux.
    private func frise(_ v: VieDocument, _ d: Date, _ f: Date) -> some View {
        VStack(spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                Circle().fill(Color(hexStat: 0x34C3A8)).frame(width: 12, height: 12)
                ZStack {
                    Capsule().fill(LinearGradient(colors: [Color(hexStat: 0x34C3A8), Color(hexStat: 0xF5A623)],
                                                  startPoint: .leading, endPoint: .trailing))
                        .frame(height: 5)
                        .scaleEffect(x: montre ? 1 : 0, anchor: .leading)
                    Text(v.joursDeTravail <= 1 ? tr("1 jour") : tr("%d jours", v.joursDeTravail))
                        .font(.caption.weight(.bold).monospacedDigit())
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                        .overlay(Capsule().strokeBorder(.secondary.opacity(0.3)))
                }
                Circle().fill(Color(hexStat: 0xF5A623)).frame(width: 12, height: 12)
            }
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(tr("Début")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text(date(d)).font(.subheadline.weight(.semibold))
                    Text(v.debutEstCreation ? tr("création du fichier") : tr("première révision"))
                        .font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text(tr("Dernière modification")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text(date(f)).font(.subheadline.weight(.semibold))
                    if v.joursEcriture > 0 {
                        Text(v.joursEcriture == 1 ? tr("1 jour d’écriture") : tr("%d jours d’écriture", v.joursEcriture))
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func auteurs(_ v: VieDocument) -> some View {
        let max = Double(v.auteurs.first?.revisions ?? 1)
        return VStack(spacing: 10) {
            ForEach(v.auteurs) { a in
                HStack(spacing: 10) {
                    BadgeIA(famille: a.famille, taille: 30)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(a.nom).font(.subheadline.weight(.semibold)).lineLimit(1)
                            Spacer()
                            Text(a.revisions == 1 ? tr("1 révision") : tr("%d révisions", a.revisions))
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        GeometryReader { g in
                            Capsule()
                                .fill(LinearGradient(colors: a.famille.couleurs, startPoint: .leading, endPoint: .trailing))
                                .frame(width: max > 0 ? g.size.width * (montre ? Double(a.revisions) / max : 0) : 0)
                        }
                        .frame(height: 6)
                    }
                }
            }
        }
    }

    /// Les révisions jour par jour, une couleur par auteur.
    private func activite(_ v: VieDocument) -> some View {
        let noms = v.auteurs.map(\.nom)
        let couleurs = v.auteurs.map { $0.famille.couleurs.first ?? .gray }
        return VStack(alignment: .leading, spacing: 6) {
            Text(tr("Révisions par jour")).font(.subheadline.weight(.medium))
            Chart(v.parJour) { j in
                BarMark(x: .value("Jour", j.jour, unit: .day), y: .value("Révisions", montre ? j.revisions : 0))
                    .foregroundStyle(by: .value("Auteur", j.auteur))
                    .cornerRadius(3)
            }
            .chartForegroundStyleScale(domain: noms, range: couleurs)
            .chartLegend(.hidden)
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated).locale(locale))
                }
            }
            .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) }
            .frame(height: 130)
        }
        .padding(.top, 4)
    }

    // MARK: - Briques

    private func carte<C: View>(_ titre: String, _ symbole: String, _ couleur: Color, @ViewBuilder _ contenu: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: symbole)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(couleur.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text(titre).font(.headline)
            }
            contenu()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func tuile(_ n: Int, _ libelle: String, _ symbole: String, _ couleur: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbole)
                .font(.callout.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(couleur.gradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 0) {
                Text(nombre(montre ? n : 0))
                    .font(.title3.weight(.bold).monospacedDigit())
                    .contentTransition(.numericText(value: Double(montre ? n : 0)))
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text(libelle).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func nombre(_ n: Int) -> String { n.formatted(.number.locale(locale)) }

    private func pourcent(_ n: Int, _ total: Int) -> String {
        (Double(n) / Double(max(1, total))).formatted(.percent.precision(.fractionLength(0)).locale(locale))
    }

    private func date(_ d: Date) -> String {
        d.formatted(.dateTime.locale(locale).day().month(.abbreviated).year())
    }

    /// « 6 min », « 1 h 5 min » ; une minute au moins.
    private func duree(_ minutes: Double) -> String {
        let minutes = max(1, minutes)
        let f = DateComponentsFormatter()
        var cal = Calendar(identifier: .gregorian)
        cal.locale = locale
        f.calendar = cal
        f.unitsStyle = .short
        f.allowedUnits = minutes >= 60 ? [.hour, .minute] : [.minute]
        return f.string(from: (minutes.rounded()) * 60) ?? "\(Int(minutes.rounded())) min"
    }
}

private extension Color {
    init(hexStat v: UInt32) {
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
