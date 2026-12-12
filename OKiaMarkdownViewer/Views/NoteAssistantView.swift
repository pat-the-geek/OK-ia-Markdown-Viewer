import SwiftUI

/// 1.7 — Une note pour l'assistant, touchée dans la page : le passage, ce qu'on lui demande (qu'on
/// peut changer), et, une fois qu'il l'a traitée par MCP, qui, quand, et sa réponse.
struct NoteAssistantView: View {
    let annotation: Annotation
    /// Le nouveau texte de la note (nil : inchangé), ou la note supprimée.
    var modifier: (String) -> Void
    var supprimer: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var texte = ""
    @ObservedObject private var loc = Localization.shared

    static let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    /// « À traiter » ou « Traitée par Claude, le 13 déc. ».
    static func etat(_ a: Annotation) -> String {
        guard let quand = a.traitee else { return tr("Note pour l’assistant · à traiter") }
        let jour = quand.formatted(date: .abbreviated, time: .shortened)
        if let qui = a.traiteePar, !qui.isEmpty { return tr("Traitée par %@ · %@", RevisionsView.nomAssistant(qui), jour) }
        return tr("Traitée · %@", jour)
    }

    private var passage: String {
        let t = annotation.ancre.exact.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.count > 400 ? String(t.prefix(400)) + "…" : t
    }

    var body: some View {
        NavigationStack {
            Form {
                if !passage.isEmpty {
                    Section(tr("Le passage")) {
                        Text(passage)
                            .font(.callout)
                            .underline(true, pattern: .dot, color: annotation.traitee == nil ? Self.orange : .green)
                    }
                }
                Section {
                    TextField(tr("Ce que l’assistant doit faire ici"), text: $texte, axis: .vertical)
                        .lineLimit(2...8)
                } header: {
                    Text(tr("Votre note"))
                } footer: {
                    Text(tr("Un assistant relié par MCP (Claude, Codex, GitHub Copilot, dot) lit les notes à traiter, fait la retouche, puis marque la note comme traitée."))
                }
                Section(tr("État")) {
                    Label(Self.etat(annotation), systemImage: annotation.traitee == nil ? "clock" : "checkmark.circle")
                        .foregroundStyle(annotation.traitee == nil ? Self.orange : .green)
                    if let r = annotation.reponse, !r.isEmpty {
                        Text(r).font(.callout)
                    }
                }
                // 1.7 : ce que l'assistant a réécrit, en rouge et en vert comme dans un diff.
                if annotation.traitee != nil, let avant = annotation.avant, let apres = annotation.apres {
                    Section(tr("Avant")) { PassageModifie(texte: avant, retire: true, monospace: false) }
                    if apres.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Section { Text(tr("Passage retiré.")).foregroundStyle(.secondary) }
                    } else {
                        Section(tr("Après")) { PassageModifie(texte: apres, retire: false, monospace: false) }
                    }
                }
                Section {
                    Button(tr("Supprimer la note"), role: .destructive) {
                        supprimer()
                        dismiss()
                    }
                }
            }
            .navigationTitle(tr("Note pour l’assistant"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Annuler")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("OK")) {
                        let t = texte.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !t.isEmpty, t != annotation.note { modifier(t) }
                        dismiss()
                    }
                }
            }
            .onAppear { texte = annotation.note ?? "" }
        }
    }
}
