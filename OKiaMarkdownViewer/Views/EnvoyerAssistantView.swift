import SwiftUI
import UIKit

/// Ce qu'on veut envoyer à un assistant : un titre, des documents, et ceux choisis d'avance.
struct DemandeDossier: Identifiable {
    let id = UUID()
    let titre: String
    let sources: [DossierAssistant.Source]
    /// Les premiers documents cochés d'avance ; les autres restent à choisir.
    var choisisDAvance = 20
    /// Ou ceux-là exactement (le choix dans le coffre, depuis une carte).
    var cochesDAvance: Set<String>? = nil
    /// Un champ pour filtrer la liste : le coffre entier.
    var filtrable = false
}

/// 1.6 — « Envoyer à un assistant » (TACHES-1.6.md, point C ; pour tous) : les documents choisis
/// deviennent un seul fichier Markdown, avec la source de chacun. Il part par la feuille de partage
/// (ChatGPT, Claude, Copilot…) ou se copie. md Viewer n'envoie rien lui-même.
struct EnvoyerAssistantView: View {
    let demande: DemandeDossier
    @ObservedObject private var loc = Localization.shared
    @Environment(\.dismiss) private var dismiss
    @State private var choisis: Set<String> = []
    @State private var consigne = true
    @State private var resultat: DossierAssistant.Resultat?
    @State private var partage: SharePayload?
    @State private var copie = false
    @State private var filtre = ""
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    /// Au-delà, beaucoup d'assistants ne lisent qu'une partie du fichier.
    private let long = 100_000

    var body: some View {
        NavigationStack {
            List {
                if demande.sources.count > 1 {
                    Section {
                        ForEach(visibles) { s in ligne(s) }
                    } header: {
                        HStack {
                            Text(choisis.count == 1 ? tr("1 document") : tr("%d documents", choisis.count))
                            Spacer()
                            // Sur la liste filtrée, quand un filtre est posé.
                            let ids = Set(visibles.map(\.id))
                            Button(ids.isSubset(of: choisis) && !ids.isEmpty ? tr("Tout retirer") : tr("Tout choisir")) {
                                if ids.isSubset(of: choisis) { choisis.subtract(ids) } else { choisis.formUnion(ids) }
                            }
                            .font(.footnote)
                            .disabled(ids.isEmpty)
                        }
                        .textCase(nil)
                    }
                } else if let s = demande.sources.first {
                    Section { infos(s) }
                }
                Section {
                    Toggle(tr("Ajouter une consigne pour l’assistant"), isOn: $consigne)
                        .tint(orange)
                } footer: {
                    Text(tr("Une phrase en tête du dossier lui demande de répondre à partir de ces documents et de les citer."))
                }
                Section {
                    EmptyView()
                } footer: {
                    Text(tr("Un seul fichier Markdown, avec le titre, l’emplacement et la date de chaque document. Il part par la feuille de partage vers l’assistant de votre choix, ou se copie ; md Viewer n’envoie rien lui-même."))
                }
            }
            .modifier(Filtre(actif: demande.filtrable, texte: $filtre))
            .navigationTitle(tr("Envoyer à un assistant"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button(tr("Fermer")) { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) { barreDuBas }
        }
        .tint(orange)
        .onAppear {
            choisis = demande.cochesDAvance ?? Set(demande.sources.prefix(demande.choisisDAvance).map(\.id))
        }
        .task(id: Cle(choisis: choisis, consigne: consigne)) { await preparer() }
        .sheet(item: $partage) { p in ShareSheet(items: [p.url]) { partage = nil } }
        #if targetEnvironment(macCatalyst)
        .frame(minWidth: 520, minHeight: 560)
        #endif
    }

    private struct Cle: Equatable { let choisis: Set<String>; let consigne: Bool }

    /// Les documents dont le titre ou le chemin contient le filtre (sans casse ni accents).
    private var visibles: [DossierAssistant.Source] {
        let f = filtre.trimmingCharacters(in: .whitespaces)
        guard !f.isEmpty else { return demande.sources }
        let plier: (String) -> String = { $0.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
        let q = plier(f)
        return demande.sources.filter { plier($0.titre + " " + $0.lieu).contains(q) }
    }

    private struct Filtre: ViewModifier {
        let actif: Bool
        @Binding var texte: String
        func body(content: Content) -> some View {
            if actif {
                content.searchable(text: $texte, placement: .navigationBarDrawer(displayMode: .always),
                                   prompt: tr("Filtrer par nom ou dossier"))
            } else {
                content
            }
        }
    }

    private func ligne(_ s: DossierAssistant.Source) -> some View {
        Button {
            if choisis.contains(s.id) { choisis.remove(s.id) } else { choisis.insert(s.id) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: choisis.contains(s.id) ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(choisis.contains(s.id) ? orange : .secondary)
                    .font(.title3)
                infos(s)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(choisis.contains(s.id) ? .isSelected : [])
    }

    private func infos(_ s: DossierAssistant.Source) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(s.titre).font(.body).lineLimit(2)
            Text(s.lieu + " · " + s.date.dateCourte)
                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
    }

    private var barreDuBas: some View {
        VStack(spacing: 10) {
            if choisis.isEmpty {
                Text(tr("Choisissez au moins un document.")).font(.footnote).foregroundStyle(.secondary)
            } else if let r = resultat {
                Text(tr("Environ %@ mots", DossierAssistant.environ(r.mots, langue: loc.code)))
                    .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                if r.mots > long {
                    Label(tr("Long : certains assistants n’en liront qu’une partie."), systemImage: "exclamationmark.triangle")
                        .font(.footnote).foregroundStyle(.orange)
                }
            } else {
                ProgressView().controlSize(.small)
            }
            HStack(spacing: 12) {
                Button { copier() } label: {
                    Label(copie ? tr("Copié") : tr("Copier"), systemImage: copie ? "checkmark" : "doc.on.doc")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                Button { partager() } label: {
                    Label(tr("Partager"), systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
            .controlSize(.large)
            .disabled(resultat == nil || choisis.isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.bar)
    }

    private func preparer() async {
        resultat = nil
        // Plusieurs cases cochées d'affilée : un seul dossier, préparé quand la main s'arrête.
        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled else { return }
        let sources = demande.sources.filter { choisis.contains($0.id) }
        guard !sources.isEmpty else { return }
        let racine = await VaultStore.partage.racineHorsFil()
        let titre = demande.titre, avec = consigne, langue = loc.code
        let r = await Task.detached {
            DossierAssistant.construire(titre: titre, sources: sources, racine: racine, consigne: avec, langue: langue)
        }.value
        guard !Task.isCancelled else { return }
        resultat = r
    }

    private func copier() {
        guard let r = resultat else { return }
        UIPasteboard.general.string = r.texte
        copie = true
        DemandeAvis.succes()
        Task { try? await Task.sleep(for: .seconds(2)); copie = false }
    }

    private func partager() {
        guard let r = resultat else { return }
        let dossier = FileManager.default.temporaryDirectory.appendingPathComponent("Envoyer", isDirectory: true)
        try? FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        let url = dossier.appendingPathComponent(DossierAssistant.nomDeFichier(r.titre))
        if (try? Data(r.texte.utf8).write(to: url, options: .atomic)) != nil { partage = SharePayload(url: url) }
    }
}
