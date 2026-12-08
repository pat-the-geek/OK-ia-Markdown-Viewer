import SwiftUI
import WebKit

/// 1.7 — Choisir un diagramme Mermaid en le voyant (Patrick, 8/12/2026 : « une liste des
/// diagrammes possibles, mais sous forme visuelle agréable à lire »). Chaque sorte est dessinée
/// par le moteur du lecteur (`Web/galerie-mermaid.html`).
///
/// Puis, « facile et instinctif » (Patrick, 8/12/2026) : un toucher ouvre la sorte choisie en
/// grand, avec son exemple, facile à changer. On y dit ses données en une phrase et Apple
/// Intelligence redessine le diagramme ; « Insérer » le pose au curseur. En haut, les couleurs des
/// diagrammes de ce document (gardées dans son en-tête).
struct GalerieMermaidView: View {
    @Binding var palette: PaletteDiagrammes
    /// Le passage du curseur, pour « les villes du document ».
    let contexte: String
    let pcc: Bool
    /// Le code Mermaid choisi (sans les ```).
    let choisir: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    private let modeles = ModeleMermaid.tous()
    @State private var ouvert: ModeleMermaid?

    var body: some View {
        NavigationStack {
            PageMermaid(contenu: .galerie(modeles), palette: palette) { id in
                ouvert = modeles.first { $0.id == id }
            }
            .ignoresSafeArea(edges: .bottom)
            .safeAreaInset(edge: .top, spacing: 0) { ChoixPalette(palette: $palette) }
            .navigationTitle(tr("Choisir un diagramme"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Annuler")) { dismiss() }
                }
            }
            .navigationDestination(item: $ouvert) { m in
                DonneesDiagrammeView(modele: m, palette: $palette, contexte: contexte, pcc: pcc) { code in
                    dismiss()
                    choisir(code)
                }
            }
        }
    }
}

/// Les couleurs des diagrammes du document : une pastille par palette, la choisie entourée.
struct ChoixPalette: View {
    @Binding var palette: PaletteDiagrammes

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                Text(tr("Couleurs"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                ForEach(PaletteDiagrammes.allCases) { p in
                    Button { palette = p } label: {
                        HStack(spacing: 6) {
                            Pastille(couleurs: p.pastille)
                                .overlay(Circle().stroke(Color.accentColor, lineWidth: palette == p ? 2.5 : 0))
                            Text(p.nom)
                                .font(.subheadline)
                                .foregroundStyle(palette == p ? .primary : .secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(palette == p ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
        }
        .background(.bar)
    }
}

/// Trois couleurs en parts d'un disque.
struct Pastille: View {
    let couleurs: [UInt32]

    var body: some View {
        ZStack {
            ForEach(Array(couleurs.enumerated()), id: \.offset) { i, c in
                Circle()
                    .trim(from: CGFloat(i) / CGFloat(couleurs.count), to: CGFloat(i + 1) / CGFloat(couleurs.count))
                    .stroke(Color(rgb: c), lineWidth: 9)
                    .rotationEffect(.degrees(-90))
            }
        }
        .frame(width: 13, height: 13)
        .padding(4.5)
    }
}

private extension Color {
    init(rgb: UInt32) {
        self.init(red: Double((rgb >> 16) & 0xFF) / 255, green: Double((rgb >> 8) & 0xFF) / 255,
                  blue: Double(rgb & 0xFF) / 255)
    }
}

// MARK: - Vos données

/// La sorte choisie, en grand, avec son exemple. Une phrase et Apple Intelligence la redessinent.
private struct DonneesDiagrammeView: View {
    let modele: ModeleMermaid
    @Binding var palette: PaletteDiagrammes
    let contexte: String
    let pcc: Bool
    let inserer: (String) -> Void

    @State private var code = ""
    @State private var phrase = ""
    @State private var enCours = false
    @State private var erreur: String?
    @FocusState private var focus: Bool

    private var parPhrase: Bool { InsertionIA.disponible && InsertionIA.diagrammeParPhrase(modele.id) }
    private var codeActuel: String { code.isEmpty ? modele.code : code }

    var body: some View {
        VStack(spacing: 0) {
            PageMermaid(contenu: .apercu(codeActuel), palette: palette) { _ in }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            VStack(alignment: .leading, spacing: 8) {
                if parPhrase {
                    HStack(alignment: .bottom, spacing: 8) {
                        TextField(modele.exemplePhrase, text: $phrase, axis: .vertical)
                            .lineLimit(1...4)
                            .focused($focus)
                            .disabled(enCours)
                            .submitLabel(.go)
                            .onSubmit { Task { await dessiner() } }
                            .padding(.horizontal, 12).padding(.vertical, 9)
                            .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                        if enCours {
                            ProgressView().frame(width: 36, height: 36)
                        } else {
                            Button { Task { await dessiner() } } label: {
                                Image(systemName: "wand.and.stars").font(.title3).frame(width: 36, height: 36)
                            }
                            .disabled(phrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityLabel(tr("Dessiner avec mes données"))
                        }
                    }
                    Text(erreur ?? tr("Dites vos données en une phrase : Apple Intelligence redessine le diagramme. Relisez-le, le modèle peut se tromper."))
                        .font(.footnote)
                        .foregroundStyle(erreur == nil ? Color.secondary : Color.red)
                } else {
                    Text(tr("Insérez l’exemple, puis remplacez ses libellés et ses valeurs dans le texte : l’aperçu suit."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(.bar)
        }
        .safeAreaInset(edge: .top, spacing: 0) { ChoixPalette(palette: $palette) }
        .navigationTitle(modele.nom)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(tr("Insérer")) { inserer(codeActuel) }
                    .disabled(enCours)
            }
        }
        .interactiveDismissDisabled(enCours)
        #if DEBUG
        // Essais au simulateur, où l'on ne peut pas taper : la phrase vient de l'environnement.
        .onAppear {
            if phrase.isEmpty, let p = ProcessInfo.processInfo.environment["OKIA_PHRASE_DIAGRAMME"] { phrase = p }
        }
        #endif
    }

    private func dessiner() async {
        let p = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !enCours, !p.isEmpty else { return }
        focus = false
        enCours = true
        erreur = nil
        do {
            code = try await InsertionIA.diagramme(modele.id, phrase: p, contexte: contexte, pcc: pcc)
        } catch {
            erreur = error.localizedDescription
        }
        enCours = false
    }
}

// MARK: - La page web

/// La page de `galerie-mermaid.html` : toute la galerie, ou un diagramme en grand. Elle se
/// redessine quand le contenu ou les couleurs changent.
private struct PageMermaid: UIViewRepresentable {
    enum Contenu: Equatable {
        case galerie([ModeleMermaid])
        case apercu(String)
    }

    let contenu: Contenu
    let palette: PaletteDiagrammes
    let choisi: (String) -> Void

    private static let messages = ["galerieMermaid", "galerieMermaidPrete", "galerieMermaidRendue"]

    func makeCoordinator() -> Coordinateur { Coordinateur(self) }

    func makeUIView(context: Context) -> WKWebView {
        let controller = WKUserContentController()
        for nom in Self.messages { controller.add(context.coordinator, name: nom) }
        // La langue de l'app : les messages d'erreur de render.js la suivent.
        controller.addUserScript(WKUserScript(source: Localization.shared.scriptLangue,
                                              injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let config = WKWebViewConfiguration()
        config.userContentController = controller
        let vue = WKWebView(frame: .zero, configuration: config)
        vue.isOpaque = false
        vue.backgroundColor = .clear
        vue.scrollView.backgroundColor = .clear
        #if DEBUG
        vue.isInspectable = true
        #endif
        if let page = Bundle.main.url(forResource: "galerie-mermaid", withExtension: "html", subdirectory: "Web") {
            vue.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
        }
        context.coordinator.vue = vue
        return vue
    }

    func updateUIView(_ vue: WKWebView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.dessinerSiChange()
    }

    static func dismantleUIView(_ vue: WKWebView, coordinator: Coordinateur) {
        for nom in messages { vue.configuration.userContentController.removeScriptMessageHandler(forName: nom) }
    }

    final class Coordinateur: NSObject, WKScriptMessageHandler {
        var parent: PageMermaid
        weak var vue: WKWebView?
        private var prete = false
        private var dessine: (Contenu, PaletteDiagrammes)?
        init(_ parent: PageMermaid) { self.parent = parent }

        func dessinerSiChange() {
            guard prete else { return }
            if let d = dessine, d.0 == parent.contenu, d.1 == parent.palette { return }
            dessine = (parent.contenu, parent.palette)
            let p = parent.palette.rawValue
            switch parent.contenu {
            case .galerie(let modeles):
                guard let data = try? JSONEncoder().encode(modeles), let json = String(data: data, encoding: .utf8) else { return }
                vue?.evaluateJavaScript("window.OKIA_GALERIE(\(json), '\(p)'); 0;")
            case .apercu(let code):
                guard let data = try? JSONEncoder().encode([code]), let json = String(data: data, encoding: .utf8) else { return }
                vue?.evaluateJavaScript("window.OKIA_APERCU(\(json)[0], '\(p)'); 0;")
            }
        }

        func userContentController(_ uc: WKUserContentController, didReceive message: WKScriptMessage) {
            switch message.name {
            case "galerieMermaidPrete":
                prete = true
                dessinerSiChange()
            case "galerieMermaid":
                if let id = message.body as? String { parent.choisi(id) }
            case "galerieMermaidRendue":
                // Un exemple que Mermaid refuse est un défaut de l'app : il se voit au journal.
                if let rates = message.body as? Int, rates > 0 {
                    print("[GalerieMermaid] \(rates) aperçu(s) non dessiné(s)")
                }
            default: break
            }
        }
    }
}
