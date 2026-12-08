import UIKit
import WebKit

// 1.7 — Le texte et l'aperçu de l'éditeur défilent ensemble (Patrick, 9/12/2026 : « se positionner
// au même endroit. Si on bouge un ça bouge l'autre »).
//
// Les repères sont les titres : un titre en haut du texte met le même titre en haut de l'aperçu.
// Entre deux titres, la position est interpolée ; le début et la fin des deux vues se répondent
// aussi. Un diagramme ou une image prend plus de place dans l'aperçu que sa ligne dans le texte :
// l'écart reste confiné à sa section.
//
// Pas d'écho : la vue que l'on pose par programme n'est ni « tirée » ni « lancée » (isDragging,
// isDecelerating), et l'aperçu ne mène que sous le doigt (ou le trackpad). Ses défilements à lui —
// le rendu qui reprend sa place, un lien interne — ne bougent pas le texte.

@MainActor
final class SynchroDefilement {
    weak var texte: UITextView?
    weak var web: ReaderWebController?
    /// L'aperçu est à l'écran : côte à côte, ou l'onglet Aperçu de l'iPhone.
    var actif: () -> Bool = { true }

    private struct Repere { let titre: String; let y: CGFloat }

    private var reperesTexte: [Repere]?
    private var tailleTexte: CGSize = .zero
    private var reperesApercu: [Repere]?
    private var demandeEnCours = false
    private var apresDemande: [() -> Void] = []
    private var enCours = false

    private weak var defileurWeb: UIScrollView?
    private var observations: [NSKeyValueObservation] = []
    private var relecture: DispatchWorkItem?

    // MARK: Ce qui arrive

    /// Le texte a défilé : sous le doigt, en suivant le curseur, ou à la frappe.
    func texteDefile() {
        guard !enCours, actif(), let tv = texte else { return }
        brancherApercu()
        if let s = defileurWeb, Self.sousLeDoigt(s) { return }
        aligner(depuisTexte: true, tv)
    }

    /// Le texte a changé : ses titres ont pu bouger.
    func texteChange() { reperesTexte = nil }

    /// Un nouveau rendu de l'aperçu : ses titres sont à relire.
    func apercuRendu() {
        brancherApercu()
        reperesApercu = nil
        relire { [weak self] in self?.alignerApercuSurTexte() }
    }

    /// Le passage en haut du texte, retenu avant un changement d'affichage : le texte, même caché,
    /// suit toujours la vue visible, et c'est lui qui garde la place.
    private var ancre: Int?

    func retenir() {
        guard let tv = texte else { return }
        let haut = CGPoint(x: tv.textContainerInset.left + 1, y: Self.position(tv) + 1)
        guard let p = tv.closestPosition(to: haut) else { return }
        ancre = tv.offset(from: tv.beginningOfDocument, to: p)
    }

    /// Après un changement d'affichage, une fois les vues à leur nouvelle largeur : le texte revient
    /// au passage retenu, et l'aperçu, relu, le rejoint.
    func reprendre() {
        guard let tv = texte else { return }
        if let a = ancre, let p = tv.position(from: tv.beginningOfDocument, offset: a) {
            enCours = true
            Self.poser(tv, tv.caretRect(for: p).minY)
            enCours = false
        }
        ancre = nil
        reperesTexte = nil
        reperesApercu = nil
        brancherApercu()
        relire { [weak self] in self?.aligner(depuisTexte: true, tv) }
    }

    /// L'aperçu devient visible (l'iPhone passe à l'Aperçu) : il rejoint le texte.
    func alignerApercuSurTexte() {
        guard let tv = texte else { return }
        brancherApercu()
        if reperesApercu == nil { relire { [weak self] in self?.aligner(depuisTexte: true, tv) } }
        else { aligner(depuisTexte: true, tv) }
    }

    private func apercuDefile() {
        guard !enCours, actif(), let s = defileurWeb, Self.sousLeDoigt(s), let tv = texte,
              !Self.sousLeDoigt(tv) else { return }
        aligner(depuisTexte: false, tv)
    }

    // MARK: L'alignement

    private func aligner(depuisTexte: Bool, _ tv: UITextView) {
        guard let s = defileurWeb ?? web?.webView?.scrollView else { return }
        guard let apercu = reperesApercu else { relire(); return }
        let paires = Self.paires(texte: reperes(tv), apercu: apercu,
                                 maxTexte: Self.maximum(tv), maxApercu: Self.maximum(s))
        enCours = true
        defer { enCours = false }
        if depuisTexte {
            Self.poser(s, Self.interpoler(Self.position(tv), paires.map { ($0.0, $0.1) }))
        } else {
            Self.poser(tv, Self.interpoler(Self.position(s), paires.map { ($0.1, $0.0) }))
        }
    }

    /// Les couples (texte, aperçu) dans l'ordre, du début à la fin, strictement croissants des
    /// deux côtés. Un titre est apparié au même titre qui suit, dans l'aperçu : un titre en trop
    /// d'un côté (« Cité par », un titre dans un bloc HTML) ne décale pas les suivants.
    private static func paires(texte: [Repere], apercu: [Repere],
                               maxTexte: CGFloat, maxApercu: CGFloat) -> [(CGFloat, CGFloat)] {
        var r: [(CGFloat, CGFloat)] = [(0, 0)]
        var j = 0
        for t in texte {
            var k = j
            while k < apercu.count, apercu[k].titre != t.titre { k += 1 }
            guard k < apercu.count else { continue }
            j = k + 1
            let a = apercu[k].y
            if let d = r.last, t.y > d.0, a > d.1, t.y < maxTexte, a < maxApercu { r.append((t.y, a)) }
        }
        if let d = r.last, maxTexte > d.0, maxApercu > d.1 { r.append((maxTexte, maxApercu)) }
        return r
    }

    private static func interpoler(_ x: CGFloat, _ p: [(CGFloat, CGFloat)]) -> CGFloat {
        guard p.count >= 2 else { return 0 }
        if x <= p[0].0 { return p[0].1 }
        for i in 1..<p.count where x <= p[i].0 {
            let (x0, y0) = p[i - 1], (x1, y1) = p[i]
            return y0 + (x - x0) / (x1 - x0) * (y1 - y0)
        }
        return p[p.count - 1].1
    }

    // MARK: Les repères

    /// Les titres du texte et leur hauteur, recalculés quand le texte ou sa mise en page change.
    private func reperes(_ tv: UITextView) -> [Repere] {
        if let r = reperesTexte, tailleTexte == tv.contentSize { return r }
        let ns = tv.text as NSString
        var r: [Repere] = []
        for (titre, debut) in Self.titres(ns) {
            guard let p = tv.position(from: tv.beginningOfDocument, offset: debut) else { continue }
            r.append(Repere(titre: titre, y: tv.caretRect(for: p).minY))
        }
        reperesTexte = r
        tailleTexte = tv.contentSize
        return r
    }

    /// Les titres `#` du Markdown, hors des blocs de code.
    static func titres(_ ns: NSString) -> [(String, Int)] {
        var r: [(String, Int)] = []
        var cloture: String?
        var position = 0
        while position < ns.length {
            let ligne = ns.lineRange(for: NSRange(location: position, length: 0))
            defer { position = NSMaxRange(ligne) }
            let texte = ns.substring(with: ligne).trimmingCharacters(in: .newlines)
            let sansRetrait = texte.drop { $0 == " " }
            if texte.count - sansRetrait.count <= 3,
               let barriere = ["```", "~~~"].first(where: { sansRetrait.hasPrefix($0) }) {
                if cloture == nil { cloture = barriere } else if cloture == barriere { cloture = nil }
                continue
            }
            guard cloture == nil, texte.count - sansRetrait.count <= 3, sansRetrait.hasPrefix("#") else { continue }
            let dieses = sansRetrait.prefix { $0 == "#" }.count
            let reste = sansRetrait.dropFirst(dieses)
            guard dieses <= 6, let premier = reste.first, premier == " " || premier == "\t" else { continue }
            let titre = ControleurTexte.normaliser(String(reste))
            if !titre.isEmpty { r.append((titre, ligne.location)) }
        }
        return r
    }

    /// Les titres de l'aperçu et leur hauteur, en points, lus dans la page.
    private func relire(_ ensuite: (() -> Void)? = nil) {
        if let ensuite { apresDemande.append(ensuite) }
        guard !demandeEnCours, let vue = web?.webView else { return }
        demandeEnCours = true
        let js = """
        (function () { var c = document.getElementById('content'); if (!c) return [];
          return Array.prototype.map.call(c.querySelectorAll('h1, h2, h3, h4, h5, h6'), function (h) {
            return [h.textContent, h.getBoundingClientRect().top + window.scrollY]; }); })()
        """
        vue.evaluateJavaScript(js) { [weak self, weak vue] resultat, _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.demandeEnCours = false
                let echelle = vue?.scrollView.zoomScale ?? 1
                let lignes = resultat as? [[Any]] ?? []
                self.reperesApercu = lignes.compactMap { l in
                    guard l.count == 2, let t = l[0] as? String, let y = (l[1] as? NSNumber)?.doubleValue else { return nil }
                    return Repere(titre: ControleurTexte.normaliser(t), y: CGFloat(y) * echelle)
                }
                let suite = self.apresDemande
                self.apresDemande = []
                suite.forEach { $0() }
            }
        }
    }

    /// Le défileur de l'aperçu, observé une fois qu'il existe : ses défilements, et sa hauteur qui
    /// change quand un diagramme ou une image arrive après le rendu.
    private func brancherApercu() {
        guard let s = web?.webView?.scrollView, s !== defileurWeb else { return }
        defileurWeb = s
        observations = [
            s.observe(\.contentOffset, options: []) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.apercuDefile() }
            },
            s.observe(\.contentSize, options: []) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.hauteurApercuChange() }
            },
        ]
    }

    private func hauteurApercuChange() {
        relecture?.cancel()
        let travail = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.relire() }
        }
        relecture = travail
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: travail)
    }

    // MARK: Les positions

    /// Sous le doigt, lancé, ou mené au trackpad (Mac).
    private static func sousLeDoigt(_ s: UIScrollView) -> Bool {
        let etat = s.panGestureRecognizer.state
        return s.isTracking || s.isDragging || s.isDecelerating || etat == .began || etat == .changed
    }

    /// Le haut visible, compté depuis le haut du contenu.
    private static func position(_ s: UIScrollView) -> CGFloat { s.contentOffset.y + s.adjustedContentInset.top }

    private static func maximum(_ s: UIScrollView) -> CGFloat {
        max(0, s.contentSize.height + s.adjustedContentInset.top + s.adjustedContentInset.bottom - s.bounds.height)
    }

    private static func poser(_ s: UIScrollView, _ y: CGFloat) {
        let cible = min(max(0, y), maximum(s)) - s.adjustedContentInset.top
        guard abs(cible - s.contentOffset.y) >= 0.5 else { return }
        s.setContentOffset(CGPoint(x: s.contentOffset.x, y: cible), animated: false)
    }
}
