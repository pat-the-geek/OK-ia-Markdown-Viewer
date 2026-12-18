import SwiftUI
import UIKit

/// 1.7 — « Nouveautés de la 1.7 » (Patrick, 18/12/2026 : « Prépare un onboarding dans l'app avec les
/// nouveautés de la 1.7 », puis « avec des illustrations tirées du site »). Des pages qu'on fait
/// défiler : une nouveauté par page, illustrée par sa capture de la galerie 1.7 d'ok-ia.ch, dans la
/// langue de l'app (`Nouveautes/<langue>/`, anglais à défaut) ; puis « Et aussi », ce que la
/// galerie ne montre pas. Elle s'ouvre une fois, au premier lancement de la 1.7
/// (`BrancheNouveautes`), puis depuis Réglages et le menu Aide du Mac.
struct NouveautesView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var loc = Localization.shared
    @ObservedObject private var achat = AchatAnalytic.partage
    @State private var page: Int? = 0
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    private struct Illustree: Identifiable {
        let id: Int
        let image: String
        let titre: String
        let texte: String
        let option: Bool
    }

    private struct Ligne: Identifiable {
        let symbole: String
        let titre: String
        let texte: String
        var option = false
        var id: String { titre }
    }

    private var illustrees: [Illustree] {
        [Illustree(id: 0, image: "editeur", titre: tr("Écrivez"),
                   texte: tr("Un éditeur Markdown, le texte et l’aperçu côte à côte. Les listes se continuent, les images se glissent."),
                   option: false),
         Illustree(id: 1, image: "carte", titre: tr("Une liste de villes, une carte"),
                   texte: tr("Tapez quelques villes : md Viewer en dessine la carte. Un diagramme s’insère d’un geste."),
                   option: false),
         Illustree(id: 2, image: "ecrire-ia", titre: tr("Écrire avec Apple Intelligence"),
                   texte: tr("Un paragraphe, un tableau ou un diagramme sur demande, au clavier ou à la voix ; et des modèles prêts à remplir."),
                   option: true),
         Illustree(id: 3, image: "atelier", titre: tr("L’Atelier"),
                   texte: tr("Sur Mac, Claude, Codex ou Copilot écrivent dans vos documents, un passage à la fois. Vous voyez chaque modification, et vous gardez la main."),
                   option: true)]
    }

    private var etAussi: [Ligne] {
        [Ligne(symbole: "note.text", titre: tr("Les Pensées"),
               texte: tr("Un mur de post-it à côté du coffre, pour une idée en passant, à noter aussi par Siri.")),
         Ligne(symbole: "link", titre: tr("Des documents reliés"),
               texte: tr("Écrivez [[Titre]] pour citer un autre document du coffre ; « Cité par » montre qui le cite.")),
         Ligne(symbole: "clock.arrow.circlepath", titre: tr("Les révisions"),
               texte: tr("Chaque version reste dans l’historique : voyez ce qui a changé, et annulez un changement.")),
         Ligne(symbole: "square.text.square", titre: tr("Le widget Document"),
               texte: AchatAnalytic.surMac
                 ? tr("Un document du coffre sur votre bureau, toujours à jour.")
                 : tr("Un document du coffre sur l’écran d’accueil, toujours à jour.")),
         Ligne(symbole: "text.bubble", titre: tr("Des consignes pour l’assistant"),
               texte: tr("Une note sur un passage, ou une pensée « Tâche pour un agent » : l’assistant fait le travail et vous le rend."),
               option: true)]
    }

    private var nombreDePages: Int { illustrees.count + 1 }
    private var derniere: Bool { (page ?? 0) >= nombreDePages - 1 }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(tr("Nouveautés de la 1.7"))
                    .font(.headline)
                Spacer()
                if !derniere {
                    Button(tr("Passer")) { dismiss() }
                        .tint(.secondary)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 18)
            .padding(.bottom, 8)

            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(illustrees) { p in
                        pageIllustree(p)
                            .containerRelativeFrame(.horizontal)
                            .id(p.id)
                    }
                    pageEtAussi
                        .containerRelativeFrame(.horizontal)
                        .id(illustrees.count)
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollIndicators(.hidden)
            .scrollPosition(id: $page)
            // Sur le Duo plié, la page suivante dépassait sous la colonne de l'appareil photo.
            .clipped()

            HStack(spacing: 8) {
                ForEach(0..<nombreDePages, id: \.self) { i in
                    Circle()
                        .fill(i == (page ?? 0) ? Color.primary : Color.secondary.opacity(0.35))
                        .frame(width: 7, height: 7)
                }
            }
            .accessibilityHidden(true)
            .padding(.top, 10)

            Button {
                if derniere { dismiss() } else { withAnimation { page = (page ?? 0) + 1 } }
            } label: {
                Text(derniere ? tr("Continuer") : tr("Suivant"))
                    .font(.headline)
                    .frame(maxWidth: 400)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(orange)
            .keyboardShortcut(.defaultAction)
            .padding(.horizontal, 28)
            .padding(.vertical, 16)
        }
        .presentationSizing(.page)
        #if targetEnvironment(macCatalyst)
        .frame(minWidth: 520, minHeight: 720)
        #endif
    }

    // MARK: - Pages

    private func pageIllustree(_ p: Illustree) -> some View {
        VStack(spacing: 14) {
            if let image = Self.illustration(p.image, langue: loc.code) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
                    .frame(maxHeight: .infinity)
                    .accessibilityHidden(true)
            } else {
                Spacer()
            }
            VStack(spacing: 6) {
                pastille(option: p.option)
                Text(p.titre)
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.center)
                Text(p.texte)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: 480)
        }
        .padding(.horizontal, 28)
        .padding(.top, 6)
    }

    private var pageEtAussi: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(tr("Et aussi"))
                    .font(.title2.weight(.bold))
                ForEach(etAussi) { n in
                    HStack(alignment: .top, spacing: 16) {
                        Image(systemName: n.symbole)
                            .font(.title2)
                            .foregroundStyle(n.option ? orange : Color.accentColor)
                            .frame(width: 36)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(n.titre).font(.headline)
                            Text(n.texte)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            if n.option { pastille(option: true).padding(.top, 2) }
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 12)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    /// « Pour tous », ou « Option Analytic » (et si elle est achetée, active sur cet appareil).
    private func pastille(option: Bool) -> some View {
        let texte = option
            ? (achat.acces ? tr("Option Analytic · active sur cet appareil") : tr("Option Analytic"))
            : tr("Pour tous")
        return Text(texte)
            .font(.caption.weight(.semibold))
            .foregroundStyle(option ? orange : Color.accentColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill((option ? orange : Color.accentColor).opacity(0.14)))
    }

    /// La capture du site dans la langue de l'app, l'anglais à défaut (hi, ru et uk n'ont pas celle
    /// d'Apple Intelligence, qui ne parle pas encore ces langues).
    static func illustration(_ nom: String, langue: String) -> UIImage? {
        for l in [langue, "en"] {
            if let url = Bundle.main.url(forResource: nom, withExtension: "jpg", subdirectory: "Nouveautes/\(l)"),
               let image = UIImage(contentsOfFile: url.path) {
                return image
            }
        }
        return nil
    }
}

/// Les nouveautés s'ouvrent seules une fois, au premier lancement d'une version qui en a ; ensuite,
/// à la demande (`okiaNouveautes` : Réglages, menu Aide du Mac). Jamais pendant un harnais de capture
/// ou d'essai (une variable `OKIA_…`), sauf `OKIA_NOUVEAUTES=1`, qui les force.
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
            // Pas de `fermerEnTirant` : tirer vers la droite y revient à la page précédente.
            .sheet(isPresented: $ouvertes) { NouveautesView() }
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
