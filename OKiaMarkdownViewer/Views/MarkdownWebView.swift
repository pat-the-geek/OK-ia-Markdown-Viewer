import SwiftUI
import WebKit
import CryptoKit

/// A diagram the user tapped, ready to be shown full-screen.
struct TappedDiagram: Identifiable, Equatable {
    let id = UUID()
    let svg: String
    let title: String
}

/// Wraps a WKWebView that renders Markdown + Mermaid via the bundled offline pipeline.
/// Markdown is injected through a script message / JSON-encoded literal — never concatenated
/// into HTML — so arbitrary document content cannot break out into markup.
struct MarkdownWebView: UIViewRepresentable {
    let document: MarkdownDocument
    @Binding var tapped: TappedDiagram?
    @Binding var tappedImage: TappedImage?
    var onTitle: (String) -> Void
    var webController: ReaderWebController
    var onExternalLink: (URL) -> Void
    /// Height of the floating title/search bar overlay, so content scrolls clear of it.
    var topInset: CGFloat = 0
    /// Draw the document header (big title + meta bar). The chat sheet turns it off: it
    /// already shows the title, and an H1 per render would eat the top of the thread.
    var showsHeader: Bool = true
    /// 1.7 : l'aperçu de l'éditeur. Un toucher y place le curseur du texte (`blocTouche`) au lieu
    /// d'ouvrir un diagramme ou une image en grand.
    var edition: Bool = false
    /// 1.7 : les cases d'une liste de tâches se cochent, et l'app l'écrit dans le fichier
    /// (`CasesACocher`) — le lecteur d'un document qui a un fichier où écrire.
    var casesModifiables: Bool = false

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let controller = WKUserContentController()
        for name in ["ready", "docMeta", "rendered", "renderError", "diagramTapped", "imageTapped", "toc", "miroir", "recouper", "tapPage", "carteTapped", "annotationsPosees", "entiteTapped", "wikiLien", "relationsEntites", "pontsEntites", "baliseEntites", "fichesEntites", "blocTouche", "langageTouche", "noteTouchee", "caseCochee", "champRempli", "positionLecture", "defilement", "apercusLiens", "codeQRLien", "codesQRLiens"] {
            controller.add(context.coordinator, name: name)
        }

        // Hand the app language to the web pipeline (meta bar label, etc.).
        controller.addUserScript(WKUserScript(
            source: Localization.shared.scriptLangue,
            injectionTime: .atDocumentStart, forMainFrameOnly: true))
        // Option Analytic : un tableau devient un graphique (graphiques.js).
        controller.addUserScript(WKUserScript(
            source: AchatAnalytic.partage.scriptPage,
            injectionTime: .atDocumentStart, forMainFrameOnly: true))

        let config = WKWebViewConfiguration()
        config.userContentController = controller
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        // 1.7 : les images locales du document, lues à la demande (`ImagesServies`).
        config.setURLSchemeHandler(ServeurImages(), forURLScheme: ImagesServies.schema)

        let webView = VueWebLecteur(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        // Les marges du système, posées à la main en haut et en bas (VueWebLecteur), jamais sur
        // les côtés : les côtés sont tenus par la page elle-même (`env(safe-area-inset-*)` dans
        // style.css), qui protège l'encoche des iPhone. `.always` laissait sur le Duo un vide de
        // 84 points sous la colonne réservée ; `.scrollableAxes` l'ajoutait et le retirait tour à
        // tour pendant que WebKit remettait la page en forme — la page changeait de largeur dix
        // fois par seconde et tremblait (Duo, conversion ouverte à côté du rapport).
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        // Pas de rebond de côté non plus (voir `VueWebLecteur`).
        webView.scrollView.alwaysBounceHorizontal = false
        webView.scrollView.bouncesHorizontally = false
        webView.scrollView.showsHorizontalScrollIndicator = false
        #if !targetEnvironment(macCatalyst)
        // Sous la barre, le flou progressif du Liquid Glass. Sur le Duo, grand écran, le système
        // choisissait le bord dur — une barre opaque coupée d'un filet, comme sur iPad (Patrick).
        webView.scrollView.topEdgeEffect.style = .soft
        #endif

        context.coordinator.webView = webView
        webController.webView = webView
        loadRenderer(into: webView)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        // Inset the scroll content below the floating title/search bar overlay.
        (webView as? VueWebLecteur)?.margeHaute = max(0, topInset)

        // Re-render only when the document actually changes.
        // Le résumé et la discussion fabriquent leur document dans `body` : un nouvel identifiant
        // à chaque passage, pour le même texte. Dans la seconde partie, le lecteur voisin relance
        // ce `body` sans arrêt (traduction, défilement) : la page se rendait des milliers de fois
        // et revenait en haut, impossible à faire défiler. Même nom, même texte : on garde la page.
        if context.coordinator.loadedDocumentID != document.id,
           context.coordinator.loadedText == document.text,
           context.coordinator.loadedFilename == document.filename {
            context.coordinator.loadedDocumentID = document.id
        }
        // Une case cochée ou un champ rempli dans la page vient d'écrire ce texte : la page le
        // montre déjà, elle reste telle quelle.
        if context.coordinator.loadedDocumentID != document.id,
           let deja = webController.texteDejaAffiche,
           context.coordinator.loadedFilename == document.filename,
           document.text == deja || AnnotationsIntegrees.sans(document.text) == deja {
            webController.texteDejaAffiche = nil
            context.coordinator.loadedDocumentID = document.id
            context.coordinator.loadedText = document.text
        }
        if context.coordinator.loadedDocumentID != document.id {
            context.coordinator.parent = self
            if context.coordinator.pageReady {
                context.coordinator.renderCurrentDocument()
            }
        }
        context.coordinator.parent = self
        // L'option achetée ou rendue pendant la lecture : les graphiques viennent ou s'en vont.
        if context.coordinator.pageReady, context.coordinator.analytic != AchatAnalytic.partage.acces {
            context.coordinator.analytic = AchatAnalytic.partage.acces
            webView.evaluateJavaScript("window.OKIA_GRAPHIQUES && window.OKIA_GRAPHIQUES.permettre(\(AchatAnalytic.partage.acces));")
            webView.evaluateJavaScript("window.OKIA_ENTITES_GRAPHE && window.OKIA_ENTITES_GRAPHE.permettre(\(AchatAnalytic.partage.acces));")
        }
    }

    /// 1.7 — Ce qui distingue un document d'un autre pour « Ouverture en cours… » : son fichier, sinon
    /// son nom. Le même fichier relu (une mise à jour, une écriture de l'éditeur) n'est pas une ouverture.
    static func cle(_ d: MarkdownDocument) -> String {
        d.sourceURL?.standardizedFileURL.absoluteString ?? d.filename
    }

    private func loadRenderer(into webView: WKWebView) {
        guard let webDir = Bundle.main.url(forResource: "renderer", withExtension: "html", subdirectory: "Web")
                ?? Bundle.main.url(forResource: "renderer", withExtension: "html") else {
            return
        }
        let baseDir = webDir.deletingLastPathComponent()
        webView.loadFileURL(webDir, allowingReadAccessTo: baseDir)
    }

    // MARK: - Coordinator

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        var parent: MarkdownWebView
        weak var webView: WKWebView?
        var pageReady = false
        var loadedDocumentID: UUID?
        var loadedText: String?
        var loadedFilename: String?
        /// La clé (`cle`) du document parti au rendu : la page la confirme en disant « rendered ».
        var cleEnRendu: String?
        /// L'option Analytic telle que la page la connaît.
        var analytic: Bool?
        /// Les images `data:` déjà confiées à la page (`window.__okiaImages`), par clé : remise à zéro
        /// quand la page se charge.
        var imagesEnvoyees: Set<String> = []

        init(_ parent: MarkdownWebView) {
            self.parent = parent
            super.init()
            // 1.7 : un dossier autorisé (`BandeauImagesDossier`) — ses images se lisent désormais.
            NotificationCenter.default.addObserver(self, selector: #selector(dossierAutorise),
                                                   name: .okiaDossierAutorise, object: nil)
        }

        @objc private func dossierAutorise() {
            guard pageReady else { return }
            renderCurrentDocument()
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            pageReady = true
            imagesEnvoyees = []
            renderCurrentDocument()
        }

        /// Intercept link taps: open web/mail/tel links externally instead of replacing the
        /// rendered document. Allow the initial file:// load and same-page (#anchor) fragments.
        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard navigationAction.navigationType == .linkActivated,
                  let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }
            let scheme = url.scheme?.lowercased() ?? ""
            // Same document fragment (#heading) → let it scroll in place.
            if scheme == "file" {
                decisionHandler(.allow)
                return
            }
            // 1.6 : un lien vers un document du coffre ou une entité (`LiensCoffre`) passe à l'app.
            if ["http", "https", "mailto", "tel", "mdviewer"].contains(scheme) {
                decisionHandler(.cancel)
                parent.onExternalLink(url)
                return
            }
            decisionHandler(.cancel)
        }

        /// Handle target="_blank" links (which would otherwise open a blank view or replace content).
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = navigationAction.request.url, let scheme = url.scheme?.lowercased(),
               ["http", "https", "mailto", "tel"].contains(scheme) {
                parent.onExternalLink(url)
            }
            return nil
        }

        /// 1.7 : l'appui long sur un lien vers un document du coffre montre sa carte (vignette, titre,
        /// premières lignes), avec « Ouvrir » et « Copier le lien md Viewer ». Les autres liens gardent
        /// le menu de WebKit : ses actions arrivent en suggestion (`suggestedActions`) ; une configuration
        /// nil ou sans actions n'en montrerait aucun.
        func webView(_ webView: WKWebView, contextMenuConfigurationForElement elementInfo: WKContextMenuElementInfo,
                     completionHandler: @escaping (UIContextMenuConfiguration?) -> Void) {
            guard !parent.edition, let url = elementInfo.linkURL, LienWeb.estLienCoffre(url) else {
                completionHandler(UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { UIMenu(children: $0) })
                return
            }
            Task { @MainActor in
                let carte = await LienWeb.carteCoffre(url)
                let ouvrir = UIAction(title: tr("Ouvrir"), image: UIImage(systemName: "doc.text")) { [weak self] _ in
                    self?.parent.onExternalLink(url)
                }
                let copier = UIAction(title: tr("Copier le lien md Viewer"), image: UIImage(systemName: "link")) { _ in
                    UIPasteboard.general.string = url.absoluteString
                }
                let apercu: UIContextMenuContentPreviewProvider? = carte.map { c in
                    {
                        let h = UIHostingController(rootView: CarteLienCoffreView(carte: c))
                        h.preferredContentSize = CGSize(width: 340, height: CarteLienCoffreView.hauteur(c))
                        return h
                    }
                }
                completionHandler(UIContextMenuConfiguration(identifier: nil, previewProvider: apercu) { _ in
                    UIMenu(children: [ouvrir, copier])
                })
            }
        }

        /// Toucher l'aperçu ouvre le lien, comme un toucher sur le lien.
        func webView(_ webView: WKWebView, contextMenuForElement elementInfo: WKContextMenuElementInfo,
                     willCommitWithAnimator animator: UIContextMenuInteractionCommitAnimating) {
            guard !parent.edition, let url = elementInfo.linkURL else { return }
            animator.addCompletion { [weak self] in self?.parent.onExternalLink(url) }
        }

        func renderCurrentDocument() {
            guard webView != nil else { return }
            let doc = parent.document
            loadedDocumentID = doc.id
            loadedText = doc.text
            loadedFilename = doc.filename
            cleEnRendu = MarkdownWebView.cle(doc)
            // 1.7 : les images rangées à côté du document (`images/photo.jpg`) — la page ne lit que
            // ses propres fichiers. Lues hors du fil principal, passées en `data:` le temps du rendu.
            let source = doc.sourceURL.flatMap { $0.isFileURL ? $0 : nil }
            let illustre = doc.text.contains("![") || doc.text.range(of: "<img", options: .caseInsensitive) != nil
            let aCote = parent.showsHeader && doc.text.contains("data:")
            guard (source != nil && illustre) || aCote else {
                rendre(doc.text, images: [:], nom: doc.filename)
                return
            }
            let texte = doc.text
            let racine = source == nil ? nil : MainActor.assumeIsolated { VaultStore.partage.resolveFolder() }
            let id = doc.id
            // Tout le travail sur le texte, hors du fil principal : la frappe dans l'éditeur n'attend
            // jamais l'aperçu.
            Task { @MainActor [weak self] in
                let pret = await Task.detached(priority: .userInitiated) { () -> (texte: String, images: [String: String]) in
                    var t = texte
                    if let source, illustre, let r = ImagesLocales.integrer(texte, source: source, racine: racine) { t = r }
                    return aCote ? Self.imagesDeCote(t) : (t, [:])
                }.value
                guard let self, self.loadedDocumentID == id else { return }
                self.rendre(pret.texte, images: pret.images, nom: doc.filename)
            }
        }

        /// 1.7 — Les images `data:` mises de côté : chacune devient une clé dans le texte
        /// (`okia-image-embarquee:g…`, que `render.js` remplace par l'image une fois le texte rendu),
        /// et part à la page une seule fois (`rendre`). Un document illustré de 2 Mo ne passe plus en
        /// entier à chaque pause de la frappe dans l'éditeur : seul son texte, quelques kilo-octets.
        nonisolated static func imagesDeCote(_ texte: String) -> (texte: String, images: [String: String]) {
            guard !texte.contains("⟦image ") else { return (texte, [:]) }
            let (plie, adresses) = TexteEditable.replier(texte)
            guard !adresses.isEmpty else { return (texte, [:]) }
            var corps = plie
            var images: [String: String] = [:]
            for (marque, adresse) in adresses {
                let cle = "g" + SHA256.hash(data: Data(adresse.utf8)).prefix(8)
                    .map { String(format: "%02x", $0) }.joined()
                corps = corps.replacingOccurrences(of: marque, with: "okia-image-embarquee:" + cle)
                images[cle] = adresse
            }
            return (corps, images)
        }

        private func rendre(_ texte: String, images: [String: String], nom: String) {
            let nouvelles = images.filter { !imagesEnvoyees.contains($0.key) }
            let cles = Array(images.keys)
            guard let webView,
                  let imagesJSON = (try? JSONEncoder().encode(nouvelles)).flatMap({ String(data: $0, encoding: .utf8) }),
                  let clesJSON = (try? JSONEncoder().encode(cles)).flatMap({ String(data: $0, encoding: .utf8) }),
                  let mdJSON = jsonString(texte),
                  let nameJSON = jsonString(nom) else { return }
            let call = parent.showsHeader
                ? "window.OKIA.render(\(mdJSON), \(nameJSON))"
                : "window.OKIA.renderPlain(\(mdJSON))"
            // Le thème d'abord : posé après coup, il ferait clignoter la charte OK-ia.
            let theme = parent.webController.themeScript
            // L'option, avant le rendu : les tableaux reçoivent leur pastille de graphique avec elle.
            analytic = AchatAnalytic.partage.acces
            // La page ne garde que les images du document affiché : d'un document à l'autre, la
            // mémoire ne s'accumule pas.
            imagesEnvoyees = Set(cles)
            let images = "window.__okiaImages = (function (a, garder, n) { var r = {}; " +
                "garder.forEach(function (k) { if (a[k]) r[k] = a[k]; }); " +
                "for (var k in n) r[k] = n[k]; return r; })(window.__okiaImages || {}, \(clesJSON), \(imagesJSON)); "
            webView.evaluateJavaScript(images + "window.okiaAnalytic = \(AchatAnalytic.partage.acces); window.okiaEdition = \(parent.edition); window.okiaCases = \(parent.casesModifiables); window.okiaQRLiens = \(UserDefaults.standard.bool(forKey: CodeQRLien.cleOption)); window.OKIA && (\(theme), \(call));", completionHandler: nil)
        }

        private func jsonString(_ value: String) -> String? {
            guard let data = try? JSONEncoder().encode(value) else { return nil }
            return String(data: data, encoding: .utf8)
        }

        // MARK: WKScriptMessageHandler
        func userContentController(_ controller: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            switch message.name {
            case "docMeta":
                if let dict = message.body as? [String: Any], let title = dict["title"] as? String {
                    parent.onTitle(title)
                }
            case "diagramTapped":
                if let dict = message.body as? [String: Any], let svg = dict["svg"] as? String {
                    let title = (dict["title"] as? String) ?? ""
                    parent.tapped = TappedDiagram(svg: svg, title: title)
                }
            case "imageTapped":
                if let dict = message.body as? [String: Any], let src = dict["src"] as? String {
                    // Le zoom a sa propre page, sans le schéma des images servies.
                    parent.tappedImage = TappedImage(src: ImagesServies.enData(src))
                }
            case "codesQRLiens":
                // 1.7 : les petits codes QR des cartes de lien (option du lecteur), en PNG.
                guard let d = message.body as? [String: Any], let liens = d["liens"] as? [String] else { return }
                var r: [String: String] = [:]
                for l in liens.prefix(80) {
                    if let png = CodeQRLienView.image(l, echelle: 4)?.pngData() { r[l] = "data:image/png;base64," + png.base64EncodedString() }
                }
                guard let data = try? JSONSerialization.data(withJSONObject: r),
                      let json = String(data: data, encoding: .utf8) else { return }
                message.webView?.evaluateJavaScript("window.OKIA && window.OKIA.recevoirCodesQR && window.OKIA.recevoirCodesQR(\(json))", completionHandler: nil)
            case "codeQRLien":
                if let d = message.body as? [String: Any], let s = d["url"] as? String, let url = URL(string: s),
                   ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
                    parent.webController.codeQR = CodeQRLien(url: url, titre: d["titre"] as? String ?? "")
                }
            case "carteTapped":
                if let d = message.body as? [String: Any], let cfg = d["cfg"] as? String {
                    parent.webController.onCarte?(TappedCarte(cfg: cfg))
                }
            case "tapPage":
                parent.webController.onTapPage?()
            case "langageTouche":
                if let d = message.body as? [String: Any] {
                    parent.webController.onLangageTouche?(d["etiquette"] as? String ?? "", d["code"] as? String ?? "")
                }
            case "caseCochee":
                if let d = message.body as? [String: Any], let rang = d["rang"] as? Int {
                    parent.webController.onCaseCochee?(rang, d["coche"] as? Bool ?? false, d["texte"] as? String ?? "")
                }
            case "defilement":
                let loin = ((message.body as? [String: Any])?["loin"] as? Bool) ?? false
                if parent.webController.loinDuHaut != loin { parent.webController.loinDuHaut = loin }
            case "positionLecture":
                if let d = message.body as? [String: Any] { parent.webController.onPositionLecture?(d) }
            case "champRempli":
                if let d = message.body as? [String: Any], let rang = d["rang"] as? Int {
                    parent.webController.onChampRempli?(rang, d["libelle"] as? String ?? "", d["reponse"] as? String ?? "")
                }
            case "blocTouche":
                if let d = message.body as? [String: Any] {
                    parent.webController.onBlocTouche?(d["titre"] as? String ?? "", d["texte"] as? String ?? "")
                }
            case "entiteTapped":
                if let d = message.body as? [String: Any], let nom = d["nom"] as? String, !nom.isEmpty {
                    parent.webController.onEntite?(nom)
                }
            case "apercusLiens":
                // 1.7 : les liens vers un document du coffre — le lecteur en fait une carte (un lien
                // seul sur sa ligne) ou un aperçu au survol (render.js, `poserApercusLiens`).
                guard let d = message.body as? [String: Any], let liens = d["liens"] as? [String] else { return }
                weak var vue = message.webView
                Task { @MainActor in
                    var r: [String: Any] = [:]
                    for l in liens.prefix(60) {
                        if let u = URL(string: l), let c = await LienWeb.carteCoffre(u) { r[l] = LienWeb.donneesPage(c) }
                        else { r[l] = NSNull() }
                    }
                    guard let data = try? JSONSerialization.data(withJSONObject: r),
                          let json = String(data: data, encoding: .utf8) else { return }
                    vue?.evaluateJavaScript("window.OKIA && window.OKIA.poserApercusLiens && window.OKIA.poserApercusLiens(\(json))", completionHandler: nil)
                }
            case "wikiLien":
                if let d = message.body as? [String: Any], let nom = d["nom"] as? String, !nom.isEmpty {
                    parent.webController.onWikiLien?(nom)
                }
            case "relationsEntites":
                // Le diagramme des entités (entites-graphe.js) demande les relations du texte au
                // modèle de l'appareil ; la réponse revient à la page, ou null sans modèle.
                guard AchatAnalytic.partage.acces, let d = message.body as? [String: Any],
                      let cle = d["cle"] as? String, let entites = d["entites"] as? [String],
                      let texte = d["texte"] as? String else { return }
                let langue = d["langue"] as? String ?? "fr"
                weak var vue = message.webView
                Task { @MainActor in
                    let r = await RelationsEntites.relations(texte: texte, entites: entites, langue: langue)
                    let liste = r.flatMap { try? JSONEncoder().encode($0) }.flatMap { String(data: $0, encoding: .utf8) } ?? "null"
                    let c = (try? JSONEncoder().encode(cle)).flatMap { String(data: $0, encoding: .utf8) } ?? "\"\""
                    vue?.evaluateJavaScript("window.OKIA_ENTITES_GRAPHE && window.OKIA_ENTITES_GRAPHE.relations(\(c), \(liste));", completionHandler: nil)
                }
            case "pontsEntites":
                // Les ponts entre les grappes du diagramme des entités : Wikidata et le coffre
                // (`PontsEntites`), sans attendre le modèle.
                guard AchatAnalytic.partage.acces, let d = message.body as? [String: Any],
                      let cle = d["cle"] as? String, let entites = d["entites"] as? [String] else { return }
                weak var vue = message.webView
                Task { @MainActor in
                    let p = PontsEntites.ponts(entites: entites)
                    let liste = (try? JSONEncoder().encode(p)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
                    let c = (try? JSONEncoder().encode(cle)).flatMap { String(data: $0, encoding: .utf8) } ?? "\"\""
                    vue?.evaluateJavaScript("window.OKIA_ENTITES_GRAPHE && window.OKIA_ENTITES_GRAPHE.ponts(\(c), \(liste));", completionHandler: nil)
                }
            case "fichesEntites":
                // Le type, la couleur et la photo de chaque nom du diagramme des entités.
                guard AchatAnalytic.partage.acces else { return }
                FichesDiagramme.repondre(message.body, vue: message.webView)
            case "baliseEntites":
                // Le diagramme des entités se garde dans le fichier (`BaliseEntites`) : ses entrées
                // de calcul et le choix du diagramme, en commentaire sous le titre de la section.
                guard AchatAnalytic.partage.acces, let d = message.body as? [String: Any],
                      let json = d["json"] as? String else { return }
                BaliseEntites.inscrire(json, document: parent.document)
            case "noteTouchee":
                // 1.7 : une note pour l'assistant touchée dans la page.
                if let id = (message.body as? [String: Any])?["id"] as? String { parent.webController.onNoteTouchee?(id) }
            case "annotationsPosees":
                let orphelines = (message.body as? [String: Any])?["orphelines"] as? [String] ?? []
                parent.webController.onAnnotationsOrphelines?(orphelines)
            case "miroir":
                if let copie = message.body as? [String: Any] { parent.webController.onMiroir?(copie) }
            case "recouper":
                parent.webController.onRecouper?()
            case "toc":
                if let dict = message.body as? [String: Any], let raw = dict["items"] as? [[String: Any]] {
                    let items: [TOCItem] = raw.compactMap { entry in
                        guard let id = entry["id"] as? String, let text = entry["text"] as? String else { return nil }
                        let level = (entry["level"] as? Int) ?? (entry["level"] as? Double).map(Int.init) ?? 1
                        return TOCItem(id: id, level: level, text: text)
                    }
                    parent.webController.toc = items
                }
            case "rendered":
                // Un nouveau rendu efface les annotations : la page les reprend aussitôt.
                parent.webController.reposerAnnotations()
                parent.webController.reapplyFontScale()
                parent.webController.teindreFond()
                parent.webController.onRendered?()
                if parent.webController.cleRendue != cleEnRendu { parent.webController.cleRendue = cleEnRendu }
                // Un document qui s'ouvre presque en haut s'ouvre tout en haut. La hauteur de la
                // barre de verre se mesure en deux temps, et le Duo change la largeur de la page
                // en cours de route : la page partait décalée de quelques dizaines de points, le
                // titre à moitié sous la barre. Plus loin, c'est un défilement voulu (la
                // discussion descend à la dernière question) : on n'y touche pas.
                if let vue = message.webView {
                    let defilement = vue.scrollView, haut = -defilement.adjustedContentInset.top
                    if defilement.contentOffset.y > haut, defilement.contentOffset.y < haut + 120 {
                        defilement.setContentOffset(CGPoint(x: defilement.contentOffset.x, y: haut), animated: false)
                    }
                }
                #if DEBUG
                // Harnais de capture : OKIA_SHOT_JS s'exécute une fois le document rendu — défiler
                // jusqu'à une section, ouvrir un aperçu — pour cadrer une capture sans toucher.
                if let js = ProcessInfo.processInfo.environment["OKIA_SHOT_JS"], !js.isEmpty,
                   let vue = message.webView {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { vue.evaluateJavaScript(js) }
                }
                #endif
            case "renderError":
                break
            default:
                break
            }
        }
    }
}

/// La vue web du lecteur : elle garde sa marge du haut — la place de la barre de verre — et une
/// page lue tout en haut reste tout en haut quand la vue change de taille (pliage du Duo,
/// rotation, Split View). Relevé au pliage : la marge restait juste (51,7 points), mais le
/// défilement finissait à 0 au lieu de −51,7, le titre sous la barre. `window.scrollTo(0, 0)`
/// ne s'en charge pas : il ignore la marge native. Plus bas dans le document, le repère de
/// lecture de WebKit est le bon : on n'y touche pas.
final class VueWebLecteur: WKWebView {
    var margeHaute: CGFloat = 0 {
        didSet { if abs(margeHaute - oldValue) > 0.5 { appliquerMarge() } }
    }

    private var tailleConnue: CGSize = .zero
    /// La page est-elle lue tout en haut ? Suivi au fil du défilement, sauf pendant un changement
    /// de taille : WebKit y recale lui-même le défilement, par étapes, et chacune ferait croire
    /// que le lecteur a quitté le haut.
    private var enHaut = true
    private var transitionJusqua = Date.distantPast
    private var suiviDefilement: NSKeyValueObservation?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard suiviDefilement == nil else { return }
        suiviDefilement = scrollView.observe(\.contentOffset) { [weak self] defilement, _ in
            MainActor.assumeIsolated {
                // La page ne se tire jamais de côté : un élément un peu trop large suffisait pour
                // qu'un doigt en biais emmène tout le texte hors de ses marges (Patrick, Duo plié,
                // B124). Les tableaux larges défilent dans leur propre cadre, pas ici.
                if defilement.contentOffset.x != 0, defilement.zoomScale <= defilement.minimumZoomScale + 0.01 {
                    defilement.contentOffset.x = 0
                }
                guard let self, Date() > self.transitionJusqua else { return }
                self.enHaut = defilement.contentOffset.y <= -defilement.adjustedContentInset.top + 1
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        appliquerMarge()
        guard bounds.size != tailleConnue else { return }
        let premiereFois = tailleConnue == .zero
        tailleConnue = bounds.size
        guard enHaut, !premiereFois else { return }
        transitionJusqua = Date().addingTimeInterval(1.0)
        // WebKit recale son défilement après la mise en page : on repasse derrière lui, deux fois.
        for delai in [0.15, 0.6] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delai) { [weak self] in
                guard let self else { return }
                self.scrollView.contentOffset.y = -self.scrollView.adjustedContentInset.top
            }
        }
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        appliquerMarge()
    }

    private func appliquerMarge() {
        let defilement = scrollView
        // Ce que le système ajoutait de lui-même en haut et en bas, plus la part de barre que sa
        // marge ne couvre pas.
        let haut = safeAreaInsets.top + margeHaute, bas = safeAreaInsets.bottom
        guard abs(defilement.contentInset.top - haut) > 0.5 || abs(defilement.contentInset.bottom - bas) > 0.5
        else { return }
        // Une page lue tout en haut reste en haut, titre visible sous la barre.
        let enHaut = defilement.contentOffset.y <= -defilement.adjustedContentInset.top + 1
        defilement.contentInset.top = haut
        defilement.contentInset.bottom = bas
        defilement.verticalScrollIndicatorInsets.top = margeHaute
        if enHaut { defilement.contentOffset.y = -defilement.adjustedContentInset.top }
    }
}
