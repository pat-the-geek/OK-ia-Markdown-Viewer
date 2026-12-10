import SwiftUI

/// 1.7 (1 ter) — Ce que « Relire… » regarde : le texte (la sélection ou tout le document), sa place
/// dans l'éditeur, et le passage confié au modèle pour les incohérences.
struct DemandeRelecture: Identifiable {
    let id = UUID()
    let texte: String
    /// Où commence `texte` dans l'éditeur (unités UTF-16).
    let decalage: Int
    let pourModele: String
}

/// La relecture : les phrases trop longues, les mots répétés de près et les mots doublés, trouvés par
/// le code, tout de suite ; puis les incohérences (deux dates pour un même fait), cherchées par le
/// modèle de l'appareil. Rien n'est changé : un appui sur une remarque sélectionne son passage.
struct RelectureView: View {
    let demande: DemandeRelecture
    let montrer: (NSRange) -> Void

    @Environment(\.dismiss) private var fermer
    @State private var remarques: [Relecture.Remarque] = []
    @State private var incoherences: [Relecture.Remarque] = []
    @State private var cherche = true
    /// Le modèle n'a pas répondu (indisponible, trop lent) : ne pas dire « aucune incohérence ».
    @State private var echec = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if cherche {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(tr("Recherche des incohérences…")).foregroundStyle(.secondary)
                        }
                    } else if echec {
                        Label(tr("La recherche des incohérences n’a pas abouti."), systemImage: "exclamationmark.circle")
                            .foregroundStyle(.secondary)
                    } else if incoherences.isEmpty {
                        Label(tr("Aucune incohérence trouvée."), systemImage: "checkmark.circle")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(incoherences) { ligne($0) }
                } header: {
                    Text(tr("Incohérences"))
                } footer: {
                    Text(tr("Cherchées par Apple Intelligence sur l’appareil. Relisez : le modèle peut se tromper."))
                }
                Section(tr("Style")) {
                    if remarques.isEmpty {
                        Label(tr("Ni phrase trop longue, ni mot répété de près."), systemImage: "checkmark.circle")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(remarques) { ligne($0) }
                }
            }
            .navigationTitle(tr("Relecture"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(tr("OK")) { fermer() } }
            }
            .task {
                remarques = Relecture.remarques(demande.texte).map(decaler)
                #if canImport(FoundationModels) && !os(tvOS)
                guard let l = await InsertionIA.incoherences(demande.pourModele) else {
                    echec = true; cherche = false; return
                }
                incoherences = l.compactMap { i in
                    guard let r = Relecture.retrouver(i.extrait, dans: demande.texte) else { return nil }
                    return decaler(Relecture.Remarque(genre: .incoherence, plage: r, extrait: i.extrait, detail: i.explication))
                }
                #else
                echec = true
                #endif
                cherche = false
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func decaler(_ r: Relecture.Remarque) -> Relecture.Remarque {
        Relecture.Remarque(genre: r.genre, plage: NSRange(location: r.plage.location + demande.decalage, length: r.plage.length),
                           extrait: r.extrait, detail: r.detail)
    }

    private func ligne(_ r: Relecture.Remarque) -> some View {
        Button { montrer(r.plage) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Label(r.detail, systemImage: symbole(r.genre))
                    .font(.subheadline.weight(.semibold))
                Text(r.extrait)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint(tr("Sélectionne ce passage dans le texte"))
    }

    private func symbole(_ g: Relecture.Genre) -> String {
        switch g {
        case .phraseLongue: "text.word.spacing"
        case .repetition: "repeat"
        case .motDouble: "textformat.abc.dottedunderline"
        case .incoherence: "exclamationmark.triangle"
        }
    }
}
