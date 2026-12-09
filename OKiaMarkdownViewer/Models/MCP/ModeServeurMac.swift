import SwiftUI

/// 1.6 — Le mode serveur du Mac (Patrick, 30/11/2026) : md Viewer se range dans la barre des menus,
/// sans fenêtre ni Dock, et ne se ferme plus — le serveur MCP et les appareils reliés vivent tant
/// que l'app vit. La mécanique AppKit (icône, ranger, ⌘Q qui range) est dans le module `ServicesMac`
/// (`BarreDeMenusMd`) ; l'app lui donne ses textes, dans ses quinze langues, et lui ouvre une
/// fenêtre quand il n'en a plus à remonter.
enum ModeServeurMac {
    /// Lu aussi par `BarreDeMenusMd` : même clé des deux côtés.
    static let cle = "okia.modeServeur"

    /// Le mode n'a de sens que sur Mac, avec l'option Analytic (le serveur MCP en dépend).
    static var possible: Bool {
        #if targetEnvironment(macCatalyst)
        return true
        #else
        return false
        #endif
    }

    #if targetEnvironment(macCatalyst)
    /// L'objet AppKit, gardé tant que l'app vit.
    private static var barre: NSObject?

    /// Appelé par `brancherServices` une fois le module chargé.
    @MainActor
    static func brancher(_ module: Bundle) {
        guard barre == nil, let classe = module.classNamed("BarreDeMenusMd") as? NSObject.Type else { return }
        let centre = NotificationCenter.default
        // ⚠️ Observateurs posés AVANT de créer l'objet : il peut demander ses textes tout de suite.
        // `queue: nil` : le menu attend la réponse, la notification est servie sur-le-champ.
        centre.addObserver(forName: Notification.Name("okia.barre.etat"), object: nil, queue: nil) { n in
            guard let textes = n.object as? NSMutableDictionary else { return }
            MainActor.assumeIsolated { remplir(textes) }
        }
        centre.addObserver(forName: Notification.Name("okia.barre.nouvelleFenetre"), object: nil, queue: .main) { _ in
            UIApplication.shared.requestSceneSessionActivation(nil, userActivity: nil, options: nil, errorHandler: nil)
        }
        barre = classe.init()
    }

    /// Ce que montre le menu de l'icône : l'état du serveur d'abord, puis les actions.
    @MainActor
    private static func remplir(_ textes: NSMutableDictionary) {
        let serveur = ServeurMCPCoffre.partage
        var lignes: [String] = []
        if serveur.actif {
            lignes.append(tr("Serveur en service, port %d", Int(ServeurMCPCoffre.port)))
        } else {
            lignes.append(serveur.erreur ?? tr("Serveur arrêté"))
        }
        if ModeCoffre.courant == .fournisseur {
            let n = AppareilsRelies.partage.appareils.count
            lignes.append(n == 0 ? tr("Aucun appareil relié.") : tr("Appareils reliés : %d", n))
            if serveur.adressesTailscale.isEmpty { lignes.append(tr("Tailscale n’est pas connecté sur ce Mac.")) }
        }
        if UserDefaults.standard.bool(forKey: ServeurMCPCoffre.cleReglage) {
            lignes.append(tr("Coffre ouvert aux assistants"))
        }
        if OutilsMCPCoffre.lectureSeule { lignes.append(tr("Coffre en lecture seule")) }
        textes["lignes"] = lignes
        textes["ouvrir"] = tr("Ouvrir md Viewer")
        textes["masquer"] = tr("Ranger dans la barre des menus")
        textes["connexion"] = tr("Ouvrir à la connexion")
        textes["quitter"] = tr("Quitter md Viewer — arrête le serveur")
    }
    #endif
}

/// Réglages ▸ Mode serveur (Mac).
struct ModeServeurSection: View {
    @AppStorage(ModeServeurMac.cle) private var actif = false

    var body: some View {
        Section {
            Toggle(isOn: $actif) {
                Label(tr("Mode serveur"), systemImage: "menubar.rectangle")
            }
        } footer: {
            Text(tr("md Viewer se range dans la barre des menus, sans fenêtre ni Dock, et reste ouvert pour servir le coffre à vos appareils et à vos assistants. Fermer la fenêtre ou ⌘Q le range ; « Quitter » dans le menu de l’icône arrête le serveur."))
        }
    }
}
