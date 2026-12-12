import SwiftUI

/// 1.6 — Ce qui a changé dans un document depuis la dernière lecture (`VersionsLues`) : les
/// paragraphes nouveaux ou modifiés (en toucher un y mène), et ceux qui ont disparu.
struct ChangementsView: View {
    let changements: VersionsLues.Changements
    /// 1.7 : les révisions inscrites dans le fichier depuis cette lecture — qui a changé quoi.
    var revisions: [RevisionsDocument.Revision] = []
    /// Mène au n-ième paragraphe nouveau de la page.
    var aller: (Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var loc = Localization.shared
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    /// 1.7 : les révisions du journal du fichier faites depuis cette lecture, la plus récente
    /// d'abord. Les annulations comptent : elles aussi changent le texte.
    static func depuis(_ c: VersionsLues.Changements, journal: RevisionsDocument.Journal?) -> [RevisionsDocument.Revision] {
        (journal?.revisions ?? []).filter { $0.fin > c.depuis }.sorted { $0.fin > $1.fin }
    }

    /// 1.7 : qui a changé le document — « Claude, Codex, vous » —, sans répéter un nom.
    static func auteurs(_ revisions: [RevisionsDocument.Revision]) -> String? {
        var vus: [String] = []
        for r in revisions {
            let nom: String
            switch r.qui {
            case .assistant: nom = r.nom.flatMap { $0.isEmpty ? nil : RevisionsView.nomAssistant($0) } ?? tr("Un assistant")
            case .vous: nom = tr("Vous")
            case .appareil: nom = r.nom ?? tr("Un appareil relié")
            case .externe: nom = tr("Hors de md Viewer")
            }
            if !vus.contains(nom) { vus.append(nom) }
        }
        return vus.isEmpty ? nil : vus.joined(separator: ", ")
    }

    /// « Depuis votre lecture du 28 nov. : 3 paragraphes nouveaux ou modifiés · 1 retiré · par Claude ».
    static func resume(_ c: VersionsLues.Changements, revisions: [RevisionsDocument.Revision]) -> String {
        guard let qui = auteurs(revisions) else { return resume(c) }
        return resume(c) + " · " + tr("par %@", qui)
    }

    /// « +3 −1 » : les lignes ajoutées en vert, les retirées en rouge (1.7).
    static func compte(ajoutees a: Int, retirees s: Int) -> Text {
        var t = Text("")
        if a > 0 { t = t + Text("+\(a)").foregroundColor(PassageModifie.vert) }
        if a > 0 && s > 0 { t = t + Text(" ") }
        if s > 0 { t = t + Text("−\(s)").foregroundColor(PassageModifie.rouge) }
        return t
    }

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
                    Text(Self.resume(changements, revisions: revisions)).foregroundStyle(.secondary)
                }
                // 1.7 : qui a changé le document depuis cette lecture, et pourquoi.
                if !revisions.isEmpty {
                    Section(tr("Qui a changé") + " · \(revisions.count)") {
                        ForEach(revisions) { r in
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: RevisionsView.icone(r.qui))
                                    .foregroundStyle(orange)
                                    .frame(width: 20)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(RevisionsView.qui(r)).font(.callout.weight(.medium))
                                    if let raison = r.raison, !raison.isEmpty {
                                        Text(raison).font(.callout).foregroundStyle(.secondary).lineLimit(3)
                                    }
                                    if let a = r.ajoutees, let s = r.retirees, a + s > 0 {
                                        ChangementsView.compte(ajoutees: a, retirees: s).font(.caption.monospacedDigit())
                                    }
                                    Text(r.fin.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                if !changements.ajoutes.isEmpty {
                    Section(tr("Nouveaux ou modifiés") + " · \(changements.ajoutes.count)") {
                        ForEach(Array(changements.ajoutes.enumerated()), id: \.offset) { i, p in
                            Button { aller(i) } label: {
                                // 1.7 : en vert, comme une ligne ajoutée dans un diff.
                                PassageModifie(texte: VersionsLues.texteSimple(p), retire: false, monospace: false, lignes: 5)
                            }
                            .tint(.primary)
                        }
                    }
                }
                if !changements.retires.isEmpty {
                    Section(tr("Retirés") + " · \(changements.retires.count)") {
                        ForEach(Array(changements.retires.enumerated()), id: \.offset) { _, p in
                            // 1.7 : en rouge, barré, comme une ligne retirée.
                            PassageModifie(texte: VersionsLues.texteSimple(p), retire: true, monospace: false, lignes: 5)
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
