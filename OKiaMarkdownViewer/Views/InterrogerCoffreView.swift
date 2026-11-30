import SwiftUI

/// 1.6 — « Interroger le coffre » (TACHES-1.6.md, point D ; option Analytic) : une question à
/// tout le coffre, une réponse d'Apple Intelligence sur l'appareil, qui cite ses sources. Chaque
/// source s'ouvre sur son passage.
struct InterrogerCoffreView: View {
    /// Ouvre un document cité, et y cherche le mot donné (les feuilles se ferment).
    var ouvrir: (RechercheCoffre.Resultat) -> Void
    @State var question: String
    @StateObject private var moteur = InterrogerCoffre()
    @ObservedObject private var loc = Localization.shared
    @Environment(\.dismiss) private var dismiss
    @FocusState private var saisie: Bool
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField(tr("Votre question"), text: $question, axis: .vertical)
                        .lineLimit(1...4)
                        .focused($saisie)
                        .submitLabel(.send)
                        .onSubmit(demander)
                    Button(action: demander) {
                        Label(tr("Demander"), systemImage: "sparkles")
                    }
                    .disabled(question.trimmingCharacters(in: .whitespaces).isEmpty || enCours)
                } footer: {
                    if moteur.etat == .attente {
                        Text(tr("Posez une question à tout le coffre. md Viewer cherche les passages qui en parlent, et Apple Intelligence répond sur cet appareil en citant ses documents."))
                    }
                }
                etat
                if !moteur.sources.isEmpty, moteur.etat != .recherche { sources }
            }
            .navigationTitle(tr("Interroger le coffre"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button(tr("Fermer")) { dismiss() } }
            }
        }
        .tint(orange)
        .onAppear {
            // Le coffre se lit pendant qu'on tape la question : elle n'attend plus toute la lecture.
            if RechercheCoffre.partage.documents.isEmpty { RechercheCoffre.partage.actualiser() }
            if question.trimmingCharacters(in: .whitespaces).isEmpty { saisie = true } else { demander() }
        }
        #if targetEnvironment(macCatalyst)
        .frame(minWidth: 560, minHeight: 600)
        #endif
    }

    private var enCours: Bool { moteur.etat == .recherche || moteur.etat == .redaction }

    private func demander() {
        saisie = false
        moteur.demander(question)
    }

    @ViewBuilder private var etat: some View {
        switch moteur.etat {
        case .attente:
            EmptyView()
        case .recherche:
            Section { attente(tr("Recherche des passages…")) }
        case .redaction:
            Section { attente(tr("Rédaction de la réponse…")) }
        case .rien:
            Section { Text(tr("Aucun passage du coffre ne parle de cette question.")).foregroundStyle(.secondary) }
        case .echec(let message):
            Section { Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary) }
        case .reponse:
            if let r = moteur.reponse {
                Section {
                    ReponseMarkdown(texte: r)
                        .textSelection(.enabled)
                } footer: {
                    Text(tr("Réponse calculée sur cet appareil par Apple Intelligence, à partir de passages de vos documents. Vérifiez dans les sources : elle peut se tromper."))
                }
            }
        }
    }

    private func attente(_ texte: String) -> some View {
        HStack(spacing: 10) {
            ProgressView().controlSize(.small)
            Text(texte).foregroundStyle(.secondary)
        }
    }

    private var sources: some View {
        Section(tr("Sources")) {
            ForEach(moteur.sources) { s in
                Button {
                    dismiss()
                    ouvrir(RechercheCoffre.Resultat(id: s.id, source: s.origine, titre: s.titre, date: s.date,
                                                    occurrences: 1, extrait: s.passage, aChercher: s.aChercher))
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("[\(s.numero)]")
                            .font(.callout.monospacedDigit().weight(.semibold))
                            .foregroundStyle(orange)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(s.titre).foregroundStyle(.primary).lineLimit(2)
                            Text((s.origine == .coffre ? tr("Coffre") : tr("Documents analysés")) + " · " + s.date.dateCourte)
                                .font(.caption).foregroundStyle(.secondary)
                            Text(s.passage.replacingOccurrences(of: "\n", with: " "))
                                .font(.caption).foregroundStyle(.secondary).lineLimit(3)
                        }
                    }
                }
                .tint(.primary)
            }
        }
    }
}

/// Le Markdown court d'une réponse : gras et italique en ligne, puces, titres. Assez pour ce que
/// demandent les consignes, sans page web.
private struct ReponseMarkdown: View {
    let texte: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(lignes.enumerated()), id: \.offset) { _, l in
                if l.hasPrefix("#") {
                    Text(enLigne(String(l.drop(while: { $0 == "#" })).trimmingCharacters(in: .whitespaces)))
                        .font(.headline)
                } else if l.hasPrefix("- ") || l.hasPrefix("* ") || l.hasPrefix("• ") {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•")
                        Text(enLigne(String(l.dropFirst(2))))
                    }
                } else {
                    Text(enLigne(l))
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var lignes: [String] {
        texte.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private func enLigne(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(s)
    }
}
