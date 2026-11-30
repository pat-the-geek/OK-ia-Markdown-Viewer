import AppKit
import ObjectiveC
import ServiceManagement

// ════════════════════════════════════════════════════════════════════════════════════════════
//  1.6 — Le mode serveur : md Viewer rangé dans la barre des menus
// ════════════════════════════════════════════════════════════════════════════════════════════

/// ⭐ **Un Mac qui sert le coffre n'a pas besoin de sa fenêtre** (Patrick, 30/11/2026 : « que md
/// Viewer dispose d'un mode serveur comme pour la version agence de fornews […] masquer son
/// interface et laisser juste un logo dans la barre de menu. Ainsi l'app ne se ferme jamais »).
/// Le serveur MCP et les appareils reliés vivent tant que l'app vit : la fermer par mégarde coupait
/// l'iPhone de son coffre, sans un mot.
///
/// Reprend la recette de `BarreDeMenus.swift` de fornews Agence (`NSStatusItem`, pas
/// `MenuBarExtra` ; `orderOut`, jamais `close` ; politique accessoire), adaptée à Mac Catalyst :
/// ici les fenêtres sont celles d'UIKit, et l'app n'a pas de délégué AppKit à elle. Les deux
/// interceptions dont le mode a besoin — fermer la dernière fenêtre, quitter — passent donc par le
/// remplacement d'une méthode (`performClose:`, `applicationShouldTerminate:`), et seulement tant que
/// le mode est actif : hors mode serveur, rien ne change.
///
/// Les libellés viennent de l'app (ses quinze langues, `tr`), par la notification
/// `okia.barre.etat` ; ce module ne connaît aucun texte.
@objc(BarreDeMenusMd)
@MainActor
final class BarreDeMenusMd: NSObject, NSMenuDelegate {

    /// Le réglage (Réglages ▸ Mode serveur), écrit par l'app.
    static let cleActif = "okia.modeServeur"
    /// ⚠️ SURVIT au redémarrage : qui a rangé md Viewer dans la barre des menus ne veut pas voir la
    ///    fenêtre resurgir à chaque lancement.
    static let cleMasquee = "okia.modeServeur.masquee"

    static var actif: Bool { UserDefaults.standard.bool(forKey: cleActif) }
    static var masquee: Bool { UserDefaults.standard.bool(forKey: cleMasquee) }

    /// L'instance vivante, pour les méthodes remplacées (qui n'ont pas d'autre accès à l'objet).
    private static weak var courante: BarreDeMenusMd?

    private var element: NSStatusItem?
    /// ⛔ Références FORTES aux fenêtres rangées : une fenêtre masquée que plus rien ne retient peut
    ///    disparaître de `NSApp.windows`, et « Ouvrir md Viewer » n'aurait plus rien à remonter.
    private var rangees: [NSWindow] = []
    /// « Quitter » choisi dans le menu de l'icône : la seule sortie voulue.
    fileprivate var quitterVraiment = false
    /// Fermeture de session, redémarrage, extinction : on ne retient jamais le système.
    fileprivate var extinction = false
    /// Les premières secondes : UIKit crée sa fenêtre APRÈS notre masquage ; on la re-range.
    private var lancementJusquA = Date().addingTimeInterval(6)

    override init() {
        super.init()
        Self.courante = self
        Self.intercepterQuitter()
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willPowerOffNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { BarreDeMenusMd.courante?.extinction = true }
        }
        // Le réglage change dans les Réglages de l'app : poser ou retirer l'icône.
        NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { BarreDeMenusMd.courante?.appliquer() }
        }
        // ⚠️ FILET. UIKit crée sa fenêtre paresseusement : elle peut surgir APRÈS le masquage du
        //    lancement. Pendant ces premières secondes on la range ; ensuite, une fenêtre qui
        //    devient clé alors que l'app est rangée, c'est quelqu'un qui ouvre un document (Finder,
        //    Services, lien) : on lui rend l'interface plutôt que de la lui cacher.
        for nom in [NSWindow.didBecomeKeyNotification, NSWindow.didBecomeMainNotification] {
            NotificationCenter.default.addObserver(forName: nom, object: nil, queue: .main) { notif in
                MainActor.assumeIsolated {
                    guard let moi = BarreDeMenusMd.courante, Self.actif, Self.masquee,
                          let w = notif.object as? NSWindow, Self.estUneFenetreDeContenu(w) else { return }
                    if Date() < moi.lancementJusquA {
                        moi.ranger(w)
                        NSApp.setActivationPolicy(.accessory)
                    } else {
                        moi.montrer()
                    }
                }
            }
        }
        appliquer()
    }

    // ── Le réglage ───────────────────────────────────────────────────────────────────────────

    private func appliquer() {
        if Self.actif {
            guard element == nil else { return }
            installer()
            if Self.masquee {
                // ⛔ Laisser UIKit créer la fenêtre d'abord : en accessoire dès le premier instant,
                //    la scène peut ne jamais être instanciée, et il n'y aurait rien à réafficher.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                    MainActor.assumeIsolated { self?.masquer(memoriser: false) }
                }
            }
        } else if let element {
            NSStatusBar.system.removeStatusItem(element)
            self.element = nil
            // Le mode s'éteint pendant que l'app est rangée : on rend l'interface.
            if Self.masquee || !rangees.isEmpty { montrer() }
        }
    }

    private func installer() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = Self.logo()
        item.button?.toolTip = "md Viewer"
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        element = item
    }

    /// ⭐ Le logo de l'app, en gabarit : « md » dans un cadre arrondi, comme sur l'icône. Dessiné
    ///    plutôt qu'un symbole SF, qui ne dirait pas « md Viewer » au milieu des autres icônes.
    private static func logo() -> NSImage {
        let image = NSImage(size: NSSize(width: 22, height: 16), flipped: false) { r in
            let cadre = NSBezierPath(roundedRect: r.insetBy(dx: 1, dy: 1), xRadius: 3.5, yRadius: 3.5)
            cadre.lineWidth = 1.4
            NSColor.black.setStroke()
            cadre.stroke()
            let texte = NSAttributedString(string: "md", attributes: [
                .font: NSFont.systemFont(ofSize: 10, weight: .heavy),
                .foregroundColor: NSColor.black,
            ])
            let t = texte.size()
            texte.draw(at: NSPoint(x: (r.width - t.width) / 2, y: (r.height - t.height) / 2 + 0.5))
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "md Viewer"
        return image
    }

    // ── Ranger / montrer ─────────────────────────────────────────────────────────────────────

    static func estUneFenetreDeContenu(_ w: NSWindow) -> Bool {
        !(w is NSPanel) && w.canBecomeMain && w.sheetParent == nil
    }

    private func ranger(_ w: NSWindow) {
        if !rangees.contains(where: { $0 === w }) { rangees.append(w) }
        w.orderOut(nil)
    }

    func masquer(memoriser: Bool = true) {
        if memoriser { UserDefaults.standard.set(true, forKey: Self.cleMasquee) }
        // ⛔ Sortir du plein écran AVANT de ranger : un `orderOut` en plein écran laisse un espace
        //    de bureau vide dont plus rien ne fait sortir (fornews Agence, 20/09/2026).
        let fenetres = NSApp.windows.filter(Self.estUneFenetreDeContenu)
        for w in fenetres where w.styleMask.contains(.fullScreen) { w.toggleFullScreen(nil) }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                NSApp.windows.filter(Self.estUneFenetreDeContenu).forEach { self.ranger($0) }
                NSApp.setActivationPolicy(.accessory)
            }
        }
    }

    func montrer() {
        UserDefaults.standard.set(false, forKey: Self.cleMasquee)
        lancementJusquA = .distantPast
        NSApp.setActivationPolicy(.regular)
        // ⚠️ Un cycle de run-loop entre le changement de politique et l'affichage : sans lui, la
        //    fenêtre ne remonte pas.
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                NSApp.activate(ignoringOtherApps: true)
                let vivantes = self.rangees.filter { NSApp.windows.contains($0) }
                self.rangees = []
                if vivantes.isEmpty {
                    // Plus de fenêtre (fermée hors mode serveur, ou jamais créée) : l'app en ouvre une.
                    NotificationCenter.default.post(name: Notification.Name("okia.barre.nouvelleFenetre"), object: nil)
                } else {
                    vivantes.forEach { $0.makeKeyAndOrderFront(nil) }
                }
            }
        }
    }

    // ── Le menu ──────────────────────────────────────────────────────────────────────────────

    /// Reconstruit à CHAQUE ouverture : l'état du serveur change, un menu figé mentirait.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        // L'app remplit les libellés (dans sa langue) et l'état du serveur.
        let textes = NSMutableDictionary()
        NotificationCenter.default.post(name: Notification.Name("okia.barre.etat"), object: textes)
        func texte(_ cle: String, _ defaut: String) -> String { textes[cle] as? String ?? defaut }

        // ⭐ L'état AVANT les actions : c'est la seule chose qu'on voit quand la fenêtre est rangée.
        if let lignes = textes["lignes"] as? [String], !lignes.isEmpty {
            for ligne in lignes {
                let i = NSMenuItem(title: ligne, action: nil, keyEquivalent: "")
                i.isEnabled = false
                menu.addItem(i)
            }
            menu.addItem(.separator())
        }

        let ouvrir = NSMenuItem(title: texte("ouvrir", "Ouvrir md Viewer"), action: #selector(actionOuvrir), keyEquivalent: "")
        ouvrir.target = self
        menu.addItem(ouvrir)

        let masquer = NSMenuItem(title: texte("masquer", "Ranger dans la barre des menus"), action: #selector(actionMasquer), keyEquivalent: "")
        masquer.target = self
        masquer.isEnabled = !Self.masquee
        menu.addItem(masquer)

        menu.addItem(.separator())

        // Un serveur qui ne se ferme jamais doit aussi revenir après un redémarrage du Mac.
        let connexion = NSMenuItem(title: texte("connexion", "Ouvrir à la connexion"), action: #selector(actionConnexion), keyEquivalent: "")
        connexion.target = self
        connexion.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(connexion)

        menu.addItem(.separator())

        // ⚠️ Dire ce que « Quitter » COÛTE : c'est le seul geste qui arrête le serveur.
        let quitter = NSMenuItem(title: texte("quitter", "Quitter md Viewer — arrête le serveur"), action: #selector(actionQuitter), keyEquivalent: "")
        quitter.target = self
        menu.addItem(quitter)
    }

    @objc private func actionOuvrir() { montrer() }
    @objc private func actionMasquer() { masquer() }
    @objc private func actionQuitter() {
        quitterVraiment = true
        NSApp.terminate(nil)
    }
    @objc private func actionConnexion() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            NSLog("md Viewer, ouverture à la connexion : %@", String(describing: error))
        }
    }

    // ── Les interceptions (mode actif seulement) ─────────────────────────────────────────────

    /// Fermer la DERNIÈRE fenêtre range l'app au lieu de la fermer : sous Catalyst, une scène
    /// fermée est détruite, et l'app se termine avec sa dernière fenêtre. Une fenêtre parmi
    /// d'autres (un deuxième document) se ferme normalement.
    fileprivate func doitRangerAuLieuDeFermer(_ w: NSWindow) -> Bool {
        guard Self.actif, !quitterVraiment, !extinction, Self.estUneFenetreDeContenu(w) else { return false }
        let autres = NSApp.windows.filter { $0 !== w && $0.isVisible && Self.estUneFenetreDeContenu($0) }
        return autres.isEmpty
    }

    /// `performClose:` (bouton rouge, ⌘W) et `applicationShouldTerminate:` (⌘Q, Quitter du Dock),
    /// remplacés une fois pour toutes ; ils retombent sur l'original hors mode serveur.
    private static var interceptionsPosees = false

    private static func intercepterQuitter() {
        guard !interceptionsPosees else { return }
        interceptionsPosees = true

        // ⌘Q, « Quitter » du Dock : ranger plutôt que quitter.
        if let delegue = NSApp.delegate {
            let classe: AnyClass = type(of: delegue)
            let sel = NSSelectorFromString("applicationShouldTerminate:")
            typealias Fn = @convention(c) (AnyObject, Selector, NSApplication) -> UInt
            let original = Self.implementation(classe, sel)
            let bloc: @convention(block) (AnyObject, NSApplication) -> UInt = { moi, app in
                let retenir = MainActor.assumeIsolated { () -> Bool in
                    guard let barre = BarreDeMenusMd.courante, BarreDeMenusMd.actif,
                          !barre.quitterVraiment, !barre.extinction else { return false }
                    barre.masquer()
                    return true
                }
                if retenir { return NSApplication.TerminateReply.terminateCancel.rawValue }
                if let original { return unsafeBitCast(original, to: Fn.self)(moi, sel, app) }
                return NSApplication.TerminateReply.terminateNow.rawValue
            }
            Self.remplacer(classe, sel, imp_implementationWithBlock(bloc), types: "Q@:@")

            // Et l'app ne se termine pas quand sa dernière fenêtre disparaît.
            let selDerniere = NSSelectorFromString("applicationShouldTerminateAfterLastWindowClosed:")
            typealias FnB = @convention(c) (AnyObject, Selector, NSApplication) -> Bool
            let originalB = Self.implementation(classe, selDerniere)
            let blocB: @convention(block) (AnyObject, NSApplication) -> Bool = { moi, app in
                let garder = MainActor.assumeIsolated {
                    BarreDeMenusMd.actif && !(BarreDeMenusMd.courante?.quitterVraiment ?? true)
                }
                if garder { return false }
                if let originalB { return unsafeBitCast(originalB, to: FnB.self)(moi, selDerniere, app) }
                return false
            }
            Self.remplacer(classe, selDerniere, imp_implementationWithBlock(blocB), types: "B@:@")
        }

        // Le bouton rouge et ⌘W sur la dernière fenêtre : ranger. Posé sur NSWindow ET sur la
        // classe des fenêtres d'UIKit (qui pourrait redéfinir la méthode).
        var classes: [AnyClass] = [NSWindow.self]
        if let uins = NSClassFromString("UINSWindow") { classes.append(uins) }
        for classe in classes { Self.intercepterFermeture(classe) }
    }

    private static func intercepterFermeture(_ classe: AnyClass) {
        let sel = #selector(NSWindow.performClose(_:))
        // Hérité sans redéfinition : la version de NSWindow, déjà interceptée, suffit.
        guard let m = class_getInstanceMethod(classe, sel) else { return }
        if classe != NSWindow.self, let base = class_getInstanceMethod(NSWindow.self, sel),
           method_getImplementation(m) == method_getImplementation(base) { return }
        typealias Fn = @convention(c) (NSWindow, Selector, Any?) -> Void
        let original = method_getImplementation(m)
        let bloc: @convention(block) (NSWindow, Any?) -> Void = { w, sender in
            let ranger = MainActor.assumeIsolated { BarreDeMenusMd.courante?.doitRangerAuLieuDeFermer(w) ?? false }
            if ranger {
                MainActor.assumeIsolated { BarreDeMenusMd.courante?.masquer() }
            } else {
                unsafeBitCast(original, to: Fn.self)(w, sel, sender)
            }
        }
        method_setImplementation(m, imp_implementationWithBlock(bloc))
    }

    private static func implementation(_ classe: AnyClass, _ sel: Selector) -> IMP? {
        class_getInstanceMethod(classe, sel).map(method_getImplementation)
    }

    /// Remplace la méthode sur la classe même (l'ajoute si elle n'était qu'héritée ou absente).
    private static func remplacer(_ classe: AnyClass, _ sel: Selector, _ imp: IMP, types: String) {
        if let m = class_getInstanceMethod(classe, sel) {
            if !class_addMethod(classe, sel, imp, method_getTypeEncoding(m)) {
                method_setImplementation(m, imp)
            }
        } else {
            class_addMethod(classe, sel, imp, types)
        }
    }
}
