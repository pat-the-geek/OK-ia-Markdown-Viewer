import SwiftUI

/// 1.6 — La frise chronologique (`FriseCoffre`) : pour tout le coffre (une vue de l'analyse du
/// coffre) ou pour une entité (depuis sa fiche). À venir, les plus proches d'abord ; passé, les plus
/// récents d'abord ; groupés par mois. Toucher un événement ouvre son document sur cette date.
struct FriseView: View {
    /// Les noms d'une entité : seules les phrases qui la nomment (nil : tout le coffre).
    var noms: [String]? = nil
    /// Ouvre un document (identifiant de la recherche) et y cherche le texte donné.
    var ouvrir: (String, String) -> Void
    @ObservedObject private var loc = Localization.shared
    @State private var evenements: [FriseCoffre.Evenement] = []
    /// Les lignes prêtes à afficher, groupées par mois : calculées une fois, hors du fil principal.
    @State private var aVenir: [Groupe] = []
    @State private var passes: [Groupe] = []
    @State private var lu = false
    @State private var sens: Sens = .aVenir
    @State private var sensChoisi = false
    /// Combien d'événements montrer : les suivants sur demande.
    @State private var montres = FriseView.parPage
    private static let parPage = 150
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    enum Sens: Hashable { case aVenir, passe }

    /// Une ligne de la frise, toute prête : la date écrite, la phrase (date en gras), le document et
    /// les noms de la phrase. Rien ne se recalcule à l'affichage — avec un millier d'événements, le
    /// passage de « À venir » à « Passé » collait (Patrick, 30/11/2026 : « Quand je presse sur passé
    /// ça colle »).
    struct Ligne: Identifiable, Sendable {
        let id: String
        let libelle: String
        let phrase: AttributedString
        let sousTitre: String
        let document: String
        let texteDate: String
    }

    struct Groupe: Identifiable, Sendable {
        let id: String
        let titre: String
        var lignes: [Ligne]
    }

    var body: some View {
        let groupes = sens == .aVenir ? aVenir : passes
        let total = groupes.reduce(0) { $0 + $1.lignes.count }
        // La liste seule change d'identité avec le sens ; le chargement, lui, ne se relance pas.
        VStack(spacing: 0) {
        List {
            Section {
                Picker(tr("Période"), selection: $sens) {
                    Text(tr("À venir · %d", aVenir.reduce(0) { $0 + $1.lignes.count })).tag(Sens.aVenir)
                    Text(tr("Passé · %d", passes.reduce(0) { $0 + $1.lignes.count })).tag(Sens.passe)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            } footer: {
                Text(tr("Les dates citées dans les documents, avec leur phrase. « Hier » ou « le 12 mars » se comptent depuis la date du document."))
            }
            if !lu {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(tr("Lecture des dates…")).foregroundStyle(.secondary)
                }
            } else if total == 0 {
                ContentUnavailableView(sens == .aVenir ? tr("Rien à venir") : tr("Rien dans le passé"),
                                       systemImage: "calendar",
                                       description: Text(tr("Aucune date n’est citée dans ces documents.")))
            } else {
                ForEach(Self.tronques(groupes, a: montres)) { g in
                    Section(g.titre) {
                        ForEach(g.lignes) { l in ligne(l) }
                    }
                }
                if total > montres {
                    Button(tr("Voir les %d autres", min(total - montres, Self.parPage * 2))) { montres += Self.parPage * 2 }
                        .tint(orange)
                }
            }
        }
        // Un autre sens : une liste neuve, pas la comparaison animée de deux listes de mille lignes.
        .id(sens)
        }
        .task {
            // La dernière frise tout de suite ; la mise à jour arrive sans roue.
            if let garde = MemoireFrise.partage.derniere(noms: noms) { await montrer(garde) }
            let tous = await MemoireFrise.partage.calculer(noms: noms)
            guard !Task.isCancelled, !lu || tous != evenements else { return }
            await montrer(tous)
        }
        .onChange(of: sens) { _, _ in sensChoisi = true; montres = Self.parPage }
    }

    /// Les premiers groupes, jusqu'à `n` lignes en tout.
    private static func tronques(_ groupes: [Groupe], a n: Int) -> [Groupe] {
        var reste = n
        var sortie: [Groupe] = []
        for var g in groupes where reste > 0 {
            if g.lignes.count > reste { g.lignes = Array(g.lignes.prefix(reste)) }
            reste -= g.lignes.count
            sortie.append(g)
        }
        return sortie
    }

    private func montrer(_ tous: [FriseCoffre.Evenement]) async {
        let debutDuJour = Calendar.current.startOfDay(for: Date())
        let locale = loc.locale
        // Les noms de chaque document de l'analyse, pour la ligne de chaque événement.
        let nomsParDocument = Dictionary(AnalyseCoffre.partage.index.map { ($0.key, $0.value.entites.filter { !$0.source }.map(\.nom)) },
                                         uniquingKeysWith: { a, _ in a })
        let (venir, passe) = await Task.detached(priority: .userInitiated) { () -> ([Groupe], [Groupe]) in
            let lignes = { (liste: [FriseCoffre.Evenement]) in Self.grouper(liste, locale: locale, noms: nomsParDocument) }
            return (lignes(tous.filter { $0.date >= debutDuJour }), lignes(tous.filter { $0.date < debutDuJour }.reversed()))
        }.value
        evenements = tous
        aVenir = venir
        passes = passe
        lu = true
        // Rien à venir : le passé d'emblée.
        if !sensChoisi, venir.isEmpty { sens = .passe }
    }

    /// Par mois ; une année seule (« en 2019 ») a son propre groupe.
    nonisolated private static func grouper(_ liste: [FriseCoffre.Evenement], locale: Locale,
                                            noms: [String: [String]]) -> [Groupe] {
        let calendrier = Calendar(identifier: .gregorian)
        var groupes: [Groupe] = []
        var courant: (cle: String, titre: String, liste: [Ligne])?
        for e in liste {
            let c = calendrier.dateComponents([.year, .month], from: e.date)
            let cle = e.precision == .annee ? "\(c.year ?? 0)" : "\(c.year ?? 0)-\(c.month ?? 0)"
            let l = ligne(e, locale: locale, noms: noms)
            if courant?.cle == cle {
                courant?.liste.append(l)
            } else {
                if let c = courant { groupes.append(Groupe(id: c.cle + "|\(groupes.count)", titre: c.titre, lignes: c.liste)) }
                let titre = e.precision == .annee ? l.libelle
                    : e.date.formatted(.dateTime.month(.wide).year().locale(locale)).capitalized(with: locale)
                courant = (cle, titre, [l])
            }
        }
        if let c = courant { groupes.append(Groupe(id: c.cle + "|\(groupes.count)", titre: c.titre, lignes: c.liste)) }
        return groupes
    }

    nonisolated private static func ligne(_ e: FriseCoffre.Evenement, locale: Locale, noms: [String: [String]]) -> Ligne {
        let libelle = e.precision == .annee
            ? String(Calendar(identifier: .gregorian).component(.year, from: e.date))
            : e.date.formatted(.dateTime.day().month(.wide).year().locale(locale))
        // La phrase, la date en gras.
        var a = AttributedString(e.phrase)
        if let r = a.range(of: e.texteDate) { a[r].inlinePresentationIntent = .stronglyEmphasized }
        // Les entités de l'analyse du coffre que la phrase nomme (quatre au plus).
        let rapport = e.document.hasPrefix("coffre:") ? String(e.document.dropFirst("coffre:".count)) : e.document
        let phrase = FriseCoffre.plier(e.phrase)
        var vus = Set<String>()
        let cites = (noms[rapport] ?? []).filter { phrase.contains(FriseCoffre.plier($0)) && vus.insert($0).inserted }.prefix(4)
        let sousTitre = ([e.titre] + (cites.isEmpty ? [] : [cites.joined(separator: ", ")])).joined(separator: " · ")
        return Ligne(id: e.id, libelle: libelle, phrase: a, sousTitre: sousTitre, document: e.document, texteDate: e.texteDate)
    }

    private func ligne(_ l: Ligne) -> some View {
        Button { ouvrir(l.document, l.texteDate) } label: {
            HStack(alignment: .top, spacing: 12) {
                Text(l.libelle)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(orange)
                    .frame(width: 112, alignment: .leading)
                VStack(alignment: .leading, spacing: 4) {
                    Text(l.phrase)
                        .font(.callout)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(l.sousTitre)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
