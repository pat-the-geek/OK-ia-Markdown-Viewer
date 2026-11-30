import SwiftUI

/// 1.6 — Ce qui a changé dans un document depuis la dernière lecture (`VersionsLues`) : les
/// paragraphes nouveaux ou modifiés (en toucher un y mène), et ceux qui ont disparu.
struct ChangementsView: View {
    let changements: VersionsLues.Changements
    /// Mène au n-ième paragraphe nouveau de la page.
    var aller: (Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var loc = Localization.shared
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    /// « Depuis votre lecture du 28 nov. : 3 paragraphes nouveaux ou modifiés · 1 retiré ».
    static func resume(_ c: VersionsLues.Changements) -> String {
        var parties: [String] = []
        if !c.ajoutes.isEmpty {
            parties.append(c.ajoutes.count == 1 ? tr("un paragraphe nouveau ou modifié")
                                                : tr("%d paragraphes nouveaux ou modifiés", c.ajoutes.count))
        }
        if !c.retires.isEmpty {
            parties.append(c.retires.count == 1 ? tr("un retiré") : tr("%d retirés", c.retires.count))
        }
        return tr("Depuis votre lecture du %@ :", c.depuis.dateCourte) + " " + parties.joined(separator: " · ")
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(Self.resume(changements)).foregroundStyle(.secondary)
                }
                if !changements.ajoutes.isEmpty {
                    Section(tr("Nouveaux ou modifiés") + " · \(changements.ajoutes.count)") {
                        ForEach(Array(changements.ajoutes.enumerated()), id: \.offset) { i, p in
                            Button { aller(i) } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Rectangle().fill(orange).frame(width: 3)
                                    Text(VersionsLues.texteSimple(p))
                                        .font(.callout)
                                        .foregroundStyle(.primary)
                                        .lineLimit(5)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .tint(.primary)
                        }
                    }
                }
                if !changements.retires.isEmpty {
                    Section(tr("Retirés") + " · \(changements.retires.count)") {
                        ForEach(Array(changements.retires.enumerated()), id: \.offset) { _, p in
                            Text(VersionsLues.texteSimple(p))
                                .font(.callout)
                                .strikethrough(color: .secondary)
                                .foregroundStyle(.secondary)
                                .lineLimit(5)
                        }
                    }
                }
            }
            .navigationTitle(tr("Ce qui a changé"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(tr("OK")) { dismiss() } }
            }
        }
    }
}
