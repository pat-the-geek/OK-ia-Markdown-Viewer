import AppKit
import QuickLookThumbnailing
import WebKit

// 1.7 (build 272) — La vignette Quick Look du Finder, en AppKit : la jumelle Mac de
// `Vignette/ThumbnailProvider.swift`. L'extension Catalyst plantait dans le Finder (sa fenêtre hors
// écran demande une NSApplication, qu'une extension n'a pas), et le Finder retombait sur le texte
// brut du fichier (Patrick, 9/12/2026). Ici la page web se rend sans fenêtre : même moteur
// (`Web/renderer.html`), même page étroite au thème clair, même haut du document (`HautDocument`).
final class ThumbnailProvider: QLThumbnailProvider {

    /// Les rendus en cours, gardés en vie jusqu'à leur fin.
    private var enCours: [ObjectIdentifier: RenduPageMac] = [:]

    override func provideThumbnail(for request: QLFileThumbnailRequest,
                                   _ handler: @escaping (QLThumbnailReply?, Error?) -> Void) {
        let url = request.fileURL
        let acces = url.startAccessingSecurityScopedResource()
        let octets = try? Data(contentsOf: url, options: .mappedIfSafe)
        if acces { url.stopAccessingSecurityScopedResource() }
        guard let octets else { handler(nil, CocoaError(.fileReadNoPermission)); return }
        let part = octets.prefix(256 * 1024)
        let texte = String(data: part, encoding: .utf8) ?? String(decoding: part, as: UTF8.self)
        let taille = request.maximumSize
        let echelle = request.scale
        DispatchQueue.main.async {
            let rendu = RenduPageMac(texte: HautDocument.texte(texte), nom: url.lastPathComponent)
            let cle = ObjectIdentifier(rendu)
            self.enCours[cle] = rendu
            rendu.prendre { pdf in
                self.enCours[cle] = nil
                guard let pdf, let image = Self.image(pdf: pdf, dans: taille, echelle: echelle) else {
                    handler(nil, CocoaError(.fileReadCorruptFile)); return
                }
                // L'image passe par un fichier : Quick Look la pose telle quelle, sans question
                // de sens du repère.
                let fichier = FileManager.default.temporaryDirectory
                    .appendingPathComponent("vignette-\(UUID().uuidString).png")
                guard let dest = CGImageDestinationCreateWithURL(fichier as CFURL, "public.png" as CFString, 1, nil) else {
                    handler(nil, CocoaError(.fileWriteUnknown)); return
                }
                CGImageDestinationAddImage(dest, image, nil)
                guard CGImageDestinationFinalize(dest) else { handler(nil, CocoaError(.fileWriteUnknown)); return }
                handler(QLThumbnailReply(imageFileURL: fichier), nil)
            }
        }
    }

    /// La première page du PDF, en portrait, à la plus grande taille que Quick Look accepte.
    static func image(pdf: Data, dans taille: CGSize, echelle: CGFloat) -> CGImage? {
        guard let feuille = CGDataProvider(data: pdf as CFData).flatMap(CGPDFDocument.init),
              let premiere = feuille.page(at: 1) else { return nil }
        let boite = premiere.getBoxRect(.mediaBox)
        let rapport = boite.width / max(boite.height, 1)
        let cadre = taille.width / max(taille.height, 1) > rapport
            ? CGSize(width: taille.height * rapport, height: taille.height)
            : CGSize(width: taille.width, height: taille.width / rapport)
        let l = max(Int(cadre.width * echelle), 1), h = max(Int(cadre.height * echelle), 1)
        guard let ctx = CGContext(data: nil, width: l, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: l, height: h))
        // Un contexte bitmap a, comme le PDF, l'origine en bas : pas de retournement.
        ctx.scaleBy(x: CGFloat(l) / boite.width, y: CGFloat(h) / boite.height)
        ctx.translateBy(x: -boite.minX, y: -boite.minY)
        ctx.drawPDFPage(premiere)
        return ctx.makeImage()
    }
}

/// `RenduPage` en AppKit : la page web hors de toute fenêtre, puis son haut en PDF.
final class RenduPageMac: NSObject, WKNavigationDelegate {
    static let page = CGSize(width: 440, height: 440 * 1.3)

    private let texte: String
    private let nom: String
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
        let web = WKWebView(frame: CGRect(origin: .zero, size: Self.page))
        web.navigationDelegate = self
        web.appearance = NSAppearance(named: .aqua)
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
        web = nil
        f(pdf)
    }
}
