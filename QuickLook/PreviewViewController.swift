import UIKit
import QuickLook
import WebKit

// 1.7 — L'aperçu Quick Look (TACHES-1.8.md, « Ce que Telescopo fait » ; Patrick, 8/12/2026 : « On fait
// Quick Look ») : la barre d'espace dans le Finder, un document touché dans Fichiers, montrent le
// Markdown rendu par le moteur de md Viewer — diagrammes Mermaid, formules, tableaux, code — sans
// ouvrir l'app. La page est celle du lecteur (`Web/renderer.html`, copiée dans l'extension) ; le
// thème suit le jour et la nuit du système.
//
// Limites : Quick Look ne donne que le fichier lui-même, pas son dossier — une image rangée à côté
// (`images/photo.jpg`) ne s'affiche pas ; une image intégrée (`data:`) ou du web, si.
final class PreviewViewController: UIViewController, QLPreviewingController, WKNavigationDelegate {
    private var web: WKWebView!
    private var aRendre: (texte: String, nom: String)?
    private var termine: ((Error?) -> Void)?
    private var pagePrete = false

    /// Au-delà, le document est coupé : un aperçu doit venir vite.
    private static let tailleMax = 4 * 1024 * 1024

    override func loadView() {
        let reglages = WKWebViewConfiguration()
        reglages.defaultWebpagePreferences.allowsContentJavaScript = true
        web = WKWebView(frame: .zero, configuration: reglages)
        web.navigationDelegate = self
        web.isOpaque = false
        web.backgroundColor = .systemBackground
        web.scrollView.backgroundColor = .systemBackground
        view = web
    }

    func preparePreviewOfFile(at url: URL, completionHandler handler: @escaping (Error?) -> Void) {
        let acces = url.startAccessingSecurityScopedResource()
        defer { if acces { url.stopAccessingSecurityScopedResource() } }
        let octets: Data
        do { octets = try Data(contentsOf: url, options: .mappedIfSafe) } catch { handler(error); return }
        let part = octets.count > Self.tailleMax ? octets.prefix(Self.tailleMax) : octets
        let texte = String(data: part, encoding: .utf8)
            ?? String(decoding: part, as: UTF8.self)
        aRendre = (texte, url.lastPathComponent)
        termine = handler
        // Un rendu qui ne rend pas la main (un très gros document) ne bloque pas Quick Look : la page
        // se montre telle qu'elle est après six secondes.
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in self?.finir(nil) }
        guard let page = Bundle.main.url(forResource: "renderer", withExtension: "html", subdirectory: "Web") else {
            handler(CocoaError(.fileNoSuchFile)); return
        }
        web.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard !pagePrete else { return }
        pagePrete = true
        rendre()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finir(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finir(error)
    }

    /// Les liens ne naviguent pas : un aperçu n'est pas un navigateur.
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(navigationAction.navigationType == .linkActivated
                        && navigationAction.request.url?.fragment == nil ? .cancel : .allow)
    }

    private func rendre() {
        guard let (texte, nom) = aRendre else { finir(nil); return }
        // L'aperçu se rend au thème OK-ia (jour ou nuit suivant le système), sans les graphiques de
        // l'option Analytic : l'extension ne voit pas l'achat. Quick Look attend la fin du rendu,
        // diagrammes compris, avant de montrer la page.
        let corps = """
        window.okiaAnalytic = false; window.okiaEdition = false;
        if (!window.OKIA) return false;
        window.OKIA.setTheme('okia');
        await window.OKIA.render(md, nom);
        return true;
        """
        web.callAsyncJavaScript(corps, arguments: ["md": texte, "nom": nom], in: nil, in: .page) { [weak self] _ in
            self?.finir(nil)
        }
    }

    private func finir(_ erreur: Error?) {
        guard let h = termine else { return }
        termine = nil
        h(erreur)
    }

}
