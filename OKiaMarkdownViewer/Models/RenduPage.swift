import UIKit
import WebKit

// 1.7 — La première page d'un document, rendue par le moteur du lecteur (`Web/renderer.html`), au
// thème clair. Partagée par la vignette Quick Look (`Vignette/ThumbnailProvider.swift`) et par le
// widget du dernier document ajouté (`WidgetDocuments`) : Quick Look, appelé depuis l'app, rend la
// vignette texte du système et non la nôtre (vu au simulateur le 9/12/2026), l'app la rend donc
// elle-même.

/// Rend le document dans une page hors écran, puis en tire le haut en PDF : une page web hors écran
/// ne se dessine pas (sa photo sort blanche, vu au simulateur), son impression si.
final class RenduPage: NSObject, WKNavigationDelegate {
    /// Une page étroite, au rapport d'une feuille A4 : le texte reste lisible dans une petite vignette.
    static let page = CGSize(width: 440, height: 440 * 1.3)

    private let texte: String
    private let nom: String
    /// 1.7 : la taille de la page, en points CSS ; le widget d'un document la prend à son rapport.
    private let taillePage: CGSize
    private var fenetre: UIWindow?
    private var web: WKWebView?
    private var fin: ((Data?) -> Void)?

    init(texte: String, nom: String, page: CGSize = RenduPage.page) {
        self.texte = HautDocument.texte(texte)
        self.nom = nom
        self.taillePage = page
    }

    func prendre(_ fin: @escaping (Data?) -> Void) {
        self.fin = fin
        guard let page = Bundle.main.url(forResource: "renderer", withExtension: "html", subdirectory: "Web") else {
            finir(nil); return
        }
        let reglages = WKWebViewConfiguration()
        reglages.defaultWebpagePreferences.allowsContentJavaScript = true
        let web = WKWebView(frame: CGRect(origin: .zero, size: taillePage), configuration: reglages)
        web.navigationDelegate = self
        web.overrideUserInterfaceStyle = .light
        web.backgroundColor = .white
        web.isOpaque = true
        // Une page web ne se dessine que dans une fenêtre : une fenêtre invisible, hors écran.
        let fenetre = UIWindow(frame: CGRect(origin: CGPoint(x: -10_000, y: 0), size: taillePage))
        fenetre.overrideUserInterfaceStyle = .light
        fenetre.addSubview(web)
        fenetre.isHidden = false
        self.fenetre = fenetre
        self.web = web
        // Un rendu qui traîne ne bloque pas le Finder : la page est prise telle qu'elle est.
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in self?.photographier() }
        web.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let corps = """
        window.okiaAnalytic = false; window.okiaEdition = false;
        if (!window.OKIA) return false;
        window.OKIA.setTheme('okia');
        await window.OKIA.render(md, nom);
        var style = document.createElement('style');
        style.textContent = '.okia-agrandir{display:none !important}'
          + (large ? '.markdown-body{padding-left:32px !important;padding-right:32px !important}' : '');
        document.head.appendChild(style);
        return true;
        """
        // 1.7 : une page en largeur (le très grand widget « Document ») passe en mode paysage, où la
        // colonne n'a presque plus de marge : on lui en redonne.
        let large = taillePage.width > taillePage.height
        webView.callAsyncJavaScript(corps, arguments: ["md": texte, "nom": nom, "large": large], in: nil, in: .page) { [weak self] _ in
            // Les images du web arrivent après le texte : un court délai pour qu'elles se posent.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self?.photographier() }
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finir(nil) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finir(nil) }

    private func photographier() {
        guard fin != nil, let web else { return }
        let reglage = WKPDFConfiguration()
        reglage.rect = CGRect(origin: .zero, size: taillePage)
        web.createPDF(configuration: reglage) { [weak self] resultat in
            self?.finir(try? resultat.get())
        }
    }

    private func finir(_ pdf: Data?) {
        guard let f = fin else { return }
        fin = nil
        web?.navigationDelegate = nil
        web?.removeFromSuperview()
        fenetre?.isHidden = true
        web = nil
        fenetre = nil
        f(pdf)
    }
}

extension RenduPage {
    /// La page en image, `largeur` pixels de large : pour l'app, qui n'a pas de contexte Quick Look.
    @MainActor
    static func image(texte: String, nom: String, largeur: CGFloat, page: CGSize = RenduPage.page) async -> UIImage? {
        let pdf: Data? = await withCheckedContinuation { suite in
            let rendu = RenduPage(texte: texte, nom: nom, page: page)
            rendu.prendre { pdf in
                _ = rendu  // gardé en vie jusqu'à la fin du rendu
                suite.resume(returning: pdf)
            }
        }
        guard let pdf, let feuille = CGDataProvider(data: pdf as CFData).flatMap(CGPDFDocument.init),
              let premiere = feuille.page(at: 1) else { return nil }
        let boite = premiere.getBoxRect(.mediaBox)
        let taille = CGSize(width: largeur, height: largeur * boite.height / max(boite.width, 1))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: taille, format: format).image { c in
            let ctx = c.cgContext
            ctx.setFillColor(UIColor.white.cgColor)
            ctx.fill(CGRect(origin: .zero, size: taille))
            ctx.translateBy(x: 0, y: taille.height)
            ctx.scaleBy(x: taille.width / boite.width, y: -taille.height / boite.height)
            ctx.translateBy(x: -boite.minX, y: -boite.minY)
            ctx.drawPDFPage(premiere)
        }
    }
}
