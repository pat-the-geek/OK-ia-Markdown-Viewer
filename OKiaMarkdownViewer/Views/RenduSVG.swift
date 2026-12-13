import UIKit
import WebKit

/// Une image SVG rendue en image ordinaire, pour la vignette d'une carte de l'accueil (1.6) : un
/// article dont la couverture est une infographie SVG doit la montrer sur sa carte (Patrick,
/// 29/11/2026). `UIImage` ne décode pas le SVG ; WebKit, si.
///
/// Une page vide, invisible et jamais dans une fenêtre, dessine le SVG sur un canevas et rend un
/// JPEG : pas de capture d'écran (elle demanderait une vue affichée), rien à l'écran. Une seule
/// page sert à toutes les vignettes ; elle se libère après une minute sans usage.
@MainActor
enum RenduSVG {
    private static var page: WKWebView?
    private static var prete = false
    private static var liberation: Task<Void, Never>?

    /// L'image du SVG (`data:image/svg+xml…`), `largeur` pixels de large au plus ; nil si WebKit
    /// ne sait pas le lire.
    ///
    /// Au format des cartes (4:3) : le dessin entier, et les bandes qui restent peintes de sa
    /// couleur de fond (lue sur son bord). Le recadrage des photos (`Cadrage`) rognait une
    /// infographie 16:9 et coupait son texte (« 000 000 » au lieu de « 1 000 000 », 29/11/2026).
    /// `proportionsDuDessin` : l'image garde les proportions du SVG (l'aperçu d'une illustration),
    /// au lieu du format des cartes.
    static func image(_ dataURL: String, largeur: Int = 1280, proportionsDuDessin: Bool = false) async -> UIImage? {
        let dataURL = avecTaille(dataURL, largeur: largeur)
        guard let page = await pagePrete() else { return nil }
        liberation?.cancel()
        defer {
            liberation = Task {
                try? await Task.sleep(for: .seconds(60))
                guard !Task.isCancelled else { return }
                RenduSVG.page = nil
                RenduSVG.prete = false
            }
        }
        let script = """
            const img = new Image();
            img.src = src;
            try { await img.decode(); } catch (e) { return null; }
            let w = img.naturalWidth, h = img.naturalHeight;
            if (!w || !h) { w = 1600; h = 900; }
            // Le dessin seul, d'abord, pour lire sa couleur de fond au milieu de son bord haut.
            const W = Math.min(largeur, Math.round(w)), H = Math.round(W * (dessin ? h / w : 3 / 4));
            const k = Math.min(W / w, H / h);
            const dw = Math.round(w * k), dh = Math.round(h * k);
            const t = document.createElement('canvas');
            t.width = dw; t.height = dh;
            const gt = t.getContext('2d');
            gt.drawImage(img, 0, 0, dw, dh);
            let fond = '#ffffff';
            try {
              const p = gt.getImageData(Math.floor(dw / 2), Math.min(4, dh - 1), 1, 1).data;
              if (p[3] > 200) fond = 'rgb(' + p[0] + ',' + p[1] + ',' + p[2] + ')';
            } catch (e) {}
            const c = document.createElement('canvas');
            c.width = W; c.height = H;
            const g = c.getContext('2d');
            g.fillStyle = fond; g.fillRect(0, 0, W, H);
            g.drawImage(t, Math.round((W - dw) / 2), Math.round((H - dh) / 2));
            try { return c.toDataURL('image/jpeg', 0.86); } catch (e) { return null; }
            """
        guard let rendu = try? await page.callAsyncJavaScript(script, arguments: ["src": dataURL, "largeur": largeur, "dessin": proportionsDuDessin],
                                                              in: nil, contentWorld: .page) as? String,
              let virgule = rendu.firstIndex(of: ","),
              let donnees = Data(base64Encoded: String(rendu[rendu.index(after: virgule)...])) else { return nil }
        return UIImage(data: donnees)
    }

    /// Un SVG sans taille à lui (`width="100%"`, ou sans hauteur) : WebKit le dessine dans la boîte
    /// par défaut d'une image, 150 points de haut — 230 pixels de large pour l'illustration du plan
    /// de test de la 1.7, une vignette floue sur la carte (10/12/2026). Il prend la taille de son
    /// `viewBox`, agrandie jusqu'à `largeur`. Un SVG qui donne sa taille en pixels la garde.
    nonisolated static func avecTaille(_ dataURL: String, largeur: Int) -> String {
        guard let virgule = dataURL.firstIndex(of: ",") else { return dataURL }
        let entete = dataURL[..<virgule].lowercased()
        let corps = String(dataURL[dataURL.index(after: virgule)...])
        guard entete.hasPrefix("data:image/svg"),
              let code = entete.hasSuffix(";base64")
                ? Data(base64Encoded: corps, options: .ignoreUnknownCharacters).flatMap({ String(data: $0, encoding: .utf8) })
                : corps.removingPercentEncoding else { return dataURL }
        let ns = code as NSString
        let debut = ns.range(of: "<svg", options: .caseInsensitive)
        guard debut.location != NSNotFound else { return dataURL }
        let fin = ns.range(of: ">", range: NSRange(location: debut.location, length: ns.length - debut.location))
        guard fin.location != NSNotFound else { return dataURL }
        let plage = NSRange(location: debut.location, length: fin.location - debut.location)
        var balise = ns.substring(with: plage)
        func attribut(_ nom: String) -> String? {
            guard let re = try? NSRegularExpression(pattern: #"\s"# + nom + #"\s*=\s*["']([^"']*)["']"#, options: .caseInsensitive),
                  let m = re.firstMatch(in: balise, range: NSRange(location: 0, length: (balise as NSString).length)) else { return nil }
            return (balise as NSString).substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespaces)
        }
        let enPixels = { (v: String?) -> Bool in v.map { !$0.isEmpty && !$0.hasSuffix("%") } ?? false }
        if enPixels(attribut("width")) && enPixels(attribut("height")) { return dataURL }
        let vb = (attribut("viewBox") ?? "").split(whereSeparator: { $0 == " " || $0 == "," }).compactMap { Double($0) }
        guard vb.count == 4, vb[2] > 0, vb[3] > 0 else { return dataURL }
        let k = max(1, Double(largeur) / vb[2])
        balise = balise.replacingOccurrences(of: #"\s(width|height)\s*=\s*["'][^"']*["']"#, with: "",
                                             options: [.regularExpression, .caseInsensitive])
        balise = String(balise.prefix(4)) + " width=\"\(Int((vb[2] * k).rounded()))\" height=\"\(Int((vb[3] * k).rounded()))\""
            + String(balise.dropFirst(4))
        let nouveau = ns.replacingCharacters(in: plage, with: balise)
        return "data:image/svg+xml;base64," + Data(nouveau.utf8).base64EncodedString()
    }

    private static func pagePrete() async -> WKWebView? {
        if let page, prete { return page }
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let p = WKWebView(frame: CGRect(x: 0, y: 0, width: 16, height: 16), configuration: configuration)
        page = p
        let chargee = Chargement()
        p.navigationDelegate = chargee
        p.loadHTMLString("<!doctype html><html><body></body></html>", baseURL: nil)
        let ok = await chargee.attendre()
        p.navigationDelegate = nil
        prete = ok
        return ok ? p : nil
    }

    private final class Chargement: NSObject, WKNavigationDelegate {
        private var suite: CheckedContinuation<Bool, Never>?
        private var fini: Bool?

        func attendre() async -> Bool {
            if let fini { return fini }
            return await withCheckedContinuation { suite = $0 }
        }
        private func finir(_ ok: Bool) {
            guard fini == nil else { return }
            fini = ok
            suite?.resume(returning: ok)
            suite = nil
        }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finir(true) }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finir(false) }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finir(false) }
    }

    /// Depuis le calcul d'une vignette, hors du fil principal : attend le rendu, dix secondes au
    /// plus (comme le téléchargement d'une image, qui attend lui aussi).
    nonisolated static func imageEnAttente(_ dataURL: String) -> UIImage? {
        let fin = DispatchSemaphore(value: 0)
        let boite = Boite()
        Task { @MainActor in
            boite.image = await image(dataURL)
            fin.signal()
        }
        _ = fin.wait(timeout: .now() + 10)
        return boite.image
    }

    private final class Boite: @unchecked Sendable { var image: UIImage? }
}
