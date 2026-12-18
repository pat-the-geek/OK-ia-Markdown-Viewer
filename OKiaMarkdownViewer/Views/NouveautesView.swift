import SwiftUI

/// 1.7 — « Nouveautés de la 1.7 » (Patrick, 18/12/2026 : « Prépare un onboarding dans l'app avec les
/// nouveautés de la 1.7 »). Une seule page, comme les nouveautés des apps d'Apple : ce qui est
/// nouveau pour tous, puis ce que l'option Analytic ajoute. Elle s'ouvre une fois, au premier
/// lancement de la 1.7 (`BrancheNouveautes`), puis depuis le menu de l'accueil et le menu Aide du Mac.
struct NouveautesView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var loc = Localization.shared
    @ObservedObject private var achat = AchatAnalytic.partage
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    private struct Nouveaute: Identifiable {
        let symbole: String
        let titre: String
        let texte: String
        var id: String { titre }
    }

    private var pourTous: [Nouveaute] {
        [Nouveaute(symbole: "square.and.pencil", titre: tr("Écrivez"),
                   texte: tr("Un éditeur Markdown, le texte et l’aperçu côte à côte. Les listes se continuent, les images se glissent, une liste de villes devient une carte.")),
         Nouveaute(symbole: "note.text", titre: tr("Les Pensées"),
                   texte: tr("Un mur de post-it à côté du coffre, pour une idée en passant, à noter aussi par Siri.")),
         Nouveaute(symbole: "link", titre: tr("Des documents reliés"),
                   texte: tr("Écrivez [[Titre]] pour citer un autre document du coffre ; « Cité par » montre qui le cite.")),
         Nouveaute(symbole: "clock.arrow.circlepath", titre: tr("Les révisions"),
                   texte: tr("Chaque version reste dans l’historique : voyez ce qui a changé, et annulez un changement.")),
         Nouveaute(symbole: "square.text.square", titre: tr("Le widget Document"),
                   texte: AchatAnalytic.surMac
                     ? tr("Un document du coffre sur votre bureau, toujours à jour.")
                     : tr("Un document du coffre sur l’écran d’accueil, toujours à jour."))]
    }

    private var avecAnalytic: [Nouveaute] {
        [Nouveaute(symbole: "apple.intelligence", titre: tr("Écrire avec Apple Intelligence"),
                   texte: tr("Un paragraphe, un tableau ou un diagramme sur demande, au clavier ou à la voix ; et des modèles prêts à remplir.")),
         Nouveaute(symbole: "hammer", titre: tr("L’Atelier"),
                   texte: tr("Sur Mac, Claude, Codex ou Copilot écrivent dans vos documents, un passage à la fois. Vous voyez chaque modification, et vous gardez la main.")),
         Nouveaute(symbole: "text.bubble", titre: tr("Des consignes pour l’assistant"),
                   texte: tr("Une note sur un passage, ou une pensée « Tâche pour un agent » : l’assistant fait le travail et vous le rend."))]
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(tr("Nouveautés de la 1.7"))
                            .font(.largeTitle.weight(.bold))
                        Text(tr("md Viewer écrit, maintenant."))
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                    groupe(titre: tr("Pour tous"), elements: pourTous, couleur: .accentColor)
                    groupe(titre: tr("Avec l’option Analytic"), elements: avecAnalytic, couleur: orange,
                           etiquette: achat.acces ? tr("Active sur cet appareil") : nil)
                }
                .padding(.horizontal, 28)
                .padding(.top, 36)
                .padding(.bottom, 20)
                .frame(maxWidth: 560, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            Button {
                dismiss()
            } label: {
                Text(tr("Continuer"))
                    .font(.headline)
                    .frame(maxWidth: 400)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(orange)
            .keyboardShortcut(.defaultAction)
            .padding(.horizontal, 28)
            .padding(.vertical, 18)
        }
        .presentationSizing(.page)
        #if targetEnvironment(macCatalyst)
        .frame(minWidth: 480, minHeight: 640)
        #endif
    }

    private func groupe(titre: String, elements: [Nouveaute], couleur: Color, etiquette: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text(titre.uppercased())
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                if let etiquette {
                    Spacer()
                    Label(etiquette, systemImage: "checkmark.seal.fill")
                        .font(.footnote)
                        .foregroundStyle(.green)
                }
            }
            ForEach(elements) { n in
                HStack(alignment: .top, spacing: 16) {
                    Image(systemName: n.symbole)
                        .font(.title2)
                        .foregroundStyle(couleur)
                        .frame(width: 36)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(n.titre).font(.headline)
                        Text(n.texte)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Les nouveautés s'ouvrent seules une fois, au premier lancement d'une version qui en a ; ensuite,
/// à la demande (`okiaNouveautes`). Jamais pendant un harnais de capture ou d'essai (une variable
/// `OKIA_…`), sauf `OKIA_NOUVEAUTES=1`, qui les force.
struct BrancheNouveautes: ViewModifier {
    let store: DocumentStore
    /// La dernière version dont l'utilisateur a vu les nouveautés.
    @AppStorage("okia.nouveautes.vues") private var vues = ""
    @State private var ouvertes = false
    static let version = "1.7"

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .okiaNouveautes)) { note in
                guard note.estPour(store) else { return }
                ouvertes = true
            }
            .sheet(isPresented: $ouvertes) { NouveautesView().fermerEnTirant() }
            .task {
                let env = ProcessInfo.processInfo.environment
                let force = env["OKIA_NOUVEAUTES"] != nil
                let harnais = env.keys.contains { $0.hasPrefix("OKIA_") }
                guard force || (!harnais && vues != Self.version) else { return }
                // Marquées vues tout de suite : une seconde fenêtre (iPad, Mac) ne les rouvre pas.
                vues = Self.version
                // La fenêtre se pose d'abord : une feuille présentée au tout premier rendu se perd.
                try? await Task.sleep(for: .milliseconds(700))
                ouvertes = true
            }
    }
}
