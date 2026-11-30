import SwiftUI

/// 1.6 — « Revoir » (`RevisionSurlignages`) : les passages surlignés du jour, un à la fois, avec
/// leur document et la date de l'annotation. Ouvert depuis la liste de toutes les annotations, qui
/// sait où se trouve chaque document.
struct RevisionView: View {
    let documents: [DocumentAnnote]
    /// Les annotations sont lues (la liste les lit hors du fil principal).
    let lu: Bool
    /// Ouvre le document à l'annotation (la liste se ferme).
    var ouvrir: (DocumentAnnote.Lieu, String) -> Void
    @ObservedObject private var revision = RevisionSurlignages.partage
    @ObservedObject private var loc = Localization.shared
    @State private var tire = false
    @State private var refus = false
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    /// Un passage à revoir, et son document.
    private struct Passage {
        let annotation: Annotation
        let document: DocumentAnnote
    }

    /// Les passages qui se revoient : surlignés ou soulignés, avec un texte.
    private var passages: [String: Passage] {
        var p: [String: Passage] = [:]
        for d in documents {
            for a in d.annotations where a.type != .encre
                && !a.ancre.exact.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                p[a.id] = Passage(annotation: a, document: d)
            }
        }
        return p
    }

    var body: some View {
        let tous = passages
        let restants = revision.restants.compactMap { tous[$0] }
        List {
            if !lu || (!tire && !passages.isEmpty) {
                ProgressView().frame(maxWidth: .infinity)
            } else if tous.isEmpty {
                ContentUnavailableView(tr("Rien à revoir"), systemImage: "highlighter",
                                       description: Text(tr("Surlignez des passages dans vos documents : quelques-uns reviendront chaque jour.")))
            } else if let p = restants.first {
                Section {
                    carte(p)
                } header: {
                    Text(tr("Passage %d sur %d", revision.faits.count + 1, revision.ids.count))
                        .textCase(nil)
                }
            } else {
                ContentUnavailableView(tr("C’est tout pour aujourd’hui"), systemImage: "checkmark.circle",
                                       description: Text(tr("Revenez demain : d’autres passages vous attendront. Un passage revu revient de plus en plus tard.")))
            }
            Section {
                Toggle(tr("Me le rappeler chaque matin"), isOn: Binding(
                    get: { revision.rappelActif },
                    set: { actif in Task { if !(await revision.regler(rappel: actif)) { refus = true } } }))
            } footer: {
                Text(tr("Une notification à %d h, sur cet appareil seulement. Les passages et leur rythme ne quittent pas l’appareil.", RevisionSurlignages.heureRappel))
            }
        }
        .navigationTitle(tr("Revoir"))
        .navigationBarTitleDisplayMode(.inline)
        .alert(tr("Les notifications sont refusées"), isPresented: $refus) {
            Button("OK") { refus = false }
        } message: {
            Text(tr("Autorisez les notifications de md Viewer dans les Réglages du système pour recevoir le rappel."))
        }
        // Le tirage se fait une fois les annotations lues ; refait si elles changent.
        .task(id: tous.keys.sorted()) {
            guard lu, !tous.isEmpty else { return }
            revision.tirer(parmi: Array(tous.keys))
            tire = true
        }
    }

    private func carte(_ p: Passage) -> some View {
        let a = p.annotation
        return VStack(alignment: .leading, spacing: 14) {
            Text(a.ancre.exact.trimmingCharacters(in: .whitespacesAndNewlines))
                .font(.system(.title3, design: .serif))
                .foregroundStyle(.primary)
                .padding(.vertical, 4)
                .background(a.type == .surligne ? Color(uiColor: CalqueAnnotation.fond(a.couleur)) : .clear)
                .underline(a.type == .souligne, color: Color(uiColor: CalqueAnnotation.encre(a.couleur)))
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            VStack(alignment: .leading, spacing: 2) {
                Text(p.document.titre).font(.subheadline.weight(.semibold))
                Text(tr("Annoté le %@", a.date.formatted(date: .long, time: .omitted)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                // Le document a changé depuis l'annotation, ou il est sur un autre appareil : le
                // passage se revoit quand même.
                if p.document.lieu == nil, !p.document.recherche {
                    Text(tr("Introuvable sur cet appareil")).font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 10) {
                Button(tr("Revu")) { revision.revu(a.id) }
                .buttonStyle(.borderedProminent)
                .tint(orange)
                if let lieu = p.document.lieu {
                    Button { ouvrir(lieu, a.id) } label: {
                        Label(tr("Dans le document"), systemImage: "doc.text")
                    }
                    .buttonStyle(.bordered)
                    .tint(orange)
                }
                Spacer(minLength: 0)
                Menu {
                    Button(role: .destructive) { revision.ecarter(a.id) } label: {
                        Label(tr("Ne plus revoir ce passage"), systemImage: "eye.slash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title3)
                }
                .tint(.secondary)
                .accessibilityLabel(tr("Plus"))
            }
            // Les boutons d'une ligne de liste : chacun le sien, pas toute la ligne.
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 6)
    }
}
