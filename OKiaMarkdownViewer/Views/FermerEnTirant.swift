import SwiftUI

/// 1.7 — Revenir à l'écran précédent en tirant l'écran vers la droite ou vers le bas (Patrick,
/// 16/12/2026 : « On doit pouvoir revenir à l'écran précédent en tirant les écrans vers la droite
/// ou vers le bas »).
///
/// - Vers la droite : en partant de la moitié gauche de l'écran (Patrick, 16/12/2026 : « Il faut
///   prendre le mouvement depuis la moitié de l'écran »), comme le retour d'iOS 26 — et non plus
///   depuis le seul bord gauche : sur le vrai Duo replié, le système garde les touchers du bord, et
///   le geste ne partait jamais (Patrick, build 339 : « le tirer à droite ne fonctionne pas »). Pas si ce
///   qu'on touche défile encore vers la gauche (un tableau large, une page zoomée), ni si l'écran a
///   empilé une page (`NavigationStack`) : le système la dépile de ce même geste.
/// - Vers le bas : sur un écran entier (les panneaux du coffre sur iPad), comme une feuille — en
///   tirant la liste quand elle est déjà tout en haut, ou ce qui ne défile pas. Pas depuis la barre
///   de titre : sur iPad, ce geste-là appartient au système, qui détache la fenêtre. Une feuille
///   (iPhone) le fait déjà elle-même.
///
/// L'écran suit le doigt ; lâché assez loin, ou lancé, il part ; sinon, il reprend sa place. Le
/// geste est posé en UIKit sur la vue de l'écran, pour voir les listes et leur défilement. Rien
/// sur Mac (Échap, ⌘W, ⌘[).
extension View {
    /// Un écran présenté (feuille, écran entier) : il se ferme.
    func fermerEnTirant() -> some View { modifier(FermerEnTirant()) }

    /// Un écran qui n'est pas présenté (le lecteur) : `action` revient en arrière.
    @ViewBuilder func retourEnTirant(actif: Bool = true, action: @escaping () -> Void) -> some View {
        #if targetEnvironment(macCatalyst)
        self
        #else
        background(SondeRetour(presente: false, actif: actif, action: action).allowsHitTesting(false))
        #endif
    }
}

private struct FermerEnTirant: ViewModifier {
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        #if targetEnvironment(macCatalyst)
        content
        #else
        content.background(SondeRetour(presente: true, actif: true, action: { dismiss() }).allowsHitTesting(false))
        #endif
    }
}

#if !targetEnvironment(macCatalyst)
private struct SondeRetour: UIViewRepresentable {
    let presente: Bool
    let actif: Bool
    let action: () -> Void

    func makeUIView(context: Context) -> VueSondeRetour {
        let v = VueSondeRetour()
        v.isUserInteractionEnabled = false
        v.presente = presente
        updateUIView(v, context: context)
        return v
    }

    func updateUIView(_ v: VueSondeRetour, context: Context) {
        v.action = action
        v.actif = actif
    }

    static func dismantleUIView(_ v: VueSondeRetour, coordinator: ()) { v.retirer() }
}

final class VueSondeRetour: UIView, UIGestureRecognizerDelegate {
    var action: (() -> Void)?
    var actif = true
    /// Un écran présenté (il se ferme) ; sinon, l'écran qui contient la sonde (le lecteur).
    var presente = true
    private enum Sens { case droite, bas }
    private var sens: Sens?
    private weak var ecran: UIViewController?
    private weak var cible: UIView?
    private var geste: UIPanGestureRecognizer?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { retirer() } else { DispatchQueue.main.async { [weak self] in self?.installer() } }
    }

    func retirer() {
        if let geste { geste.view?.removeGestureRecognizer(geste) }
        geste = nil
    }

    private func installer() {
        guard geste == nil, window != nil else { return }
        var r: UIResponder? = self
        var vc: UIViewController?
        while let suivant = r {
            if let c = suivant as? UIViewController { vc = c; break }
            r = suivant.next
        }
        let cible: UIView?
        if presente {
            // L'écran présenté (la feuille ou l'écran entier) qui contient la sonde.
            while let p = vc?.parent { vc = p }
            guard let v = vc, v.presentingViewController != nil else { return }
            cible = v.presentationController?.presentedView ?? v.view
        } else {
            // Le lecteur : sa pile de navigation, barre comprise, part avec le doigt.
            while let c = vc, !(c is UINavigationController), let p = c.parent { vc = p }
            cible = vc?.view
        }
        guard let cible else { return }
        let g = UIPanGestureRecognizer(target: self, action: #selector(suivre(_:)))
        g.delegate = self
        g.maximumNumberOfTouches = 1
        cible.addGestureRecognizer(g)
        geste = g
        ecran = vc
        self.cible = cible
    }

    private var ecranEntier: Bool {
        guard presente, let s = ecran?.modalPresentationStyle else { return false }
        return s == .fullScreen || s == .overFullScreen
    }

    /// Une page empilée dans l'écran : le système la dépile en tirant vers la droite.
    private func pageEmpilee(_ vc: UIViewController?) -> Bool {
        guard let vc else { return false }
        if let nav = vc as? UINavigationController, nav.viewControllers.count > 1 { return true }
        return vc.children.contains { pageEmpilee($0) }
    }

    // MARK: Ce que le doigt touche

    private weak var defilant: UIScrollView?
    private var defileAGauche = false

    /// Où le doigt s'est posé : au moment où le geste se décide, il a déjà avancé.
    private var depart: CGPoint = .zero

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard actif else { return false }
        depart = touch.location(in: g.view)
        var v = touch.view
        defilant = nil
        defileAGauche = false
        while let vue = v, vue !== g.view {
            if let sv = vue as? UIScrollView {
                // Un tableau large, une page zoomée : tant qu'ils défilent vers la gauche, le doigt
                // est pour eux.
                // Quelques points de trop (une page à peine plus large que l'écran, poussée de
                // côté en défilant) ne comptent pas : sinon le geste ne partait plus.
                if sv.contentSize.width > sv.bounds.width + 8,
                   sv.contentOffset.x > -sv.adjustedContentInset.left + 8 { defileAGauche = true }
                if defilant == nil,
                   sv.contentSize.height > sv.bounds.height - sv.adjustedContentInset.top - sv.adjustedContentInset.bottom + 1
                    || sv.alwaysBounceVertical { defilant = sv }
            }
            v = vue.superview
        }
        return true
    }

    /// La liste touchée est tout en haut (ou il n'y a rien qui défile).
    private var defilementEnHaut: Bool {
        guard let sv = defilant else { return true }
        return sv.contentOffset.y <= -sv.adjustedContentInset.top + 1
    }

    override func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard actif, let pan = g as? UIPanGestureRecognizer, let vue = pan.view else { return false }
        let v = pan.velocity(in: vue), t = pan.translation(in: vue)
        sens = nil
        // Un vrai doigt n'est jamais droit, et sa vitesse au départ est bruitée : il suffit que le
        // chemin parcouru OU la vitesse aille vers la droite plus que vers le haut ou le bas (moins
        // de 45°). Avec la seule vitesse, à moins de 30°, le geste ratait une fois sur deux sur le
        // vrai Duo (Patrick, build 340 : « le tiré à droite ne marche pas toujours »).
        let versLaDroite = (t.x > 0 && t.x > abs(t.y)) || (v.x > 0 && v.x > abs(v.y) * 1.2)
        if depart.x < vue.bounds.width / 2, versLaDroite, !defileAGauche, !pageEmpilee(ecran) {
            sens = .droite
        } else if ecranEntier, v.y > 0, v.y > abs(v.x) * 1.2, defilementEnHaut {
            sens = .bas
        }
        // La liste ne bouge plus sous le doigt pendant que l'écran part.
        if sens != nil, let pan = defilant?.panGestureRecognizer { pan.isEnabled = false; pan.isEnabled = true }
        return sens != nil
    }

    /// Avec le défilement : il se décide, et l'on cède s'il défile vraiment.
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith autre: UIGestureRecognizer) -> Bool {
        autre.view is UIScrollView && autre is UIPanGestureRecognizer
    }

    // MARK: L'écran suit le doigt

    @objc private func suivre(_ pan: UIPanGestureRecognizer) {
        guard let cible, let sens else { return }
        let t = pan.translation(in: cible.superview), v = pan.velocity(in: cible.superview)
        let avance = sens == .droite ? max(0, t.x) : max(0, t.y)
        let elan = sens == .droite ? v.x : v.y
        switch pan.state {
        case .changed:
            cible.transform = sens == .droite ? .init(translationX: avance, y: 0) : .init(translationX: 0, y: avance)
        case .ended:
            if avance > 110 || (elan > 700 && avance > 30) {
                let fin = sens == .droite ? cible.bounds.width : cible.bounds.height
                UIView.animate(withDuration: 0.2, delay: 0, options: .curveEaseOut) {
                    cible.transform = sens == .droite ? .init(translationX: fin, y: 0) : .init(translationX: 0, y: fin)
                } completion: { [weak self, weak cible] _ in
                    self?.action?()
                    // Le lecteur reste à l'écran (le document précédent s'y affiche) : il revient
                    // en place, le temps que la page se dessine.
                    if self?.presente == false {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { cible?.transform = .identity }
                    }
                }
            } else {
                remettre(cible)
            }
        case .cancelled, .failed:
            remettre(cible)
        default:
            break
        }
    }

    private func remettre(_ cible: UIView) {
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0) {
            cible.transform = .identity
        }
    }
}
#endif
