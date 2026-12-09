import SwiftUI

/// 1.7 : l'historique des versions du document ouvert dans l'éditeur (`HistoriqueEdition`) — la
/// liste, puis chaque version comparée au texte actuel, paragraphe par paragraphe, et « Revenir à
/// cette version ».
struct HistoriqueVersionsView: View {
    let url: URL
    /// Le texte de l'éditeur, maintenant.
    let actuel: String
    var revenir: (String) -> Void

    @Environment(\.dismiss) private var fermer
    @State private var versions: [HistoriqueEdition.Version]?

    var body: some View {
        NavigationStack {
            Group {
                if let versions {
                    if versions.isEmpty {
                        ContentUnavailableView(tr("Aucune version"), systemImage: "clock.arrow.circlepath",
                                               description: Text(tr("Les versions de ce document apparaîtront ici à mesure que vous l’écrivez.")))
                    } else {
                        List {
                            Section {
                                ForEach(versions) { v in
                                    NavigationLink(value: v) { ligne(v) }
                                }
                            } footer: {
                                Text(tr("Une version est gardée à l’ouverture, puis toutes les cinq minutes d’écriture, sur cet appareil."))
                            }
                        }
                    }
                } else {
                    ProgressView()
                }
            }
            .navigationTitle(tr("Historique des versions"))
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: HistoriqueEdition.Version.self) { v in
                DetailVersionView(version: v, actuel: actuel, revenir: revenir)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Fermer")) { fermer() } }
            }
        }
        .task {
            let u = url
            versions = await Task.detached(priority: .userInitiated) { HistoriqueEdition.versions(u) }.value
        }
    }

    private func ligne(_ v: HistoriqueEdition.Version) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(HistoriqueVersionsView.date(v.date))
            Text(HistoriqueVersionsView.sorte(v.sorte) + " · " + HistoriqueVersionsView.ilYA(v.date))
                .font(.caption)
                .foregroundStyle(.secondary)
            // 1.7 : qui a écrit par-dessus — l'appareil relié ou l'assistant.
            if let a = v.auteur {
                Label(tr("Écrit ensuite par %@", a), systemImage: "person.crop.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    static func date(_ d: Date) -> String {
        d.formatted(.dateTime.locale(Localization.shared.locale).weekday(.abbreviated).day().month(.abbreviated).hour().minute())
    }

    static func ilYA(_ d: Date) -> String {
        d.formatted(.relative(presentation: .named).locale(Localization.shared.locale))
    }

    static func sorte(_ s: HistoriqueEdition.Sorte) -> String {
        switch s {
        case .ouverture: tr("À l’ouverture du document")
        case .auto: tr("Pendant l’écriture")
        case .avantRetour: tr("Avant un retour en arrière")
        case .remplacee: tr("Avant une écriture depuis un appareil relié")
        case .assistant: tr("Avant une modification par un assistant")
        case .appareil: tr("Avant une écriture depuis un appareil relié")
        }
    }
}

/// Une version, et ce qui la sépare du texte actuel.
private struct DetailVersionView: View {
    let version: HistoriqueEdition.Version
    let actuel: String
    var revenir: (String) -> Void

    @State private var texte: String?
    @State private var changements: VersionsLues.Changements?
    @State private var confirmer = false
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    var body: some View {
        List {
            if let changements {
                if changements.vide {
                    Text(texte == actuel ? tr("Identique au texte actuel.")
                         : tr("Les mêmes paragraphes que le texte actuel ; seuls des espaces ou l’ordre diffèrent."))
                        .foregroundStyle(.secondary)
                }
                section(tr("Seulement dans cette version"), changements.retires, couleur: orange)
                section(tr("Seulement dans le texte actuel"), changements.ajoutes, couleur: .blue)
            } else {
                ProgressView()
            }
        }
        .navigationTitle(HistoriqueVersionsView.date(version.date))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button { confirmer = true } label: {
                Text(tr("Revenir à cette version")).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(texte == nil || texte == actuel)
            .padding()
            .background(.bar)
        }
        .confirmationDialog(tr("Revenir à cette version ?"), isPresented: $confirmer, titleVisibility: .visible) {
            Button(tr("Revenir à cette version")) { if let texte { revenir(texte) } }
            Button(tr("Annuler"), role: .cancel) {}
        } message: {
            Text(tr("Le texte actuel reste dans l’historique des versions, et « Annuler » le rétablit."))
        }
        .task {
            let v = version, a = actuel
            let r = await Task.detached(priority: .userInitiated) { () -> (String, VersionsLues.Changements)? in
                guard let t = HistoriqueEdition.texte(v) else { return nil }
                return (t, VersionsLues.comparer(ancien: t, nouveau: a, depuis: v.date))
            }.value
            texte = r?.0
            changements = r?.1 ?? VersionsLues.Changements(depuis: version.date, ajoutes: [], retires: [])
        }
    }

    @ViewBuilder private func section(_ titre: String, _ paragraphes: [String], couleur: Color) -> some View {
        if !paragraphes.isEmpty {
            Section(titre + " · \(paragraphes.count)") {
                ForEach(Array(paragraphes.enumerated()), id: \.offset) { _, p in
                    HStack(alignment: .top, spacing: 10) {
                        Rectangle().fill(couleur).frame(width: 3)
                        Text(VersionsLues.texteSimple(p))
                            .font(.callout)
                            .lineLimit(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }
}
