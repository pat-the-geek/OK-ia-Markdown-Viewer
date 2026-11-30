import SwiftUI

/// 1.6 — La frise chronologique (`FriseCoffre`) : pour tout le coffre (une vue de l'analyse du
/// coffre) ou pour une entité (depuis sa fiche). À venir, les plus proches d'abord ; passé, les plus
/// récents d'abord ; groupés par mois. Toucher un événement ouvre son document sur cette date.
struct FriseView: View {
    /// Les noms d'une entité : seules les phrases qui la nomment (nil : tout le coffre).
    var noms: [String]? = nil
    /// Ouvre un document (identifiant de la recherche) et y cherche le texte donné.
    var ouvrir: (String, String) -> Void
    @ObservedObject private var recherche = RechercheCoffre.partage
    @ObservedObject private var loc = Localization.shared
    @State private var evenements: [FriseCoffre.Evenement] = []
    @State private var lu = false
    @State private var sens: Sens = .aVenir
    @State private var sensChoisi = false
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    enum Sens: Hashable { case aVenir, passe }

    private struct Groupe: Identifiable {
        let id: String
        let titre: String
        let evenements: [FriseCoffre.Evenement]
    }

    var body: some View {
        let debutDuJour = Calendar.current.startOfDay(for: Date())
        let aVenir = evenements.filter { $0.date >= debutDuJour }
        let passes = evenements.filter { $0.date < debutDuJour }.reversed()
        let visibles = sens == .aVenir ? Array(aVenir) : Array(passes)
        List {
            Section {
                Picker(tr("Période"), selection: $sens) {
                    Text(tr("À venir · %d", aVenir.count)).tag(Sens.aVenir)
                    Text(tr("Passé · %d", passes.count)).tag(Sens.passe)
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
            } else if visibles.isEmpty {
                ContentUnavailableView(sens == .aVenir ? tr("Rien à venir") : tr("Rien dans le passé"),
                                       systemImage: "calendar",
                                       description: Text(tr("Aucune date n’est citée dans ces documents.")))
            } else {
                ForEach(grouper(visibles)) { g in
                    Section(g.titre) {
                        ForEach(g.evenements) { e in ligne(e) }
                    }
                }
            }
        }
        .task {
            await recherche.aJour(secondes: 60)
            let documents = Array(recherche.documents.values)
            let noms = self.noms
            let tous = await Task.detached(priority: .userInitiated) { () -> [FriseCoffre.Evenement] in
                let e = FriseCoffre.evenements(documents)
                return noms.map { FriseCoffre.filtrer(e, noms: $0) } ?? e
            }.value
            evenements = tous
            lu = true
            // Rien à venir : le passé d'emblée.
            if !sensChoisi, !tous.contains(where: { $0.date >= debutDuJour }) { sens = .passe }
        }
        .onChange(of: sens) { _, _ in sensChoisi = true }
    }

    /// Par mois ; une année seule (« en 2019 ») a son propre groupe.
    private func grouper(_ liste: [FriseCoffre.Evenement]) -> [Groupe] {
        let calendrier = Calendar(identifier: .gregorian)
        var groupes: [Groupe] = []
        var courant: (cle: String, titre: String, liste: [FriseCoffre.Evenement])?
        for e in liste {
            let c = calendrier.dateComponents([.year, .month], from: e.date)
            let cle = e.precision == .annee ? "\(c.year ?? 0)" : "\(c.year ?? 0)-\(c.month ?? 0)"
            let titre = e.precision == .annee ? e.libelleDate
                : e.date.formatted(.dateTime.month(.wide).year().locale(loc.locale)).capitalized(with: loc.locale)
            if courant?.cle == cle {
                courant?.liste.append(e)
            } else {
                if let c = courant { groupes.append(Groupe(id: c.cle + "|\(groupes.count)", titre: c.titre, evenements: c.liste)) }
                courant = (cle, titre, [e])
            }
        }
        if let c = courant { groupes.append(Groupe(id: c.cle + "|\(groupes.count)", titre: c.titre, evenements: c.liste)) }
        return groupes
    }

    private func ligne(_ e: FriseCoffre.Evenement) -> some View {
        Button { ouvrir(e.document, e.texteDate) } label: {
            HStack(alignment: .top, spacing: 12) {
                Text(e.libelleDate)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(orange)
                    .frame(width: 112, alignment: .leading)
                VStack(alignment: .leading, spacing: 4) {
                    Text(surligne(e))
                        .font(.callout)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    let noms = entites(e)
                    Text(([e.titre] + (noms.isEmpty ? [] : [noms.joined(separator: ", ")])).joined(separator: " · "))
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

    /// La phrase, la date en gras.
    private func surligne(_ e: FriseCoffre.Evenement) -> AttributedString {
        var a = AttributedString(e.phrase)
        if let r = a.range(of: e.texteDate) { a[r].inlinePresentationIntent = .stronglyEmphasized }
        return a
    }

    /// Les entités de l'analyse du coffre que la phrase nomme (quatre au plus).
    private func entites(_ e: FriseCoffre.Evenement) -> [String] {
        let rapport = e.document.hasPrefix("coffre:") ? String(e.document.dropFirst("coffre:".count)) : e.document
        guard let doc = AnalyseCoffre.partage.index[rapport] else { return [] }
        let phrase = FriseCoffre.plier(e.phrase)
        var vus = Set<String>()
        return doc.entites.filter { !$0.source }
            .map(\.nom)
            .filter { phrase.contains(FriseCoffre.plier($0)) && vus.insert($0).inserted }
            .prefix(4).map { $0 }
    }
}
