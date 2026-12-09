import SwiftUI

/// 1.7 (1 bis) — Une diapositive du plan : son rang dans le fichier (`nil` : ajoutée), son titre et
/// son état masqué, tels que le diaporama les lit (`OKIA_PRESENT.plan()`).
struct ElementPlan: Identifiable, Hashable {
    let id = UUID()
    var source: Int?
    var titre: String
    var masquee: Bool
}

/// Le plan ouvert, pour la feuille.
struct PlanEnCours: Identifiable {
    let id = UUID()
    let elements: [ElementPlan]
}

/// 1.7 (1 bis) — Le plan des diapositives, modifiable (TACHES-1.7, « L'éditeur de présentations ») :
/// glisser pour réordonner, dupliquer, masquer, supprimer, ajouter après. Depuis la vue d'ensemble
/// du diaporama, « Modifier le plan ». Le fichier ne change qu'à « Enregistrer » : le diaporama le
/// réécrit avec son propre découpage (`appliquerPlan`), l'app l'enregistre.
struct PlanDiapositivesView: View {
    let depart: [ElementPlan]
    var enregistrer: ([ElementPlan]) -> Void
    @State private var elements: [ElementPlan] = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(elements.enumerated()), id: \.element.id) { rang, e in
                    ligne(e, rang: rang)
                }
                .onMove { elements.move(fromOffsets: $0, toOffset: $1) }
                .onDelete { elements.remove(atOffsets: $0) }
                Button {
                    elements.append(ElementPlan(source: nil, titre: tr("Nouvelle diapositive"), masquee: false))
                } label: {
                    Label(tr("Ajouter une diapositive"), systemImage: "plus")
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle(tr("Plan des diapositives"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Annuler")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Enregistrer")) {
                        enregistrer(elements)
                        dismiss()
                    }
                    .disabled(elements.isEmpty || elements == depart)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Text(tr("Glissez une diapositive pour la déplacer. Le fichier change à « Enregistrer » ; les notes de l’orateur suivent leur diapositive."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
                    .padding(.bottom, 8)
            }
        }
        .onAppear { elements = depart }
        .presentationDetents([.large])
    }

    private func ligne(_ e: ElementPlan, rang: Int) -> some View {
        HStack(spacing: 12) {
            Text("\(rang + 1)")
                .font(.body.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: 24, alignment: .trailing)
            Text(e.titre.isEmpty ? tr("Sans titre") : e.titre)
                .lineLimit(2)
                .foregroundStyle(e.masquee ? .secondary : .primary)
                .strikethrough(e.masquee, color: .secondary)
            Spacer(minLength: 8)
            if e.masquee {
                Image(systemName: "eye.slash")
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(tr("Masquée"))
            }
            Menu {
                gestes(rang)
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title3)
                    .accessibilityLabel(tr("Plus"))
            }
            .menuStyle(.borderlessButton)
        }
        .contextMenu { gestes(rang) }
    }

    @ViewBuilder
    private func gestes(_ rang: Int) -> some View {
        Button {
            var copie = elements[rang]
            copie = ElementPlan(source: copie.source, titre: copie.titre, masquee: copie.masquee)
            elements.insert(copie, at: rang + 1)
        } label: {
            Label(tr("Dupliquer"), systemImage: "plus.square.on.square")
        }
        Button {
            elements[rang].masquee.toggle()
        } label: {
            if elements[rang].masquee {
                Label(tr("Montrer la diapositive"), systemImage: "eye")
            } else {
                Label(tr("Masquer la diapositive"), systemImage: "eye.slash")
            }
        }
        Button {
            elements.insert(ElementPlan(source: nil, titre: tr("Nouvelle diapositive"), masquee: false), at: rang + 1)
        } label: {
            Label(tr("Ajouter après"), systemImage: "text.insert")
        }
        Button(role: .destructive) {
            elements.remove(at: rang)
        } label: {
            Label(tr("Supprimer"), systemImage: "trash")
        }
    }
}
