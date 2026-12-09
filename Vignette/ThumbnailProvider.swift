import UIKit
import QuickLookThumbnailing
import WebKit

// 1.7 — La vignette Quick Look (Patrick, 9/12/2026 : « placer le rendu des images dans les vignettes
// Quick Look ») : dans le Finder et dans Fichiers, l'icône d'un document Markdown montre le haut de sa
// première page, rendue par le moteur du lecteur — titres, images, tableaux, diagrammes — au lieu
// d'une icône générique. Même page que l'aperçu (`Web/renderer.html`, copiée dans l'extension),
// toujours au thème clair : une vignette est une page de papier.
//
// Limites, celles de l'aperçu : seul le fichier est lisible, pas son dossier — une image rangée à côté
// ne s'affiche pas ; intégrée (`data:`) ou du web, si.
final class ThumbnailProvider: QLThumbnailProvider {

    /// Les rendus en cours, gardés en vie jusqu'à leur fin.
    private var enCours: [ObjectIdentifier: RenduVignette] = [:]

    override func provideThumbnail(for request: QLFileThumbnailRequest,
                                   _ handler: @escaping (QLThumbnailReply?, Error?) -> Void) {
        let url = request.fileURL
        let acces = url.startAccessingSecurityScopedResource()
        let octets = try? Data(contentsOf: url, options: .mappedIfSafe)
        if acces { url.stopAccessingSecurityScopedResource() }
        guard let octets else { handler(nil, CocoaError(.fileReadNoPermission)); return }
        // Le haut du document suffit : la vignette n'en montre qu'une page.
        let part = octets.prefix(256 * 1024)
        let texte = String(data: part, encoding: .utf8) ?? String(decoding: part, as: UTF8.self)
        let taille = request.maximumSize
        DispatchQueue.main.async {
            let rendu = RenduVignette(texte: texte, nom: url.lastPathComponent)
            let cle = ObjectIdentifier(rendu)
            self.enCours[cle] = rendu
            rendu.prendre { pdf in
                self.enCours[cle] = nil
                guard let pdf, let feuille = CGDataProvider(data: pdf as CFData).flatMap(CGPDFDocument.init),
                      let premiere = feuille.page(at: 1) else {
                    handler(nil, CocoaError(.fileReadCorruptFile)); return
                }
                // Une page en portrait, à la plus grande taille que Quick Look accepte.
                let boite = premiere.getBoxRect(.mediaBox)
                let rapport = boite.width / max(boite.height, 1)
                let cadre = taille.width / max(taille.height, 1) > rapport
                    ? CGSize(width: taille.height * rapport, height: taille.height)
                    : CGSize(width: taille.width, height: taille.width / rapport)
                handler(QLThumbnailReply(contextSize: cadre) { () -> Bool in
                    guard let ctx = UIGraphicsGetCurrentContext() else { return false }
                    ctx.setFillColor(UIColor.white.cgColor)
                    ctx.fill(CGRect(origin: .zero, size: cadre))
                    // Le PDF a l'origine en bas, le contexte UIKit en haut.
                    ctx.translateBy(x: 0, y: cadre.height)
                    ctx.scaleBy(x: cadre.width / boite.width, y: -cadre.height / boite.height)
                    ctx.translateBy(x: -boite.minX, y: -boite.minY)
                    ctx.drawPDFPage(premiere)
                    return true
                }, nil)
            }
        }
    }
}

/// Rend le document dans une page hors écran, puis en tire le haut en PDF : une page web hors écran
/// ne se dessine pas (sa photo sort blanche, vu au simulateur), son impression si.
private final class RenduVignette: NSObject, WKNavigationDelegate {
    /// Une page étroite, au rapport d'une feuille A4 : le texte reste lisible dans une petite vignette.
    private static let page = CGSize(width: 440, height: 440 * 1.3)

    private let texte: String
    private let nom: String
    private var fenetre: UIWindow?
    private var web: WKWebView?
    private var fin: ((Data?) -> Void)?

    init(texte: String, nom: String) {
        self.texte = texte
        self.nom = nom
    }

    func prendre(_ fin: @escaping (Data?) -> Void) {
        self.fin = fin
        guard let page = Bundle.main.url(forResource: "renderer", withExtension: "html", subdirectory: "Web") else {
            finir(nil); return
        }
        let reglages = WKWebViewConfiguration()
        reglages.defaultWebpagePreferences.allowsContentJavaScript = true
        let web = WKWebView(frame: CGRect(origin: .zero, size: Self.page), configuration: reglages)
        web.navigationDelegate = self
        web.overrideUserInterfaceStyle = .light
        web.backgroundColor = .white
        web.isOpaque = true
        // Une page web ne se dessine que dans une fenêtre : une fenêtre invisible, hors écran.
        let fenetre = UIWindow(frame: CGRect(origin: CGPoint(x: -10_000, y: 0), size: Self.page))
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
        style.textContent = '.okia-agrandir{display:none !important}';
        document.head.appendChild(style);
        return true;
        """
        webView.callAsyncJavaScript(corps, arguments: ["md": texte, "nom": nom], in: nil, in: .page) { [weak self] _ in
            // Les images du web arrivent après le texte : un court délai pour qu'elles se posent.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self?.photographier() }
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finir(nil) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finir(nil) }

    private func photographier() {
        guard fin != nil, let web else { return }
        let reglage = WKPDFConfiguration()
        reglage.rect = CGRect(origin: .zero, size: Self.page)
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
