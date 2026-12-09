import SwiftUI

/// 1.7 — Réglages ▸ Base locale du coffre ▸ Journal des opérations, sur le Mac serveur (Patrick,
/// 9/12/2026 : « dans le Mac serveur il y a une option pour afficher le log »). Ce que les appareils
/// reliés et les assistants ont écrit dans le coffre, ou essayé d'écrire (`JournalOperations`).
struct JournalOperationsView: View {
    @ObservedObject private var journal = JournalOperations.partage
    @State private var refusSeulement = false
    @State private var confirmer = false
    /// 1.7 : les rapports de blocage du système, gardés sur ce Mac (`DiagnosticsBlocage`).
    @State private var rapports: [URL] = []

    private var lignes: [JournalOperations.Entree] {
        refusSeulement ? journal.entrees.filter { $0.refus != nil } : journal.entrees
    }

    var body: some View {
        List {
            Section {
                Toggle(tr("Refus seulement"), isOn: $refusSeulement)
            } footer: {
                Text(tr("Chaque écriture dans le coffre venue d’un appareil relié ou d’un assistant : quand, qui, quoi, quel document. Jamais le texte écrit. Gardé 90 jours, sur ce Mac seulement."))
            }
            Section {
                if lignes.isEmpty {
                    Text(tr("Aucune opération.")).foregroundStyle(.secondary)
                }
                ForEach(lignes.prefix(500)) { e in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline) {
                            Image(systemName: e.refus != nil ? "xmark.octagon" : (e.appareil ? "iphone" : "sparkles"))
                                .foregroundStyle(e.refus != nil ? .orange : .secondary)
                            Text(JournalOperations.libelle(e.outil)).font(.callout.weight(.semibold))
                            Spacer()
                            Text(e.date.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Localization.shared.locale)))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Text(e.qui).font(.caption)
                        if let d = e.document, !d.isEmpty {
                            Text(d).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        }
                        if let r = e.refus {
                            Text(tr("Refusé : %@", r)).font(.caption).foregroundStyle(.orange).lineLimit(3)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            if !rapports.isEmpty {
                Section {
                    ShareLink(items: rapports) {
                        Label(tr("Partager les rapports de blocage (%d)", rapports.count), systemImage: "stethoscope")
                    }
                } footer: {
                    Text(tr("Quand md Viewer s’est figé ou fermé tout seul, le système le note et le remet à l’app, parfois le lendemain. Ces rapports restent sur ce Mac ; partagez-les pour qu’on trouve la cause."))
                }
            }
        }
        .task { rapports = await Task.detached(priority: .utility) { DiagnosticsBlocage.rapports() }.value }
        .navigationTitle(tr("Journal des opérations"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                ShareLink(item: journal.markdown()) {
                    Label(tr("Partager"), systemImage: "square.and.arrow.up")
                }
                .disabled(journal.entrees.isEmpty)
                Button(tr("Effacer"), role: .destructive) { confirmer = true }
                    .disabled(journal.entrees.isEmpty)
            }
        }
        .confirmationDialog(tr("Effacer le journal des opérations ?"), isPresented: $confirmer, titleVisibility: .visible) {
            Button(tr("Effacer"), role: .destructive) { journal.vider() }
            Button(tr("Annuler"), role: .cancel) {}
        }
    }
}
