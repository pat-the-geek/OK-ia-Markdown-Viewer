import SwiftUI

/// 1.6 — « À l'abri des assistants » (TACHES-1.6.md, « Dix fonctions de plus », point 8) : les
/// dossiers du coffre qu'aucun assistant ne voit, et ce qui est masqué dans ce qu'il reçoit (serveur
/// MCP et « Envoyer à un assistant »). Les règles sont dans `ProtectionAssistants`.
struct ProtectionAssistantsSection: View {
    @ObservedObject private var vault = VaultStore.partage
    @ObservedObject private var loc = Localization.shared
    @AppStorage(ProtectionAssistants.cleCourriels) private var courriels = false
    @AppStorage(ProtectionAssistants.cleTelephones) private var telephones = false
    @AppStorage(ProtectionAssistants.cleIBAN) private var iban = false
    @AppStorage(ProtectionAssistants.cleMots) private var mots = ""
    @State private var exclus: [String] = ProtectionAssistants.dossiersExclus

    var body: some View {
        Section {
            if exclus.isEmpty {
                Text(tr("Aucun dossier exclu.")).foregroundStyle(.secondary)
            }
            ForEach(exclus, id: \.self) { d in
                HStack {
                    Label(d, systemImage: "folder.badge.minus")
                        .lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Text(String(nombre(d))).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    Button { retirer(d) } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(tr("Ne plus exclure"))
                }
            }
            .onDelete { idx in idx.map { exclus[$0] }.forEach(retirer) }
            // Une page poussée, pas une feuille : une feuille ouverte depuis une section de
            // formulaire (paresseuse) refermait les réglages entiers.
            NavigationLink {
                ChoixDossierExclu(dossiers: dossiers.filter { !exclus.contains($0) }) { d in
                    exclus.append(d)
                    ProtectionAssistants.ecrireDossiers(exclus)
                    exclus = ProtectionAssistants.dossiersExclus
                    CoffreExplique.mettreAJour()
                }
            } label: {
                Text(tr("Exclure un dossier…")).foregroundStyle(Color.accentColor)
            }

            Toggle(tr("Masquer les adresses courriel"), isOn: $courriels)
            Toggle(tr("Masquer les numéros de téléphone"), isOn: $telephones)
            Toggle(tr("Masquer les IBAN"), isOn: $iban)
            VStack(alignment: .leading, spacing: 4) {
                Text(tr("Mots à masquer"))
                TextField(tr("Noms, séparés par des virgules"), text: $mots, axis: .vertical)
                    .lineLimit(1...4)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text(tr("À l’abri des assistants"))
        } footer: {
            Text(tr("Un document d’un dossier exclu n’existe pas pour les assistants : ni lu, ni cherché, ni proposé dans « Envoyer à un assistant ». Ce qui est masqué devient « [masqué] » dans tout ce qu’un assistant reçoit ; il sait qu’un masquage s’applique, jamais ce qu’il cache."))
        }
        .onAppear { exclus = ProtectionAssistants.dossiersExclus }
    }

    /// Tous les sous-dossiers du coffre, à chaque niveau (« 2026 », « 2026/11 »).
    private var dossiers: [String] {
        var tous = Set<String>()
        for r in vault.reports where !r.subfolder.isEmpty {
            var chemin = ""
            for part in r.subfolder.split(separator: "/") {
                chemin = chemin.isEmpty ? String(part) : chemin + "/" + part
                tous.insert(chemin)
            }
        }
        return tous.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private func nombre(_ d: String) -> Int {
        vault.reports.filter { r in r.subfolder == d || r.subfolder.hasPrefix(d + "/") }.count
    }

    private func retirer(_ d: String) {
        exclus.removeAll { $0 == d }
        ProtectionAssistants.ecrireDossiers(exclus)
        CoffreExplique.mettreAJour()
    }
}

/// La liste des sous-dossiers du coffre, à filtrer, pour en exclure un.
private struct ChoixDossierExclu: View {
    let dossiers: [String]
    let choisi: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var filtre = ""

    var body: some View {
        List {
            if dossiers.isEmpty {
                Text(tr("Aucun sous-dossier dans le coffre.")).foregroundStyle(.secondary)
            }
            ForEach(visibles, id: \.self) { d in
                Button {
                    choisi(d)
                    dismiss()
                } label: {
                    Label(d, systemImage: "folder")
                        .padding(.leading, CGFloat(d.split(separator: "/").count - 1) * 14)
                }
                .foregroundStyle(.primary)
            }
        }
        .searchable(text: $filtre, prompt: tr("Rechercher un dossier"))
        .navigationTitle(tr("Exclure un dossier"))
        .navigationBarTitleDisplayMode(.inline)
        .boutonFermerReglages()
    }

    private var visibles: [String] {
        let f = filtre.trimmingCharacters(in: .whitespaces)
        guard !f.isEmpty else { return dossiers }
        return dossiers.filter { $0.range(of: f, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
}
