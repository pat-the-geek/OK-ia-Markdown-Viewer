import SwiftUI
import WebKit
import PDFKit

/// One heading entry of the document outline.
struct TOCItem: Identifiable, Equatable {
    let id: String      // DOM element id
    let level: Int      // 1…6
    let text: String
}

/// Result of a search call: total matches and the 1-based index of the current one.
struct SearchResult: Equatable {
    var count: Int
    var index: Int
}

/// Bridges SwiftUI ⇄ the reader WKWebView: outline, search navigation, PDF export.
@MainActor
final class ReaderWebController: ObservableObject {
    weak var webView: WKWebView?

    @Published var toc: [TOCItem] = []
    @Published var searchResult = SearchResult(count: 0, index: 0)
    /// 1.7 — Le document dont la page est dessinée (`MarkdownWebView.cle`) : tant que ce n'est pas
    /// celui qu'on lit, le lecteur montre « Ouverture en cours… » (Patrick, 19/12/2026).
    @Published var cleRendue: String?

    // MARK: Font size
    private(set) var fontScale: Double = 1.0

    func setFontScale(_ scale: Double) {
        fontScale = min(2.2, max(0.6, scale))
        eval("window.OKIA && window.OKIA.setFontScale(\(fontScale))")
    }

    /// Re-apply the stored scale (e.g. after a fresh render).
    func reapplyFontScale() {
        eval("window.OKIA && window.OKIA.setFontScale(\(fontScale))")
    }

    // MARK: Thème de lecture (1.3)
    /// Clé d'un `ReaderTheme`. Gardée ici pour être posée avant chaque rendu : sans cela, la
    /// page s'afficherait un instant aux couleurs OK-ia avant de basculer.
    private(set) var theme: String = ReaderTheme.okia.rawValue

    func setTheme(_ key: String) {
        theme = ReaderTheme(rawValue: key)?.rawValue ?? ReaderTheme.okia.rawValue
        eval("window.OKIA && window.OKIA.setTheme(\(jsString(theme)))")
        teindreFond()
    }

    /// Le fond de la vue, celui de la page (thème, jour ou nuit). Au-dessus du début du document,
    /// dans la marge du haut que le Duo ajoute, la vue transparente laissait voir le blanc de la
    /// fenêtre : une bande opaque sous le titre, là où la barre doit être de verre (Patrick).
    func teindreFond() {
        webView?.evaluateJavaScript("getComputedStyle(document.body).backgroundColor") { [weak self] r, _ in
            guard let css = r as? String, let vue = self?.webView else { return }
            let n = css.split(whereSeparator: { !"0123456789.".contains($0) }).compactMap { Double($0) }
            guard n.count >= 3, (n.count >= 4 ? n[3] : 1) > 0.5 else { return }
            vue.scrollView.backgroundColor = UIColor(red: n[0] / 255, green: n[1] / 255, blue: n[2] / 255, alpha: 1)
        }
    }

    // MARK: Duo — la colonne de droite rendue au texte
    /// Sur un appareil pliable, le système garde à droite une colonne pour la caméra, l'heure
    /// et le réseau : 84 points de marge sur toute la hauteur. Seul son haut est occupé. La page
    /// ne contourne plus que ce coin (`largeur` × `hauteur`, en points) ; ailleurs, le texte
    /// prend toute la largeur. (0, 0) rend la marge d'avant.
    private(set) var coinLibre: (largeur: Int, hauteur: Int, gauche: Bool) = (0, 0, false)

    func setCoinLibre(largeur: CGFloat, hauteur: CGFloat, aGauche: Bool = false) {
        coinLibre = (Int(largeur.rounded()), Int(hauteur.rounded()), aGauche)
        eval("window.OKIA && window.OKIA.setBordsLibres(\(coinLibreArguments))")
    }

    // MARK: Duo — le mode livre
    /// Reçoit la copie du document rendu, à chaque changement, tant que le miroir est suivi.
    var onMiroir: (([String: Any]) -> Void)?
    /// Une image vient de se charger : le texte n'a pas changé, mais les coupes de page, si.
    var onRecouper: (() -> Void)?
    /// Un toucher sur la page elle-même (ni lien, ni image, ni carte…).
    var onTapPage: (() -> Void)?
    /// 1.7 : une note pour l'assistant touchée dans la page (son identifiant).
    var onNoteTouchee: ((String) -> Void)?
    /// 1.7 : l'aperçu de l'éditeur touché — le titre de la section et le début du passage.
    var onBlocTouche: ((String, String) -> Void)?
    /// 1.7 : le badge du langage d'un bloc de code touché dans l'aperçu de l'éditeur (étiquette, code).
    var onLangageTouche: ((String, String) -> Void)?
    /// 1.7 : une case d'une liste de tâches touchée dans le lecteur (son rang, cochée ou non, le
    /// début du texte de son point).
    var onCaseCochee: ((Int, Bool, String) -> Void)?
    /// 1.7 : un champ de formulaire rempli dans le lecteur (son rang, son libellé, la réponse).
    var onChampRempli: ((Int, String, String) -> Void)?
    /// 1.7 : le texte qu'une case cochée ou un champ rempli vient d'écrire dans le fichier. La page
    /// le montre déjà : quand le document revient avec ce texte, elle n'est pas refaite. Refaite,
    /// elle redessinait ses diagrammes, sautait ailleurs et refermait le calendrier d'un champ date
    /// (Patrick, 13/12/2026).
    var texteDejaAffiche: String?
    /// Une carte à ouvrir en plein écran (depuis le livre).
    var onCarte: ((TappedCarte) -> Void)?
    /// 1.7 — Le code QR d'une carte de lien, à montrer en grand.
    @Published var codeQR: CodeQRLien?
    /// Une entité colorée touchée dans la page : son nom, pour ouvrir sa fiche.
    var onEntite: ((String) -> Void)?
    /// 1.6 : un lien `[[Titre]]` touché (`LiensCoffre`) : le document de ce nom, sinon l'entité.
    var onWikiLien: ((String) -> Void)?

    func suivreMiroir(_ actif: Bool) {
        eval("window.OKIA && window.OKIA.suivreMiroir(\(actif))")
    }

    func largeurNaturelle(_ fin: @escaping (CGFloat) -> Void) {
        webView?.evaluateJavaScript("window.OKIA ? window.OKIA.largeurNaturelle('gauche') : 0") { r, _ in
            fin(CGFloat((r as? NSNumber)?.doubleValue ?? 0))
        }
    }

    private(set) var margeOutils = 0
    /// La colonne du système est à gauche : le Duo tourné dans l'autre sens.
    private(set) var outilsAGauche = false

    func setMargeOutils(_ px: CGFloat, aGauche: Bool = false) {
        margeOutils = Int(px.rounded())
        outilsAGauche = aGauche
        eval("window.OKIA && window.OKIA.setMargeOutils(\(margeOutilsArguments))")
    }

    private var margeOutilsArguments: String { "\(margeOutils), '\(outilsAGauche ? "gauche" : "droite")'" }

    func setLargeurLivre(_ largeur: CGFloat) {
        eval("window.OKIA && window.OKIA.setLargeurLivre(\(Int(largeur.rounded())), 'gauche')")
    }

    private var coinLibreArguments: String {
        "\(coinLibre.largeur), \(coinLibre.hauteur), '\(coinLibre.gauche ? "gauche" : "droite")'"
    }

    /// L'expression JavaScript qui pose le thème — et la largeur libérée sur le Duo — à placer
    /// devant l'appel de rendu, séparée par une virgule : c'est une expression, pas une instruction.
    var themeScript: String {
        "window.OKIA.setTheme(\(jsString(theme))), window.OKIA.setBordsLibres(\(coinLibreArguments)), window.OKIA.setMargeOutils(\(margeOutilsArguments))"
    }

    // MARK: TOC
    func scrollToHeading(_ id: String) {
        lacherReprise()
        eval("window.OKIA && window.OKIA.scrollToHeading(\(jsString(id)))")
    }

    /// 1.6 : « Cité par », au pied du document : les documents du coffre qui le citent.
    func poserCitePar(_ elements: [[String: String]], titre: String) {
        guard let data = try? JSONSerialization.data(withJSONObject: elements),
              let json = String(data: data, encoding: .utf8) else { return }
        eval("window.OKIA && window.OKIA.setCitePar && window.OKIA.setCitePar(\(json), \(jsString(titre)))")
    }

    // MARK: L'écoute (1.6, `LecteurVocal`)

    func blocsLecture(_ fin: @escaping ([LecteurVocal.Bloc]) -> Void) {
        webView?.evaluateJavaScript("window.OKIA && window.OKIA.blocsLecture ? window.OKIA.blocsLecture() : '[]'") { v, _ in
            let blocs = (v as? String).flatMap { $0.data(using: .utf8) }
                .flatMap { try? JSONDecoder().decode([LecteurVocal.Bloc].self, from: $0) } ?? []
            fin(blocs)
        }
    }
    func surlignerLecture(_ p: LecteurVocal.Phrase) {
        eval("window.OKIA && window.OKIA.surlignerLecture && window.OKIA.surlignerLecture(\(p.bloc), \(p.debut), \(p.fin))")
    }
    func effacerLecture() { eval("window.OKIA && window.OKIA.effacerLecture && window.OKIA.effacerLecture()") }

    // MARK: Ce qui a changé (1.6, `VersionsLues`)

    /// `retires` : le texte simple de chaque paragraphe retiré et celui du paragraphe resté avant lui.
    func marquerNouveaux(_ textes: [String], retires: [(texte: String, apres: String?)] = []) {
        let r: [[String: Any]] = retires.map { ["texte": $0.texte, "apres": $0.apres ?? NSNull()] }
        guard let data = try? JSONSerialization.data(withJSONObject: textes),
              let json = String(data: data, encoding: .utf8),
              let dataR = try? JSONSerialization.data(withJSONObject: r),
              let jsonR = String(data: dataR, encoding: .utf8) else { return }
        eval("window.OKIA && window.OKIA.marquerNouveaux && window.OKIA.marquerNouveaux(\(json), \(jsonR))")
    }
    // MARK: Reprendre la lecture (1.7)

    /// La page a cessé de défiler : où en est la lecture (`positionLecture` de render.js).
    var onPositionLecture: (([String: Any]) -> Void)?

    /// Suivre la lecture de ce document (la hauteur de la barre de verre), ou l'arrêter (nil).
    func suivreLecture(_ actif: Bool) {
        let haut = actif ? Int((webView?.scrollView.adjustedContentInset.top ?? 0).rounded()) : -1
        eval("window.OKIA && window.OKIA.suivreLecture && window.OKIA.suivreLecture(\(haut))")
    }

    /// Plus d'un écran sous le haut du document : la flèche « Revenir en haut » paraît.
    @Published var loinDuHaut = false

    /// Le haut du document, sous la barre de verre (`scrollTo(0, 0)` y laissait le titre à moitié).
    func allerEnHaut() {
        lacherReprise()
        guard let vue = webView?.scrollView else { return }
        vue.setContentOffset(CGPoint(x: vue.contentOffset.x, y: -vue.adjustedContentInset.top), animated: true)
    }

    /// La page cesse de se réaligner sur la position reprise.
    func lacherReprise() { eval("window.OKIA && window.OKIA.lacherReprise && window.OKIA.lacherReprise()") }

    /// Revenir à une position gardée.
    func reprendreLecture(_ position: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: position),
              let json = String(data: data, encoding: .utf8) else { return }
        eval("window.OKIA && window.OKIA.reprendreLecture && window.OKIA.reprendreLecture(\(json))")
    }

    func allerAuNouveau(_ i: Int) { eval("window.OKIA && window.OKIA.allerAuNouveau && window.OKIA.allerAuNouveau(\(i))") }
    /// 1.7 — Les petits codes QR des cartes de lien, montrés ou retirés sans refaire la page.
    func codesQRLiens(_ actif: Bool) {
        eval("window.OKIA && window.OKIA.basculerCodesQR && window.OKIA.basculerCodesQR(\(actif))")
    }
    func effacerNouveaux() { eval("window.OKIA && window.OKIA.effacerNouveaux && window.OKIA.effacerNouveaux()") }

    // MARK: Search
    func search(_ query: String) {
        evalResult("window.OKIA ? JSON.stringify(window.OKIA.search(\(jsString(query)))) : null") { [weak self] dict in
            self?.searchResult = Self.parse(dict)
        }
    }
    func searchNext() {
        evalResult("window.OKIA ? JSON.stringify(window.OKIA.searchNext()) : null") { [weak self] dict in
            self?.searchResult = Self.parse(dict)
        }
    }
    func searchPrev() {
        evalResult("window.OKIA ? JSON.stringify(window.OKIA.searchPrev()) : null") { [weak self] dict in
            self?.searchResult = Self.parse(dict)
        }
    }
    func clearSearch() {
        eval("window.OKIA && window.OKIA.clearSearch()")
        searchResult = SearchResult(count: 0, index: 0)
    }


    // MARK: Traduction

    /// Appelé quand le rendu vient de se terminer. La traduction s'y accroche : elle ne
    /// peut collecter des nœuds de texte qu'une fois le document dans le DOM.
    var onRendered: (() -> Void)?

    /// Ramène les blocs traduisibles et la position du lecteur, d'un seul aller-retour :
    /// la vague part du premier bloc visible, il faut donc savoir où il est au moment
    /// exact de la collecte.
    func collecterTraduisible(completion: @escaping ([TranslationBlock], Int) -> Void) {
        guard let webView else { completion([], 0); return }
        let js = """
        if (!window.OKIA || !window.OKIA.translation) return null;
        return JSON.stringify({ blocs: window.OKIA.translation.collect(),
                                vue: window.OKIA.translation.view() });
        """
        webView.callAsyncJavaScript(js, arguments: [:], in: nil, in: .page) { result in
            guard case .success(let value) = result,
                  let json = value as? String,
                  let data = json.data(using: .utf8),
                  let enveloppe = try? JSONDecoder().decode(Enveloppe.self, from: data) else {
                completion([], 0)
                return
            }
            DocumentTranslator.journal.debug(
                "collecte : \(enveloppe.blocs.count) blocs, \(enveloppe.vue.coupures ?? -1) <br> restants, \(enveloppe.vue.aplanis ?? -1) blocs aplanis")
            completion(enveloppe.blocs, enveloppe.vue.defilement)
        }
    }

    private struct Enveloppe: Decodable {
        struct Vue: Decodable { let defilement: Int; let coupures: Int?; let aplanis: Int? }
        let blocs: [TranslationBlock]
        let vue: Vue
    }

    /// Réécrit un bloc traduit. Le JavaScript ne recrée aucun HTML : il pose le texte
    /// dans les nœuds numérotés, donc le gras, les liens et les diagrammes ne bougent pas.
    func appliquerTraduction(_ bloc: TranslatedBlock) {
        let parts = bloc.parts.map { ["i": $0.i, "texte": $0.texte] as [String: Any] }
        guard let data = try? JSONSerialization.data(withJSONObject: parts),
              let json = String(data: data, encoding: .utf8) else { return }
        eval("window.OKIA && window.OKIA.translation.apply(\(bloc.id), \(json), \(bloc.reordonnable))")
    }

    /// L'original reste à un geste : rien n'est recalculé, les textes d'origine n'ont
    /// jamais quitté la page.
    func restaurerOriginaux() {
        eval("window.OKIA && window.OKIA.translation.restore()")
    }

    /// Les libellés qui ne sont pas dans le texte courant : titres de nœuds Mermaid et
    /// noms de marqueurs de cartes.
    func collecterExtras(completion: @escaping ([String]) -> Void) {
        guard let webView else { completion([]); return }
        let js = """
        if (!window.OKIA || !window.OKIA.translation) return null;
        return JSON.stringify(window.OKIA.translation.collectExtras().map(function (e) {
          return e.texte;
        }));
        """
        webView.callAsyncJavaScript(js, arguments: [:], in: nil, in: .page) { result in
            guard case .success(let value) = result, let json = value as? String,
                  let data = json.data(using: .utf8),
                  let textes = try? JSONDecoder().decode([String].self, from: data) else {
                completion([])
                return
            }
            // Un même libellé peut servir deux fois : une requête suffit.
            var vus = Set<String>()
            completion(textes.filter { vus.insert($0).inserted })
        }
    }

    /// Variante attendue par le traducteur. `collecterExtras` répond sur le fil
    /// principal : l'attendre avec un sémaphore depuis ce même fil serait un interblocage
    /// certain.
    func collecterExtras() async -> [String] {
        await withCheckedContinuation { suite in
            collecterExtras { textes in suite.resume(returning: textes) }
        }
    }

    /// Réécrit les libellés traduits. Les cartes ne bougent pas — une bulle de marqueur
    /// ne s'ouvre qu'au clic ; les diagrammes sont redessinés une seule fois, tous
    /// ensemble.
    func appliquerExtras(_ table: [String: String]) {
        if !table.isEmpty { tableExtras = table }
        guard let data = try? JSONSerialization.data(withJSONObject: table),
              let json = String(data: data, encoding: .utf8) else { return }
        eval("window.OKIA && window.OKIA.translation.applyExtras(\(json))")
    }

    func restaurerExtras() {
        eval("window.OKIA && window.OKIA.translation.restoreExtras()")
    }

    /// Remet les libellés traduits après un passage par l'original. La table est gardée
    /// côté Swift : rien n'est retraduit.
    private var tableExtras: [String: String] = [:]

    func reappliquerExtras() {
        guard !tableExtras.isEmpty else { return }
        appliquerExtras(tableExtras)
    }

    /// Le titre tel qu'il s'affiche à cet instant : il suit la traduction.
    func titreCourant(completion: @escaping (String) -> Void) {
        guard let webView else { completion(""); return }
        webView.evaluateJavaScript("window.OKIA ? window.OKIA.translation.title() : ''") { value, _ in
            completion((value as? String) ?? "")
        }
    }

    /// Pose la mention de traduction le temps d'un export, puis la retire. Un document
    /// exporté circule sans le bandeau du lecteur : la mention doit voyager avec lui.
    func avecMentionExport(_ texte: String?, _ corps: @escaping (@escaping () -> Void) -> Void) {
        if let texte, !texte.isEmpty {
            eval("window.OKIA && window.OKIA.translation.exportNote(\(jsString(texte)))")
        }
        corps { [weak self] in
            self?.eval("window.OKIA && window.OKIA.translation.clearExportNote()")
        }
    }

    /// Bascule entre l'original et la traduction déjà calculée. Instantané dans les deux
    /// sens : les deux versions sont dans la page, la traduction n'est jamais refaite.
    func afficherTraduction(_ traduit: Bool) {
        eval("window.OKIA && window.OKIA.translation.toggle(\(traduit))")
    }

    // MARK: Word (.docx) export
    /// Fetch the structured export model (blocks) from the rendered document.
    func buildExportModel(completion: @escaping ([[String: Any]]?) -> Void) {
        guard let webView else { completion(nil); return }
        // Sans les notes manuscrites (1.4) : leur image prenait la place du paragraphe annoté.
        let js = "if (window.OKIA_ANNOT) window.OKIA_ANNOT.sansEncre();"
            + "try { return await window.OKIA.exportModel(document.getElementById('content')); }"
            + "finally { if (window.OKIA_ANNOT) window.OKIA_ANNOT.defiger(); }"
        webView.callAsyncJavaScript(js, arguments: [:], in: nil, in: .page) { result in
            if case .success(let value) = result { completion(value as? [[String: Any]]) }
            else { completion(nil) }
        }
    }

    // MARK: PDF export

    /// Paper the PDF is laid out on. A4 everywhere except the handful of countries that
    /// use US Letter — exporting an A4 report to someone who prints on Letter crops it,
    /// and the reverse leaves a band of white.
    private static var paperSize: CGSize {
        // 72 points to the inch: A4 = 210×297 mm, Letter = 8.5×11 in.
        let letterRegions: Set<String> = ["US", "CA", "MX", "PH", "CL", "CO", "VE", "PR", "GT", "CR", "DO", "NI", "PA", "SV"]
        let region = Locale.current.region?.identifier ?? "CH"
        return letterRegions.contains(region) ? CGSize(width: 612, height: 792)
                                              : CGSize(width: 595.2, height: 841.8)
    }

    /// Export the document as an ordinary paginated PDF.
    ///
    /// `WKWebView.createPDF` was the obvious call and the wrong one: it returns a single
    /// page as tall as the whole document and as wide as the screen. Such a file opens, but
    /// it cannot be paged through, and annotating it in Apple Notes with the Pencil means
    /// scrolling one endless sheet. `UIPrintPageRenderer` lays the same content out for
    /// paper instead, so the result is a normal multi-page A4 (or Letter) document.
    ///
    /// The layout rules live in the print stylesheet (`@media print` in style.css); this
    /// method only decides the sheet and its margins.
    func exportPDF(completion: @escaping (URL?) -> Void) {
        guard let webView else { completion(nil); return }
        // Option Analytic (1.4) : les surlignages et soulignements, que l'impression ne peindrait
        // pas, deviennent de vrais <mark> le temps de l'export (Web/annotations.js).
        webView.evaluateJavaScript("window.OKIA_ANNOT && window.OKIA_ANNOT.figer()") { _, _ in
            self.exportPDFFige(webView) { url in
                webView.evaluateJavaScript("window.OKIA_ANNOT && window.OKIA_ANNOT.defiger()") { _, _ in completion(url) }
            }
        }
    }

    private func exportPDFFige(_ webView: WKWebView, completion: @escaping (URL?) -> Void) {
        // Freeze the maps to still images first — Leaflet does not reflow for the print
        // width and would otherwise print a part-covered box. Restored right after.
        //
        // callAsyncJavaScript, not evaluateJavaScript: the freeze is asynchronous (it
        // rasterises, then waits for the image to decode) and evaluateJavaScript returns
        // without awaiting the promise — the PDF was then drawn before any of it happened.
        webView.callAsyncJavaScript("return await window.OKIA.freezeMapsForPrint();",
                                    in: nil, in: .page) { _ in
            // Headings are read from the DOM, not taken from `toc`: that one is filled by a
            // script message and may not have arrived, which would silently disable the
            // orphan pass below.
            webView.callAsyncJavaScript("return JSON.stringify(window.OKIA.headings());",
                                        in: nil, in: .page) { result in
                var headings: [(id: String, text: String)] = []
                if case .success(let value) = result, let json = value as? String,
                   let data = json.data(using: .utf8),
                   let raw = try? JSONSerialization.jsonObject(with: data) as? [[String: String]] {
                    headings = raw.compactMap { entry in
                        guard let id = entry["id"], let text = entry["text"] else { return nil }
                        return (id, text)
                    }
                }
                self.liensDuDocument(webView) { liens in
                    self.renderPass(webView, headings: headings, attempt: 0) { url in
                        webView.evaluateJavaScript("window.OKIA && window.OKIA.unfreezeMaps();") { _, _ in
                            completion(url.map { Self.avecLiens($0, liens) })
                        }
                    }
                }
            }
        }
    }

    /// Les liens du document (texte et adresse, dans l'ordre), à reposer dans le PDF (`LiensPDF`).
    private func liensDuDocument(_ webView: WKWebView, completion: @escaping ([LiensPDF.Lien]) -> Void) {
        let js = """
            return JSON.stringify(Array.prototype.slice.call(document.querySelectorAll('#content a[href]'))
              .filter(function (a) { return /^(https?:|mailto:)/i.test(a.getAttribute('href')) && !a.closest('.fn-ref'); })
              .map(function (a) { return [a.textContent.replace(/\\s+/g, ' ').trim(), a.href]; }));
            """
        webView.callAsyncJavaScript(js, in: nil, in: .page) { result in
            guard case .success(let value) = result, let json = value as? String,
                  let paires = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [[String]]
            else { completion([]); return }
            completion(paires.compactMap { $0.count == 2 && !$0[0].isEmpty ? LiensPDF.Lien(texte: $0[0], adresse: $0[1]) : nil })
        }
    }

    /// Le PDF final, avec ses liens cliquables : le moteur d'impression les dessine sans leurs
    /// adresses (1.5.1). En cas d'échec, le PDF tel quel.
    private static func avecLiens(_ url: URL, _ liens: [LiensPDF.Lien]) -> URL {
        guard !liens.isEmpty, let doc = PDFDocument(url: url), LiensPDF.poser(liens, dans: doc) > 0 else { return url }
        _ = doc.write(to: url)
        return url
    }

    /// Draw the PDF, look for headings left stranded at the foot of a page, mark those for a
    /// page break, and draw again.
    ///
    /// This costs one more render per stranded heading (rarely more than two), and it is the only thing that works: this
    /// print engine ignores `break-inside: avoid` and `break-after: avoid` — measured, a
    /// heading followed by a map that did not fit stayed behind while the map moved on. It
    /// does honour an explicit break, but nothing in the DOM knows where the page boundaries
    /// will fall. So the boundaries are read back from the PDF that was just produced.
    /// Les passes de correction après le premier rendu : une par titre isolé, au plus six. Un
    /// rendu prend une fraction de seconde ; un rapport n'a d'ordinaire qu'un ou deux titres isolés.
    private static let passesMax = 6

    private func renderPass(_ webView: WKWebView, headings: [(id: String, text: String)],
                            attempt: Int, completion: @escaping (URL?) -> Void) {
        renderPDF(webView) { url in
            guard attempt < Self.passesMax, !headings.isEmpty, let url,
                  let data = try? Data(contentsOf: url),
                  let doc = PDFDocument(data: data) else { completion(url); return }

            // Un seul titre par passe, le premier : un saut de page décale toute la suite, et les
            // titres isolés repérés plus loin ne le sont plus. Les marquer tous d'un coup forçait
            // des sauts inutiles — une page à moitié vide avant une image (12/11/2026).
            guard let premier = self.strandedHeadingIDs(in: doc, headings: headings).first
            else { completion(url); return }

            webView.evaluateJavaScript("window.OKIA && window.OKIA.markBreakBefore([\"\(premier)\"]);") { _, _ in
                self.renderPass(webView, headings: headings, attempt: attempt + 1,
                                completion: completion)
            }
        }
    }

    /// Outline entries whose heading is the last thing printed on a page — the reader has to
    /// turn over to find what it announces. The last page is exempt: a heading there has
    /// nowhere better to go.
    ///
    /// The text alone is not enough (12/11/2026): an image has no text, so a heading followed by
    /// its image at the foot of a page read as the last line, and was sent over for nothing; a
    /// heading alone at the TOP of its page, followed by an image, was found again at every pass.
    /// A heading that opens its page is therefore never stranded, and one with anything drawn
    /// below it (an image, a diagram, a map) is not either.
    private func strandedHeadingIDs(in doc: PDFDocument,
                                    headings: [(id: String, text: String)]) -> [String] {
        guard doc.pageCount > 1 else { return [] }
        var ids: [String] = []
        for index in 0..<(doc.pageCount - 1) {
            guard let page = doc.page(at: index), let text = page.string else { continue }
            let lines = text.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            guard lines.count > 1 else { continue }
            // Le dernier titre dessiné sur la page, cherché par sa position et non comme la dernière
            // ligne du texte : PDFKit lit un tableau colonne par colonne, et un titre placé sous un
            // tableau n'en sortait pas dernier (19/11/2026 : « Carte des lieux » resté seul en bas
            // de page sous la frise d'un dossier fornews).
            let haut = page.bounds(for: .mediaBox).height
            var dernier: (id: String, minY: CGFloat)?
            for item in headings {
                // Le début du titre suffit : le PDF peut le couper sur deux lignes.
                let debut = String(item.text.prefix(40)).trimmingCharacters(in: .whitespaces)
                guard debut.count > 3 else { continue }
                let range = (text as NSString).range(of: debut, options: .backwards)
                guard range.location != NSNotFound,
                      let bounds = page.selection(for: range)?.bounds(for: page) else { continue }
                // Un titre qui ouvre sa page n'est jamais isolé.
                if bounds.maxY > haut - 70 { continue }
                if dernier == nil || bounds.minY < dernier!.minY { dernier = (item.id, bounds.minY) }
            }
            // Isolé : rien de dessiné sous lui jusqu'à la marge du bas (ni texte, ni image).
            if let d = dernier, !Self.dessinSous(d.minY, page: page) { ids.append(d.id) }
        }
        return ids
    }

    /// Y a-t-il quelque chose de dessiné sous cette hauteur (en points PDF, origine en bas), au-dessus
    /// de la marge du bas ? La page est rendue à demi-échelle et ses pixels comparés au fond — le
    /// blanc du papier et le blanc cassé de la colonne ; un filet clair de titre ne compte pas.
    private static func dessinSous(_ y: CGFloat, page: PDFPage) -> Bool {
        let boite = page.bounds(for: .mediaBox)
        let echelle: CGFloat = 0.5, marge: CGFloat = 42
        let largeur = Int(boite.width * echelle), hauteur = Int(boite.height * echelle)
        guard largeur > 0, hauteur > 0,
              let ctx = CGContext(data: nil, width: largeur, height: hauteur, bitsPerComponent: 8,
                                  bytesPerRow: largeur * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        ctx.setFillColor(UIColor.white.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: largeur, height: hauteur))
        ctx.scaleBy(x: echelle, y: echelle)
        page.draw(with: .mediaBox, to: ctx)
        guard let donnees = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return false }
        // Les lignes du tampon vont du haut vers le bas ; y PDF part du bas. Sous le titre, en
        // laissant son filet (10 pt), jusqu'à la marge du bas.
        let haut = Int((boite.height - (y - 10)) * echelle), bas = Int((boite.height - marge) * echelle)
        let gauche = Int(marge * echelle), droite = largeur - Int(marge * echelle)
        guard haut < bas else { return false }
        var points = 0
        for rangee in max(0, haut)..<min(hauteur, bas) {
            for colonne in stride(from: gauche, to: droite, by: 2) {
                let i = (rangee * largeur + colonne) * 4
                let r = Int(donnees[i]), v = Int(donnees[i + 1]), b = Int(donnees[i + 2])
                if min(r, v, b) < 215 || max(r, v, b) - min(r, v, b) > 30 {
                    points += 1
                    if points > 40 { return true }
                }
            }
        }
        return false
    }

    private func renderPDF(_ webView: WKWebView, completion: @escaping (URL?) -> Void) {
        let paper = Self.paperSize
        let margin: CGFloat = 42                    // ≈ 15 mm, comfortable for annotation
        let paperRect = CGRect(origin: .zero, size: paper)
        let printable = paperRect.insetBy(dx: margin, dy: margin)

        let renderer = UIPrintPageRenderer()
        renderer.addPrintFormatter(webView.viewPrintFormatter(), startingAtPageAt: 0)
        renderer.setValue(paperRect, forKey: "paperRect")
        renderer.setValue(printable, forKey: "printableRect")

        let data = NSMutableData()
        UIGraphicsBeginPDFContextToData(data, paperRect, nil)
        renderer.prepare(forDrawingPages: NSRange(location: 0, length: renderer.numberOfPages))
        for page in 0..<renderer.numberOfPages {
            UIGraphicsBeginPDFPage()
            renderer.drawPage(at: page, in: UIGraphicsGetPDFContextBounds())
        }
        UIGraphicsEndPDFContext()

        guard data.length > 0 else { completion(nil); return }

        let name = (webView.title?.isEmpty == false ? webView.title! : "Document")
            .replacingOccurrences(of: "/", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name).pdf")
        do {
            try data.write(to: url, options: .atomic)
            completion(url)
        } catch {
            completion(nil)
        }
    }

    // MARK: helpers
    // MARK: Annotations (option Analytic, 1.4)

    /// Les annotations du document, telles que la page les attend : gardées pour être reposées
    /// après chaque rendu (un nouveau rendu efface tout).
    private(set) var annotationsJSON = "[]"
    /// La page n'a pas retrouvé ces annotations (document changé, traduction affichée).
    var onAnnotationsOrphelines: (([String]) -> Void)?

    func poserAnnotations(_ json: String) {
        annotationsJSON = json
        reposerAnnotations()
    }

    func reposerAnnotations() {
        guard let id = annotationAMontrer else {
            eval("window.OKIA_ANNOT && window.OKIA_ANNOT.appliquer(\(annotationsJSON))")
            return
        }
        // La page garde la demande jusqu'à ce que l'annotation soit posée ; une fois la page prête à
        // la recevoir, elle n'est plus à transmettre.
        let cible = (try? String(data: JSONEncoder().encode(id), encoding: .utf8)) ?? "null"
        webView?.evaluateJavaScript("window.OKIA_ANNOT ? (window.OKIA_ANNOT.appliquer(\(annotationsJSON)), window.OKIA_ANNOT.montrer(\(cible)), true) : false") { [weak self] pret, _ in
            if pret as? Bool == true, self?.annotationAMontrer == id { self?.annotationAMontrer = nil }
        }
    }

    /// L'annotation touchée dans la liste de toutes les annotations (1.5.1) : la page défile jusqu'à
    /// elle et la signale, dès qu'elle est posée.
    private var annotationAMontrer: String?

    func montrerAnnotation(_ id: String) {
        annotationAMontrer = id
        reposerAnnotations()
    }

    private func eval(_ js: String) { webView?.evaluateJavaScript(js, completionHandler: nil) }

    /// 1.7 : une case qui n'a pas pu s'écrire dans le fichier reprend son état d'avant.
    func remettreCase(_ rang: Int, coche: Bool) {
        eval("(function(){var c=document.querySelectorAll('input.okia-case')[\(rang)];if(c)c.checked=\(coche);})()")
    }

    private func evalResult(_ js: String, _ handler: @escaping ([String: Any]?) -> Void) {
        webView?.evaluateJavaScript(js) { value, _ in
            if let s = value as? String, let data = s.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                handler(obj)
            } else {
                handler(nil)
            }
        }
    }

    private static func parse(_ dict: [String: Any]?) -> SearchResult {
        let count = (dict?["count"] as? Int) ?? (dict?["count"] as? Double).map(Int.init) ?? 0
        let index = (dict?["index"] as? Int) ?? (dict?["index"] as? Double).map(Int.init) ?? 0
        return SearchResult(count: count, index: index)
    }

    private func jsString(_ value: String) -> String {
        guard let data = try? JSONEncoder().encode(value),
              let s = String(data: data, encoding: .utf8) else { return "\"\"" }
        return s
    }
}
