import SwiftUI
import WebKit

/// 1.7 (1 bis) — L'éditeur d'une diapositive (TACHES-1.7.md) : son Markdown, et seulement le sien ;
/// son aperçu en 16:9, avec le thème et la marque du diaporama ; dessous, ses notes de l'orateur.
/// Le fichier ne change pas de forme : la diapositive recomposée (`recomposer`, dans
/// `presentation.js`, la note en commentaire à sa place habituelle) remplace l'ancienne dans
/// l'éditeur, d'un seul geste qu'« Annuler » défait.
struct EditeurDiapositiveView: View {
    /// Le texte de la diapositive, tel qu'il est dans l'éditeur (images repliées).
    let depart: String
    /// L'en-tête YAML du document : le thème, la transition que l'aperçu reprend.
    let entete: String?
    /// Déplie les images (« ⟦image N⟧ ») pour l'aperçu.
    let deplier: (String) -> String
    /// La diapositive recomposée, à mettre à la place de l'ancienne.
    let enregistrer: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var pont = PontDiapositive()
    @State private var corps = ""
    @State private var notes = ""
    @State private var pret = false
    @State private var apercu = ""
    @FocusState private var focus: Champ?
    private enum Champ { case corps, notes }

    var body: some View {
        NavigationStack {
            GeometryReader { g in
                let large = g.size.width >= 700
                Group {
                    if large {
                        VStack(spacing: 12) {
                            HStack(alignment: .top, spacing: 12) {
                                champTexte
                                apercuVue.frame(width: (g.size.width - 44) * 0.55)
                            }
                            champNotes.frame(height: min(180, g.size.height * 0.25))
                        }
                    } else {
                        VStack(spacing: 10) {
                            apercuVue
                            champTexte
                            champNotes.frame(height: min(140, g.size.height * 0.22))
                        }
                    }
                }
                .padding(16)
                .overlay { if !pret { ProgressView() } }
            }
            .navigationTitle(tr("Modifier la diapositive"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Annuler")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Terminé")) { terminer() }.disabled(!pret)
                }
            }
        }
        .onAppear {
            pont.surPret = {
                pont.separer(depart) { c, n in
                    corps = c; notes = n; pret = true
                    apercu = Self.pourApercu(c, entete: entete, deplier: deplier)
                    pont.montrer(apercu)
                    focus = .corps
                    #if DEBUG
                    // OKIA_DIAPO_ESSAI=<ajout au texte>|<nouvelle note> : la frappe que le clavier du
                    // simulateur ne fait pas, puis « Terminé ».
                    if let e = ProcessInfo.processInfo.environment["OKIA_DIAPO_ESSAI"]?.components(separatedBy: "|"), e.count == 2 {
                        corps += e[0].replacingOccurrences(of: "\\n", with: "\n"); notes = e[1]
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { terminer() }
                    }
                    #endif
                }
            }
        }
        // L'aperçu suit la frappe, sans courir après chaque lettre.
        .task(id: corps) {
            guard pret else { return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            let md = Self.pourApercu(corps, entete: entete, deplier: deplier)
            if md != apercu { apercu = md; pont.montrer(md) }
        }
    }

    private var champTexte: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(tr("Diapositive")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            TextEditor(text: $corps)
                .font(.system(.body, design: .monospaced))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .focused($focus, equals: .corps)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(Color(uiColor: .secondarySystemBackground), in: .rect(cornerRadius: 10))
        }
    }

    private var champNotes: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(tr("Notes de l’orateur")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            TextEditor(text: $notes)
                .focused($focus, equals: .notes)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(Color(uiColor: .secondarySystemBackground), in: .rect(cornerRadius: 10))
        }
    }

    private var apercuVue: some View {
        ApercuDiapositiveWebView(pont: pont)
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .clipShape(.rect(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(uiColor: .separator), lineWidth: 0.5))
            .accessibilityLabel(tr("Aperçu de la diapositive"))
    }

    private func terminer() {
        pont.recomposer(corps, notes) { md in
            if md != depart { enregistrer(md) }
            dismiss()
        }
    }

    /// Le Markdown que l'aperçu montre : l'en-tête du document (thème, transition) et la seule
    /// diapositive, montrée même masquée.
    static func pourApercu(_ corps: String, entete: String?, deplier: (String) -> String) -> String {
        let sans = corps.replacingOccurrences(of: #"<!--\s*okia:masquee\s*-->"#, with: "", options: .regularExpression)
        return (entete ?? "") + deplier(sans)
    }
}

/// Le lien avec la page de l'aperçu : `presentation.js` y découpe la diapositive et ses notes, et
/// la montre, seule, comme l'aperçu du présentateur.
@MainActor
final class PontDiapositive: NSObject, ObservableObject, WKNavigationDelegate {
    weak var vue: WKWebView?
    /// Appelé une fois, quand la page est prête — tout de suite si elle l'est déjà (la page locale
    /// peut finir de charger avant que la vue n'apparaisse).
    var surPret: (() -> Void)? {
        didSet { if charge { lancer() } }
    }
    private var charge = false

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        charge = true
        lancer()
    }

    private func lancer() {
        guard let f = surPret else { return }
        surPret = nil
        f()
    }

    func separer(_ md: String, fait: @escaping (String, String) -> Void) {
        guard let vue else { fait(md, ""); return }
        vue.callAsyncJavaScript("return window.OKIA_PRESENT.diapositiveSeule(md);", arguments: ["md": md],
                                in: nil, in: .page) { r in
            if case .success(let v) = r, let d = v as? [String: Any] {
                fait((d["corps"] as? String) ?? md, (d["notes"] as? String) ?? "")
            } else {
                fait(md, "")
            }
        }
    }

    func recomposer(_ corps: String, _ notes: String, fait: @escaping (String) -> Void) {
        guard let vue else { fait(corps); return }
        vue.callAsyncJavaScript("return window.OKIA_PRESENT.recomposer(corps, notes);",
                                arguments: ["corps": corps, "notes": notes], in: nil, in: .page) { r in
            if case .success(let v) = r, let md = v as? String { fait(md) } else { fait(corps) }
        }
    }

    /// Le texte suivi (1 bis) : chaque diapositive, son texte et ses notes.
    func texteSuivi(_ md: String, fait: @escaping ([ElementSuivi]) -> Void) {
        guard let vue else { fait([]); return }
        vue.callAsyncJavaScript("return window.OKIA_PRESENT.texteSuivi(md);", arguments: ["md": md],
                                in: nil, in: .page) { r in
            guard case .success(let v) = r, let l = v as? [[String: Any]] else { fait([]); return }
            fait(l.map { ElementSuivi(corps: ($0["corps"] as? String) ?? "", notes: ($0["notes"] as? String) ?? "",
                                      masquee: ($0["masquee"] as? Bool) ?? false) })
        }
    }

    /// Le fichier réécrit d'après le texte suivi ; nil si le découpage ne correspond plus.
    func deTexteSuivi(_ md: String, _ elements: [ElementSuivi], fait: @escaping (String?) -> Void) {
        guard let vue else { fait(nil); return }
        let l = elements.map { ["corps": $0.corps, "notes": $0.notes] }
        vue.callAsyncJavaScript("return window.OKIA_PRESENT.deTexteSuivi(md, elements);",
                                arguments: ["md": md, "elements": l], in: nil, in: .page) { r in
            if case .success(let v) = r, let md = v as? String { fait(md) } else { fait(nil) }
        }
    }

    /// Montre `md` (l'en-tête et la diapositive) : le diaporama repart de lui, en aperçu.
    func montrer(_ md: String) {
        guard charge, let vue else { return }
        vue.callAsyncJavaScript("""
            window.OKIA_PRESENT.start(md);
            window.OKIA_PRESENT.mode('apercu');
            if (window.OKIA_PRESENT.setMarque) window.OKIA_PRESENT.setMarque(\(ThemeMarque.json));
            window.OKIA_PRESENT.aller(0, true);
            """, arguments: ["md": md], in: nil, in: .page, completionHandler: nil)
    }
}

/// La page du diaporama, en aperçu d'une seule diapositive : sans bouton ni barre.
struct ApercuDiapositiveWebView: UIViewRepresentable {
    let pont: PontDiapositive

    func makeUIView(context: Context) -> WKWebView {
        let controller = WKUserContentController()
        controller.addUserScript(WKUserScript(source: Localization.shared.scriptLangue,
                                              injectionTime: .atDocumentStart, forMainFrameOnly: true))
        controller.addUserScript(WKUserScript(source: AchatAnalytic.partage.scriptPage,
                                              injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let config = WKWebViewConfiguration()
        config.userContentController = controller
        // Les images locales d'un document (`okia-image://`, build 280).
        config.setURLSchemeHandler(ServeurImages(), forURLScheme: ImagesServies.schema)
        let vue = WKWebView(frame: .zero, configuration: config)
        vue.isOpaque = false
        vue.backgroundColor = .clear
        vue.scrollView.isScrollEnabled = false
        vue.scrollView.contentInsetAdjustmentBehavior = .never
        vue.navigationDelegate = pont
        pont.vue = vue
        if let page = Bundle.main.url(forResource: "presentation", withExtension: "html", subdirectory: "Web")
            ?? Bundle.main.url(forResource: "presentation", withExtension: "html") {
            vue.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
        }
        return vue
    }

    func updateUIView(_ vue: WKWebView, context: Context) {}
}
