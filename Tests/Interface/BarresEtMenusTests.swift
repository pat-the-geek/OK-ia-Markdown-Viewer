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
        XCTAssertTrue(element(app, "accueil.reglages").waitForExistence(timeout: 30), "l'accueil ne s'affiche pas")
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

    private func capturer(_ app: XCUIApplication, _ nom: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = "\(ProcessInfo.processInfo.environment["OKIA_PROFIL"] ?? profil.rawValue)-\(nom)"
        a.lifetime = .keepAlways
        add(a)
    }
}
