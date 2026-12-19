import XCTest

/// 1.8 — Contrôle des barres d'outils et des menus, plateforme par plateforme (Patrick, 19/12/2026 :
/// « un test automatisé de contrôle visuel de la présence des menus et des toolbars pour chaque
/// plateforme »).
///
/// Pourquoi : iOS laisse tomber SANS RIEN DIRE ce qui ne tient pas dans une barre, et le Mac n'affiche
/// pas certains emplacements (`.principal`) — le sélecteur d'affichage de l'éditeur et le « … » du
/// lecteur ont ainsi manqué sur Mac jusqu'au build 352. Ce test lance l'app sur l'accueil, le lecteur
/// et l'éditeur, et vérifie pour chaque commande attendue sur la plateforme :
///   1. qu'elle est là (son identifiant `accueil.…`, `lecteur.…`, `editeur.…`, posé dans les vues) ;
///   2. qu'elle se touche (`isHittable` : ni cachée, ni hors de l'écran, ni sous une autre) ;
///   3. qu'elle est dans la fenêtre, avec une taille ;
///   4. qu'aucune commande de la barre n'en chevauche une autre ;
///   5. que ses menus « … » s'ouvrent et contiennent leurs entrées ;
/// et, sur Mac, que la barre des menus a ses commandes (Fichier, Aide). Chaque écran laisse une
/// capture dans le rapport : `scripts/tests-interface.sh` les range dans `build/tests-interface/`.
///
/// Le profil vient de `scripts/tests-interface.sh` (`TEST_RUNNER_OKIA_PROFIL` : iphone, ipad, duo,
/// mac), le coffre de démonstration et le document de `TEST_RUNNER_OKIA_ESSAI`.
final class BarresEtMenusTests: XCTestCase {

    enum Profil: String { case iphone, ipad, duo, mac }

    /// « iphone-etroit » (l'iPhone 14 Pro, 393 points) attend la même barre que l'iPhone.
    private var profil: Profil {
        let nom = ProcessInfo.processInfo.environment["OKIA_PROFIL"]?.replacingOccurrences(of: "-etroit", with: "")
        if let p = nom.flatMap(Profil.init(rawValue:)) { return p }
        #if targetEnvironment(macCatalyst)
        return .mac
        #else
        return UIDevice.current.userInterfaceIdiom == .pad ? .ipad : .iphone
        #endif
    }

    /// Le dossier préparé par le script : `demo/` (le coffre de démonstration) et `document.md`.
    private var essai: String {
        ProcessInfo.processInfo.environment["OKIA_ESSAI"] ?? ""
    }

    override func setUp() {
        continueAfterFailure = true
        XCTAssertFalse(essai.isEmpty, "OKIA_ESSAI manque : lancer le test par scripts/tests-interface.sh")
    }

    // MARK: - Les écrans

    /// L'accueil : réglages, nouveau, dossier ; avec un coffre, ses fichiers, la recherche et l'analyse ;
    /// sur Mac, réduire et agrandir. (Le premier lancement d'un coffre de démonstration neuf : il passe
    /// avant le lecteur, qui sinon ouvrirait le dernier rapport du coffre.)
    func test1Accueil() {
        let app = lancer([:])
        if profil == .mac {
            // ⚙, − et +, la loupe, l'analyse, +, les fichiers, le dossier.
            controlerBarreMac(app, ecran: "accueil", minimum: 8,
                              libelles: ["Réglages", "Rechercher", "Analyse du coffre", "Nouveau document"])
            // « Ouvrir un fichier » (le dossier et son ▾) : un bouton double, dont la barre du Mac perd le
            // libellé — il compte parmi les 8 commandes.
            ouvrirMenuMac(app, "Réglages", ecran: "accueil-reglages", entrees: ["Réglages", "Aide", "Voir un exemple"])
            return
        }
        var attendus = ["accueil.reglages", "accueil.nouveau", "accueil.dossier",
                        "accueil.recherche", "accueil.analyse"]
        // Sur iPhone, « Fichiers du coffre » est dans le menu du dossier : la barre ne tenait pas tout.
        if profil != .iphone { attendus.append("accueil.fichiers") }
        if profil == .mac { attendus += ["accueil.reduire", "accueil.agrandir"] }
        controlerBarre(app, ecran: "accueil", attendus: attendus, facultatifs: [])
        ouvrirMenu(app, "accueil.reglages", ecran: "accueil-reglages",
                   entrees: ["Réglages", "Aide", "Voir un exemple"])
    }

    /// Le lecteur, d'un document du disque : sur iPhone, trois icônes et le « … » ; sur le Duo, sa
    /// colonne ; sur iPad et Mac, la barre entière.
    func test2Lecteur() {
        let app = lancer(["OKIA_RENDER_FILE": "\(essai)/document.md", "OKIA_RENDER_NAME": "Essai des barres.md"])
        if profil == .mac {
            // <, écoute, apparence, taille, sommaire, entités, annoter, modifier, partage, dossier, « … »,
            // et le champ de recherche.
            controlerBarreMac(app, ecran: "lecteur", minimum: 11, libelles: ["Plus"])
            ouvrirMenuMac(app, "Plus", ecran: "lecteur-plus", entrees: ["Statistiques", "Importer un document…"])
            return
        }
        let facultatifs = ["lecteur.intelligence", "lecteur.traduction", "lecteur.revisions", "lecteur.diaporama"]
        let attendus: [String]
        let menu: [String]
        switch profil {
        case .iphone:
            attendus = ["lecteur.retour", "lecteur.apparence", "lecteur.plus"]
            menu = ["Sommaire", "Entités", "Annoter", "Statistiques", "Partager"]
        case .duo:
            attendus = ["lecteur.retour", "lecteur.ecoute", "lecteur.entites", "lecteur.apparence", "lecteur.plus"]
            menu = ["Sommaire", "Annoter", "Statistiques", "Partager"]
        case .ipad:
            attendus = ["lecteur.retour", "lecteur.ecoute", "lecteur.apparence", "lecteur.sommaire",
                        "lecteur.entites", "lecteur.annoter", "lecteur.modifier", "lecteur.partage", "lecteur.plus"]
            menu = ["Statistiques", "Ouvrir un fichier", "Importer un document…"]
        case .mac:
            attendus = ["lecteur.retour", "lecteur.ecoute", "lecteur.apparence", "lecteur.sommaire",
                        "lecteur.entites", "lecteur.annoter", "lecteur.modifier", "lecteur.partage",
                        "lecteur.ouvrir", "lecteur.plus"]
            menu = ["Statistiques", "Importer un document…"]
        }
        controlerBarre(app, ecran: "lecteur", attendus: attendus, facultatifs: facultatifs)
        ouvrirMenu(app, "lecteur.plus", ecran: "lecteur-plus", entrees: menu)
    }

    /// L'éditeur : Terminé, l'état de l'enregistrement, le sélecteur d'affichage (absent du Mac
    /// jusqu'au build 352), annuler, rétablir et le « … » ; sur le Duo, Fermer dans la colonne.
    func test3Editeur() {
        let app = lancer(["OKIA_RENDER_FILE": "\(essai)/document.md", "OKIA_RENDER_NAME": "Essai des barres.md",
                          "OKIA_EDITER": "1"])
        if profil == .mac {
            // ✓, le sélecteur (texte, côte à côte, aperçu), annuler, rétablir, « … », Terminé.
            controlerBarreMac(app, ecran: "editeur", minimum: 6, libelles: ["Terminé", "Plus"], selecteur: true)
            ouvrirMenuMac(app, "Plus", ecran: "editeur-plus", entrees: ["Insérer", "Document"])
            return
        }
        var attendus = ["editeur.termine", "editeur.etat", "editeur.affichage", "editeur.plus"]
        var facultatifs: [String] = []
        // La colonne serrée du Duo range annuler et rétablir dans le « … », et n'a pas de Fermer ;
        // l'iPhone étroit (moins de 420 points) les y range aussi, pour garder le sélecteur.
        let etroit = ProcessInfo.processInfo.environment["OKIA_PROFIL"]?.hasSuffix("-etroit") == true
        if profil == .duo { facultatifs = ["editeur.annuler", "editeur.retablir", "editeur.fermer"] }
        else if etroit { facultatifs = ["editeur.annuler", "editeur.retablir"] }
        else { attendus += ["editeur.annuler", "editeur.retablir"] }
        controlerBarre(app, ecran: "editeur", attendus: attendus, facultatifs: facultatifs)
        ouvrirMenu(app, "editeur.plus", ecran: "editeur-plus", entrees: ["Insérer", "Document"])
    }

    /// Mac : la barre des menus — les commandes de md Viewer dans Fichier, l'aide dans Aide.
    func test4MenusDuMac() throws {
        #if !targetEnvironment(macCatalyst)
        throw XCTSkip("La barre des menus n'existe que sur Mac.")
        #else
        let app = lancer([:])
        XCTAssertTrue(barreMac(app).buttons["Réglages"].waitForExistence(timeout: 30)
                      || barreMac(app).menuButtons["Réglages"].waitForExistence(timeout: 5), "l'accueil ne s'affiche pas")
        let titres = app.menuBars.menuBarItems.allElementsBoundByIndex.map(\.title)
        XCTAssertGreaterThanOrEqual(titres.count, 6, "barre des menus incomplète : \(titres)")
        var trouvees = Set<String>()
        for item in app.menuBars.menuBarItems.allElementsBoundByIndex where !item.title.isEmpty && item.title != "Apple" {
            item.click()
            trouvees.formUnion(item.menuItems.allElementsBoundByIndex.map(\.title))
            capturer(app, "menu-\(item.title)")
            app.typeKey(.escape, modifierFlags: [])
        }
        for entree in ["Ouvrir…", "Importer un document…", "Dossier d’import surveillé…", "Analyser le coffre…",
                       "Fichiers du coffre…", "Rechercher dans le coffre…", "Interroger le coffre…",
                       "Toutes les annotations…", "Recharger le coffre", "Aide de md Viewer", "Nouveautés de la 1.7"] {
            XCTAssertTrue(trouvees.contains(entree), "menu du Mac : « \(entree) » manque")
        }
        // « Ouvrir… » est celui du système (un second ⌘O ferait tomber le menu) : actif grâce à AppDelegate.open(_:).
        app.menuBars.menuBarItems["Fichier"].click()
        let ouvrir = app.menuItems.matching(NSPredicate(format: "title == %@", "Ouvrir…")).allElementsBoundByIndex
        XCTAssertTrue(ouvrir.contains { $0.isEnabled }, "menu du Mac : « Ouvrir… » est grisé (AppDelegate.open(_:) ne le reçoit plus ?)")
        app.typeKey(.escape, modifierFlags: [])
        #endif
    }

    /// iPad : la barre des menus (iPadOS 26), écran par écran. Elle paraît quand on touche le nom de
    /// l'app dans la barre d'état ; ses menus appartiennent au système. UIKit laisse tomber sans rien
    /// dire un menu entier dont un titre ou un raccourci est déjà pris (⌘O avait vidé Fichier) : chaque
    /// menu est donc ouvert et ses entrées cherchées.
    func test5MenusDeLiPad() throws {
        guard profil == .ipad else { throw XCTSkip("La barre des menus de l'iPad.") }
        #if !targetEnvironment(macCatalyst)
        var app = lancer([:])
        XCTAssertTrue(element(app, "accueil.reglages").waitForExistence(timeout: 30), "[ipad] l'accueil ne s'affiche pas")
        menuIPad(app, "md Viewer", ecran: "accueil", entrees: ["Réglages…", "Librairies & licences"])
        menuIPad(app, "Fichier", ecran: "accueil",
                 entrees: ["Nouveau document", "Nouvelle pensée", "Importer un document…", "Analyser le coffre…",
                           "Fichiers du coffre…", "Rechercher dans le coffre…", "Interroger le coffre…",
                           "Toutes les annotations…", "Recharger le coffre", "Ouvrir dans une nouvelle fenêtre", "Ouvrir…"],
                 actives: ["Ouvrir…", "Nouvelle pensée"])
        menuIPad(app, "Présentation", ecran: "accueil", entrees: ["Coffre", "Pensées"])
        menuIPad(app, "Aide", ecran: "accueil", entrees: ["Aide de md Viewer", "Nouveautés de la 1.7", "Voir un exemple"])
        app.terminate()

        app = lancer(["OKIA_RENDER_FILE": "\(essai)/document.md", "OKIA_RENDER_NAME": "Essai des barres.md"])
        XCTAssertTrue(element(app, "lecteur.plus").waitForExistence(timeout: 30), "[ipad] le lecteur ne s'affiche pas")
        menuIPad(app, "Fichier", ecran: "lecteur", entrees: ["Partager", "Importer un document…"])
        menuIPad(app, "Édition", ecran: "lecteur", entrees: ["Modifier", "Rechercher dans le document"], actives: ["Modifier"])
        menuIPad(app, "Présentation", ecran: "lecteur",
                 entrees: ["Écran d’accueil", "Sommaire", "Entités", "Annoter", "Apparence", "Traduire",
                           "Écouter le document", "Révisions", "Statistiques"], actives: ["Sommaire", "Statistiques"])
        menuIPad(app, "Document", ecran: "lecteur", entrees: ["Résumé du document", "Discuter avec le document"])
        app.terminate()

        app = lancer(["OKIA_RENDER_FILE": "\(essai)/document.md", "OKIA_RENDER_NAME": "Essai des barres.md",
                      "OKIA_EDITER": "1"])
        XCTAssertTrue(element(app, "editeur.plus").waitForExistence(timeout: 30), "[ipad] l'éditeur ne s'affiche pas")
        sleep(1)   // l'éditeur confie ses menus au lecteur (RelaisMenus) une fois posé
        menuIPad(app, "Fichier", ecran: "editeur", entrees: ["Enregistrer", "Terminé"], actives: ["Terminé"])
        menuIPad(app, "Présentation", ecran: "editeur", entrees: ["Texte", "Côte à côte", "Aperçu", "Affichage"])
        menuIPad(app, "Insérer", ecran: "editeur", entrees: ["Image", "Tableau", "Séparateur"])   // « Diapositive » : dans un diaporama seulement
        menuIPad(app, "Format", ecran: "editeur",
                 entrees: ["Titre", "Gras", "Italique", "Barré", "Code en ligne", "Liste", "Liste numérotée",
                           "Liste de tâches", "Bloc de citation", "Lien"], actives: ["Gras", "Lien"])
        menuIPad(app, "Document", ecran: "editeur", entrees: ["Propriétés…", "Statistiques", "Enregistrer comme modèle"])
        #endif
    }

    // MARK: - Les contrôles

    private func lancer(_ env: [String: String]) -> XCUIApplication {
        let app = XCUIApplication()
        // En français, comme les libellés cherchés ; l'achat fait, pour que l'option Analytic montre
        // ses boutons ; le coffre de démonstration, qui ne touche ni aux réglages ni au vrai coffre.
        app.launchEnvironment = ["OKIA_UI_LANG": "fr", "OKIA_CAPTURE": "1", "OKIA_ACHAT": "achete",
                                 "OKIA_DEMO": "\(essai)/demo"].merging(env) { $1 }
        app.launch()
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func controlerBarre(_ app: XCUIApplication, ecran: String, attendus: [String], facultatifs: [String]) {
        let premier = element(app, attendus[0])
        XCTAssertTrue(premier.waitForExistence(timeout: 30), "[\(profil)] \(ecran) : l'écran ne s'affiche pas")
        // La barre se pose, et les capsules de Liquid Glass s'animent.
        sleep(2)
        capturer(app, ecran)
        let fenetre = app.windows.firstMatch.frame
        var poses: [(String, CGRect)] = []
        for id in attendus + facultatifs {
            let e = element(app, id)
            guard e.exists else {
                if attendus.contains(id) {
                    XCTFail("[\(profil)] \(ecran) : « \(id) » absent de la barre (tombé faute de place ?)")
                }
                continue
            }
            let f = e.frame
            XCTAssertTrue(e.isHittable, "[\(profil)] \(ecran) : « \(id) » présent mais ne se touche pas (caché ou hors de l'écran) \(f)")
            XCTAssertTrue(f.width >= 8 && f.height >= 8, "[\(profil)] \(ecran) : « \(id) » sans taille \(f)")
            XCTAssertTrue(fenetre.insetBy(dx: -1, dy: -1).contains(f), "[\(profil)] \(ecran) : « \(id) » sort de la fenêtre \(f) / \(fenetre)")
            poses.append((id, f))
        }
        for i in poses.indices {
            for j in poses.indices where j > i {
                let r = poses[i].1.intersection(poses[j].1)
                if !r.isNull, r.width > 2, r.height > 2 {
                    XCTFail("[\(profil)] \(ecran) : « \(poses[i].0) » et « \(poses[j].0) » se chevauchent")
                }
            }
        }
    }

    private func ouvrirMenu(_ app: XCUIApplication, _ id: String, ecran: String, entrees: [String]) {
        let bouton = element(app, id)
        guard bouton.exists, bouton.isHittable else { return }   // déjà signalé par controlerBarre
        #if targetEnvironment(macCatalyst)
        bouton.click()
        #else
        bouton.tap()
        #endif
        sleep(1)
        capturer(app, ecran)
        for entree in entrees {
            let e = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR title == %@", entree, entree)).firstMatch
            XCTAssertTrue(e.waitForExistence(timeout: 3), "[\(profil)] menu \(id) : « \(entree) » manque")
        }
    }

    #if targetEnvironment(macCatalyst)
    /// La barre d'outils du Mac : un NSToolbar d'AppKit, à part de la vue de SwiftUI. Ses commandes y
    /// perdent les identifiants (`accueil.…`) et parfois leur libellé (une icône seule y prend le nom
    /// de son symbole : « zoom arrière », « Liste à puces dans un rectangle ») : le test les compte, et
    /// vérifie les libellés qui survivent (les menus, les textes).
    /// La barre de la fenêtre, pas une barre plus haute (celle de mise en forme) : XCUITest refuse un
    /// prédicat sur `frame` (« Invalid key path height »), le tri se fait donc ici.
    private func barreMac(_ app: XCUIApplication) -> XCUIElement {
        let barres = app.toolbars
        _ = barres.firstMatch.waitForExistence(timeout: 30)
        return barres.allElementsBoundByIndex.first { $0.frame.height < 100 } ?? barres.firstMatch
    }

    private func controlerBarreMac(_ app: XCUIApplication, ecran: String, minimum: Int, libelles: [String],
                                   selecteur: Bool = false) {
        let barre = barreMac(app)
        XCTAssertTrue(barre.waitForExistence(timeout: 30), "[mac] \(ecran) : pas de barre d'outils")
        sleep(3)
        capturer(app, ecran)
        let fenetre = app.windows.firstMatch.frame
        let types: [XCUIElement.ElementType] = [.button, .menuButton, .segmentedControl, .searchField, .popUpButton]
        var commandes: [XCUIElement] = []
        for t in types { commandes += barre.descendants(matching: t).allElementsBoundByIndex }
        // Les boutons d'un sélecteur ou d'un bouton double (dossier ▾) comptent pour une commande.
        let cadres = commandes.map(\.frame)
        commandes = commandes.enumerated().filter { i, e in
            !cadres.enumerated().contains { j, c in j != i && c != e.frame && c.contains(e.frame) }
        }.map(\.element)
        let noms = commandes.map { "\($0.elementType.rawValue):\($0.label.isEmpty ? $0.identifier : $0.label)" }
        let liste = XCTAttachment(string: noms.joined(separator: "\n"))
        liste.name = "mac-\(ecran)-barre.txt"; liste.lifetime = .keepAlways; add(liste)
        XCTAssertGreaterThanOrEqual(commandes.count, minimum, "[mac] \(ecran) : \(commandes.count) commandes dans la barre, \(minimum) attendues : \(noms)")
        for l in libelles {
            XCTAssertTrue(commandes.contains { $0.label == l }, "[mac] \(ecran) : « \(l) » absent de la barre : \(noms)")
        }
        if selecteur {
            XCTAssertTrue(commandes.contains { $0.elementType == .segmentedControl || $0.elementType == .radioGroup }
                          || barre.descendants(matching: .radioButton).count >= 2,
                          "[mac] \(ecran) : le sélecteur d'affichage manque : \(noms)")
        }
        for e in commandes {
            let f = e.frame
            XCTAssertTrue(f.width >= 8 && f.height >= 8, "[mac] \(ecran) : « \(e.label) » sans taille \(f)")
            XCTAssertTrue(fenetre.insetBy(dx: -1, dy: -1).contains(f), "[mac] \(ecran) : « \(e.label) » sort de la fenêtre \(f)")
        }
        for i in commandes.indices {
            for j in commandes.indices where j > i {
                let (a, b) = (commandes[i].frame, commandes[j].frame)
                // Un sélecteur et ses segments : l'un dans l'autre, à un ou deux points près.
                if a.insetBy(dx: -3, dy: -3).contains(b) || b.insetBy(dx: -3, dy: -3).contains(a) { continue }
                let r = a.intersection(b)
                if !r.isNull, r.width > 2, r.height > 2 {
                    XCTFail("[mac] \(ecran) : « \(commandes[i].label) » et « \(commandes[j].label) » se chevauchent")
                }
            }
        }
    }

    private func ouvrirMenuMac(_ app: XCUIApplication, _ libelle: String, ecran: String, entrees: [String]) {
        let barre = barreMac(app)
        let bouton = [barre.menuButtons[libelle], barre.buttons[libelle], barre.popUpButtons[libelle]].first { $0.exists }
        guard let bouton else { return }   // déjà signalé
        bouton.click()
        sleep(1)
        capturer(app, ecran)
        for entree in entrees {
            let e = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR title == %@", entree, entree)).firstMatch
            XCTAssertTrue(e.waitForExistence(timeout: 3), "[mac] menu « \(libelle) » : « \(entree) » manque")
        }
        app.typeKey(.escape, modifierFlags: [])
    }
    #else
    private func controlerBarreMac(_ app: XCUIApplication, ecran: String, minimum: Int, libelles: [String], selecteur: Bool = false) {}
    private func ouvrirMenuMac(_ app: XCUIApplication, _ libelle: String, ecran: String, entrees: [String]) {}
    private func barreMac(_ app: XCUIApplication) -> XCUIElement { app }
    #endif

    #if !targetEnvironment(macCatalyst)
    /// iPad : ouvre un menu de la barre des menus (en la faisant paraître au besoin) et cherche ses entrées.
    private func menuIPad(_ app: XCUIApplication, _ menu: String, ecran: String, entrees: [String], actives: [String] = []) {
        let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let titre = sb.buttons.matching(NSPredicate(format: "label == %@", menu)).firstMatch
        if !titre.exists {
            let nom = sb.statusBars.staticTexts["md Viewer"]
            guard nom.waitForExistence(timeout: 5) else {
                XCTFail("[ipad] \(ecran) : le nom de l'app manque à la barre d'état"); return
            }
            nom.tap()
        }
        guard titre.waitForExistence(timeout: 5) else {
            XCTFail("[ipad] \(ecran) : menu « \(menu) » absent de la barre des menus"); return
        }
        titre.tap()
        sleep(1)
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = "ipad-\(ecran)-menu-\(menu)"
        a.lifetime = .keepAlways
        add(a)
        for entree in entrees {
            let predicat = NSPredicate(format: "label == %@", entree)
            let e = [sb, app].map { $0.descendants(matching: .any).matching(predicat).firstMatch }.first { $0.exists }
            guard let e else {
                XCTFail("[ipad] \(ecran) : « \(entree) » manque au menu \(menu)"); continue
            }
            if actives.contains(entree) {
                XCTAssertTrue(e.isEnabled, "[ipad] \(ecran) : « \(entree) » du menu \(menu) est grisé")
            }
        }
        // Refermer le menu : retoucher son titre.
        if titre.isHittable { titre.tap() }
        sleep(1)
    }
    #endif

    private func capturer(_ app: XCUIApplication, _ nom: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = "\(ProcessInfo.processInfo.environment["OKIA_PROFIL"] ?? profil.rawValue)-\(nom)"
        a.lifetime = .keepAlways
        add(a)
    }
}
