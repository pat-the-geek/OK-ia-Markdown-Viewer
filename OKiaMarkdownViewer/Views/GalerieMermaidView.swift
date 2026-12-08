import SwiftUI
import WebKit

/// 1.7 — Choisir un diagramme Mermaid en le voyant (Patrick, 8/12/2026 : « une liste des
/// diagrammes possibles, mais sous forme visuelle agréable à lire »). Chaque sorte est dessinée
/// par le moteur du lecteur (`Web/galerie-mermaid.html`) ; un toucher insère son exemple.
struct GalerieMermaidView: View {
    let choisir: (ModeleMermaid) -> Void
    @Environment(\.dismiss) private var dismiss
    private let modeles = ModeleMermaid.tous()

    var body: some View {
        NavigationStack {
            PageGalerieMermaid(modeles: modeles) { id in
                guard let m = modeles.first(where: { $0.id == id }) else { return }
                dismiss()
                choisir(m)
            }
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle(tr("Choisir un diagramme"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Annuler")) { dismiss() }
                }
            }
        }
    }
}

/// La page web de la galerie. Elle annonce qu'elle est prête, reçoit les modèles en JSON et
/// renvoie l'identifiant de celui qu'on touche.
private struct PageGalerieMermaid: UIViewRepresentable {
    let modeles: [ModeleMermaid]
    let choisi: (String) -> Void

    func makeCoordinator() -> Coordinateur { Coordinateur(self) }

    func makeUIView(context: Context) -> WKWebView {
        let controller = WKUserContentController()
        for nom in ["galerieMermaid", "galerieMermaidPrete", "galerieMermaidRendue"] {
            controller.add(context.coordinator, name: nom)
        }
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

    func updateUIView(_ vue: WKWebView, context: Context) { context.coordinator.parent = self }

    static func dismantleUIView(_ vue: WKWebView, coordinator: Coordinateur) {
        for nom in ["galerieMermaid", "galerieMermaidPrete", "galerieMermaidRendue"] {
            vue.configuration.userContentController.removeScriptMessageHandler(forName: nom)
        }
    }

    final class Coordinateur: NSObject, WKScriptMessageHandler {
        var parent: PageGalerieMermaid
        weak var vue: WKWebView?
        init(_ parent: PageGalerieMermaid) { self.parent = parent }

        func userContentController(_ uc: WKUserContentController, didReceive message: WKScriptMessage) {
            switch message.name {
            case "galerieMermaidPrete":
                guard let data = try? JSONEncoder().encode(parent.modeles),
                      let json = String(data: data, encoding: .utf8) else { return }
                vue?.evaluateJavaScript("window.OKIA_GALERIE(\(json)); 0;")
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
