import SwiftUI

/// 1.7 — Revenir à l'écran précédent en tirant l'écran vers la droite ou vers le bas (Patrick,
/// 16/12/2026 : « On doit pouvoir revenir à l'écran précédent en tirant les écrans vers la droite
/// ou vers le bas »), comme le lecteur depuis le build 338.
///
/// - Vers la droite : depuis le bord gauche, partout — une feuille comme un écran entier. Pas si
///   l'écran a déjà empilé une page (`NavigationStack`) : le système la dépile de ce même geste.
/// - Vers le bas : sur un écran entier (les panneaux du coffre sur iPad), comme une feuille — en
///   tirant la liste quand elle est déjà tout en haut, ou ce qui ne défile pas. Pas depuis la barre
///   de titre : sur iPad, ce geste-là appartient au système, qui détache la fenêtre (vu au
///   simulateur). Une feuille (iPhone) le fait déjà elle-même.
///
/// L'écran suit le doigt ; lâché assez loin, ou lancé, il part ; sinon, il reprend sa place. Le
/// geste est posé sur la vue de l'écran présenté, en UIKit, pour voir les listes et leur
/// défilement. Rien sur Mac (Échap, ⌘W).
extension View {
    func fermerEnTirant() -> some View { modifier(FermerEnTirant()) }
}

private struct FermerEnTirant: ViewModifier {
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        #if targetEnvironment(macCatalyst)
        content
        #else
        content.background(SondeFermeture(fermer: { dismiss() }).allowsHitTesting(false))
        #endif
    }
}

#if !targetEnvironment(macCatalyst)
private struct SondeFermeture: UIViewRepresentable {
    let fermer: () -> Void

    func makeUIView(context: Context) -> VueSondeFermeture {
        let v = VueSondeFermeture()
        v.isUserInteractionEnabled = false
        v.fermer = fermer
        return v
    }

    func updateUIView(_ v: VueSondeFermeture, context: Context) { v.fermer = fermer }

    static func dismantleUIView(_ v: VueSondeFermeture, coordinator: ()) { v.retirer() }
}

final class VueSondeFermeture: UIView, UIGestureRecognizerDelegate {
    var fermer: (() -> Void)?
    private enum Sens { case droite, bas }
    private var sens: Sens?
    private weak var ecran: UIViewController?
    private weak var cible: UIView?
    private var geste: UIPanGestureRecognizer?

    /// La largeur de la bande du bord gauche.
    private let bord: CGFloat = 32

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { retirer() } else { DispatchQueue.main.async { [weak self] in self?.installer() } }
    }

    func retirer() {
        if let geste { geste.view?.removeGestureRecognizer(geste) }
        geste = nil
    }

    /// L'écran présenté (la feuille ou l'écran entier) qui contient la sonde.
    private func installer() {
        guard geste == nil, window != nil else { return }
        var r: UIResponder? = self
        var vc: UIViewController?
        while let suivant = r {
            if let c = suivant as? UIViewController { vc = c; break }
            r = suivant.next
        }
        while let p = vc?.parent { vc = p }
        guard let vc, vc.presentingViewController != nil else { return }
        let cible = vc.presentationController?.presentedView ?? vc.view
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
        guard let s = ecran?.modalPresentationStyle else { return false }
        return s == .fullScreen || s == .overFullScreen
    }

    /// Une page empilée dans l'écran : le système la dépile en tirant du bord.
    private func pageEmpilee(_ vc: UIViewController?) -> Bool {
        guard let vc else { return false }
        if let nav = vc as? UINavigationController, nav.viewControllers.count > 1 { return true }
        return vc.children.contains { pageEmpilee($0) }
    }

    override func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard let pan = g as? UIPanGestureRecognizer, let vue = pan.view else { return false }
        let p = depart, v = pan.velocity(in: vue)
        sens = nil
        if p.x < bord, v.x > 0, v.x > abs(v.y) * 1.2, !pageEmpilee(ecran) {
            sens = .droite
        } else if ecranEntier, v.y > 0, v.y > abs(v.x) * 1.2, defilementEnHaut {
            sens = .bas
            // La liste ne rebondit pas sous le doigt pendant que l'écran descend.
            if let pan = defilant?.panGestureRecognizer { pan.isEnabled = false; pan.isEnabled = true }
        }
        return sens != nil
    }

    /// Où le doigt s'est posé, et ce qu'il touche : au moment où le geste se décide, il a déjà avancé.
    private var depart: CGPoint = .zero
    private weak var defilant: UIScrollView?

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        depart = touch.location(in: g.view)
        var v = touch.view
        defilant = nil
        while let vue = v, vue !== g.view {
            if let sv = vue as? UIScrollView, sv.contentSize.height > sv.bounds.height - sv.adjustedContentInset.top - sv.adjustedContentInset.bottom + 1 || sv.alwaysBounceVertical {
                defilant = sv; break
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

    /// Avec la liste : elle se décide, et l'on cède si elle défile vraiment.
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith autre: UIGestureRecognizer) -> Bool {
        autre === defilant?.panGestureRecognizer
    }

    @objc private func suivre(_ pan: UIPanGestureRecognizer) {
        guard let cible, let sens else { return }
        let t = pan.translation(in: cible.superview), v = pan.velocity(in: cible.superview)
        let avance = sens == .droite ? max(0, t.x) : max(0, t.y)
        let elan = sens == .droite ? v.x : v.y
        switch pan.state {
        case .changed:
            cible.transform = sens == .droite ? .init(translationX: avance, y: 0) : .init(translationX: 0, y: avance)
        case .ended:
            if avance > 110 || elan > 900 {
                let fin = sens == .droite ? cible.bounds.width : cible.bounds.height
                UIView.animate(withDuration: 0.2, delay: 0, options: .curveEaseOut) {
                    cible.transform = sens == .droite ? .init(translationX: fin, y: 0) : .init(translationX: 0, y: fin)
                } completion: { [weak self] _ in
                    self?.fermer?()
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
