import SwiftUI
import UIKit

/// 1.7 — Le document prompt : la vérification (pour tous, par le code, sur l'appareil), la longueur
/// et les jetons, les variables à remplir, et « Copier le prompt » — sans l'en-tête ni les
/// commentaires. Un appui sur une remarque sélectionne son passage dans l'éditeur.
struct PromptView: View {
    /// Le texte de l'éditeur (les positions des remarques s'y rapportent).
    let corps: String
    /// Le document entier, images dépliées : ce qui se copie.
    let complet: String
    let limite: Int?
    let montrer: (NSRange) -> Void

    @Environment(\.dismiss) private var fermer
    @State private var valeurs: [String: String] = [:]
    @State private var copie = false

    private var remarques: [PromptDocument.Remarque] { PromptDocument.verifier(corps, limite: limite) }
    private var variables: [String] { PromptDocument.variables(complet) }
    private var aCopier: String { PromptDocument.remplir(PromptDocument.texteACopier(complet), valeurs) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    mesure
                    Button { copier() } label: {
                        Label(copie ? tr("Copié") : tr("Copier le prompt"),
                              systemImage: copie ? "checkmark" : "doc.on.doc")
                    }
                } footer: {
                    Text(tr("Sans l’en-tête ni les commentaires <!-- … -->, qui sont des notes pour vous."))
                }
                if !variables.isEmpty {
                    Section {
                        ForEach(variables, id: \.self) { v in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(v).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                TextField(tr("Valeur de « %@ »", v), text: liaison(v), axis: .vertical)
                                    .lineLimit(1...6)
                            }
                        }
                    } header: {
                        Text(tr("Variables"))
                    } footer: {
                        Text(tr("Remplies dans le texte copié seulement : le document garde ses variables."))
                    }
                }
                Section {
                    if remarques.isEmpty {
                        Label(tr("Rien à redire."), systemImage: "checkmark.circle")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(remarques) { ligne($0) }
                } header: {
                    Text(tr("Vérification"))
                } footer: {
                    Text(tr("Vérifié sur l’appareil, d’après les conseils publiés par Anthropic et OpenAI : un objectif clair, un format de sortie, des exemples, des consignes dites en positif, des balises fermées. Ce sont des conseils, pas des règles."))
                }
            }
            .navigationTitle(tr("Prompt"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(tr("OK")) { fermer() } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    /// Les caractères et les jetons du texte copié, et la limite de l'en-tête.
    private var mesure: some View {
        let n = aCopier.count
        let jetons = PromptDocument.jetonsEstimes(aCopier)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(tr("%@ caractères", n.formatted())).font(.title3.weight(.semibold)).monospacedDigit()
                Spacer()
                Text(tr("≈ %@ jetons", jetons.formatted())).foregroundStyle(.secondary).monospacedDigit()
            }
            if let limite {
                ProgressView(value: Double(min(n, limite)), total: Double(limite))
                    .tint(n > limite ? .red : .green)
                Text(n > limite ? tr("%@ de trop pour la limite de %@", (n - limite).formatted(), limite.formatted())
                                : tr("Limite : %@ caractères", limite.formatted()))
                    .font(.caption)
                    .foregroundStyle(n > limite ? Color.red : Color.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func liaison(_ v: String) -> Binding<String> {
        Binding(get: { valeurs[v] ?? "" }, set: { valeurs[v] = $0; copie = false })
    }

    private func copier() {
        UIPasteboard.general.string = aCopier
        withAnimation { copie = true }
    }

    private func ligne(_ r: PromptDocument.Remarque) -> some View {
        Button {
            if r.plage.length > 0 { montrer(r.plage) }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Label(r.detail, systemImage: symbole(r.genre))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(r.genre == .longueur ? Color.red : Color.primary)
                if !r.extrait.isEmpty {
                    Text(r.extrait)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint(r.plage.length > 0 ? tr("Sélectionne ce passage dans le texte") : "")
    }

    private func symbole(_ g: PromptDocument.Genre) -> String {
        switch g {
        case .rubrique: "list.bullet.rectangle"
        case .balise: "chevron.left.forwardslash.chevron.right"
        case .variable: "curlybraces.square"
        case .emphase: "speaker.wave.3"
        case .negation: "minus.circle"
        case .doublon: "square.on.square"
        case .longueur: "ruler"
        }
    }
}
