import SwiftUI
import UIKit

/// La barre des menus du Mac porte toutes les commandes de md Viewer (19/12/2026 ; Patrick :
/// « vérifie que sur mac, toutes les options sont possibles par les menus mac »). Avant, elle n'avait
/// que le coffre et l'aide : le lecteur et l'éditeur ne s'utilisaient qu'à la souris, par la barre
/// d'outils.
///
/// Chaque écran publie ses menus (`focusedSceneValue`) : la barre prend ceux de l'éditeur, sinon du
/// lecteur, sinon de l'accueil — l'accueil reste vivant sous le lecteur (`RootView`), le lecteur sous
/// l'éditeur. ⚠️ L'éditeur est présenté en plein écran : ce qu'il publie lui-même ne remonte pas à
/// la fenêtre (vérifié au relevé, 19/12/2026). Il confie ses menus au lecteur (`RelaisMenus`), qui
/// les publie.
///
/// Les menus reprennent les sous-menus de l'écran (le « … » de l'éditeur, le partage du lecteur) :
/// une seule liste de commandes, qu'on les prenne par la barre d'outils ou par la barre des menus.
///
/// ⛔ Un même titre dans deux menus (deux groupes) fait tomber l'un des deux menus, en entier et sans
/// rien dire : UIKit nomme chaque commande par son titre (« Inserted elements conflict with
/// existing elements », au journal ; 19/12/2026 — Format disparaissait pour son « Code », déjà un
/// thème du texte). Dans un même menu, les doublons passent. C'est aussi pourquoi « Ouvrir… » et
/// « Nouvelle fenêtre » sont ceux du système. Après tout ajout : le relevé (`OKIA_RELEVE_MENUS`).
struct MenusEcran {
    /// Dans Fichier, après les commandes du coffre.
    var fichier: AnyView?
    var edition: AnyView?
    var presentation: AnyView?
    var inserer: AnyView?
    var format: AnyView?
    var document: AnyView?
}

/// Ce qui vaut partout tant que l'éditeur n'est pas ouvert : les réglages, les licences, l'exemple,
/// un nouveau document, une nouvelle pensée. L'accueil les publie, même sous le lecteur.
struct MenusGlobaux {
    var reglages: () -> Void
    var licences: () -> Void
    var exemple: () -> Void
    var nouvellePensee: () -> Void
    var nouveauDocument: AnyView
}

/// Les menus de l'éditeur, confiés au lecteur qui l'a présenté.
@MainActor final class RelaisMenus: ObservableObject {
    @Published var editeur: MenusEcran?
}

private struct CleRelaisMenus: EnvironmentKey {
    static let defaultValue: RelaisMenus? = nil
}

extension EnvironmentValues {
    var relaisMenus: RelaisMenus? {
        get { self[CleRelaisMenus.self] }
        set { self[CleRelaisMenus.self] = newValue }
    }
}

struct CleMenusGlobaux: FocusedValueKey { typealias Value = MenusGlobaux }
struct CleMenusAccueil: FocusedValueKey { typealias Value = MenusEcran }
struct CleMenusLecteur: FocusedValueKey { typealias Value = MenusEcran }
struct CleMenusEditeur: FocusedValueKey { typealias Value = MenusEcran }

extension FocusedValues {
    var menusGlobaux: MenusGlobaux? { get { self[CleMenusGlobaux.self] } set { self[CleMenusGlobaux.self] = newValue } }
    var menusAccueil: MenusEcran? { get { self[CleMenusAccueil.self] } set { self[CleMenusAccueil.self] = newValue } }
    var menusLecteur: MenusEcran? { get { self[CleMenusLecteur.self] } set { self[CleMenusLecteur.self] = newValue } }
    var menusEditeur: MenusEcran? { get { self[CleMenusEditeur.self] } set { self[CleMenusEditeur.self] = newValue } }
}

/// Le lecteur publie les menus que l'éditeur lui confie. Une petite vue à part : le lecteur entier
/// (sa page web) ne se recalcule pas à chaque changement de l'éditeur.
struct PublierMenusEditeur: View {
    @ObservedObject var relais: RelaisMenus
    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .focusedSceneValue(\.menusEditeur, relais.editeur)
    }
}

/// Les appareils qui ont une barre des menus : le Mac, et l'iPad depuis iPadOS 26 (Patrick,
/// 19/12/2026 : « Pour le iPad ? On peut aussi ajouter les menus ? »). L'iPhone n'en a pas : ses
/// écrans ne publient rien, et ses boutons gardent leurs raccourcis clavier.
enum BarreDesMenus {
    static let presente: Bool = {
        #if targetEnvironment(macCatalyst)
        return true
        #else
        return UIDevice.current.userInterfaceIdiom == .pad
        #endif
    }()
}

struct CommandesMac: Commands {
    @FocusedValue(\.menusGlobaux) private var globaux
    @FocusedValue(\.menusAccueil) private var accueil
    @FocusedValue(\.menusLecteur) private var lecteur
    @FocusedValue(\.menusEditeur) private var editeur

    private var ecran: MenusEcran? { editeur ?? lecteur ?? accueil }
    /// Une feuille de l'accueil ne s'ouvre pas par-dessus l'éditeur, présenté en plein écran.
    private var global: MenusGlobaux? { editeur == nil ? globaux : nil }

    var body: some Commands {
        // md Viewer › Réglages… (⌘,), comme toute app Mac.
        CommandGroup(replacing: .appSettings) {
            Button(tr("Réglages") + "…") { global?.reglages() }
                .keyboardShortcut(",", modifiers: .command)
                .disabled(global == nil)
        }
        CommandGroup(after: .appInfo) {
            Button(tr("Librairies & licences")) { global?.licences() }
                .disabled(global == nil)
        }
        // ⛔ Plus à la place de « Nouveau » (`replacing: .newItem`) : depuis macOS 27.3, le menu
        // Fichier de Mac Catalyst est celui des documents de UIKit (Dupliquer, Déplacer,
        // Renommer…), et SwiftUI n'y insère plus rien à cet emplacement — le menu Fichier n'avait
        // plus aucune commande de md Viewer (test des barres et menus, 19/12/2026 ; Patrick : « il
        // n'y a pas vraiment de menu dans l'app testflight »). Après Importer/Exporter, elles y sont,
        // dans l'ordre (avant « Enregistrer », elles venaient à l'envers). SwiftUI y écarte aussi
        // une commande au raccourci déjà pris par le système : « Ouvrir… » (⌘O) et « Nouvelle
        // fenêtre » (⌘N) sont ceux de macOS — `open:` est reçu par `AppDelegate`.
        #if targetEnvironment(macCatalyst)
        CommandGroup(replacing: .newItem) {}
        CommandGroup(after: .importExport) { commandesFichier }
        #else
        // L'iPad (iPadOS 26) : à la place de « Nouveau ». ⛔ Un raccourci déjà pris fait tomber
        // le groupe entier, comme un titre : notre « Ouvrir… » (⌘O) vidait le menu Fichier.
        CommandGroup(replacing: .newItem) { commandesFichier }
        #endif
        CommandGroup(after: .pasteboard) {
            if let v = ecran?.edition {
                Divider()
                v
            }
        }
        CommandGroup(after: .sidebar) {
            if let v = ecran?.presentation { v }
        }
        CommandMenu(tr("Insérer")) {
            if let v = ecran?.inserer { v } else { Button(tr("Insérer")) {}.disabled(true) }
        }
        CommandMenu(tr("Format")) {
            if let v = ecran?.format { v } else { Button(tr("Format")) {}.disabled(true) }
        }
        CommandMenu(tr("Document")) {
            if let v = ecran?.document { v } else { Button(tr("Document")) {}.disabled(true) }
        }
        // 1.7 : le menu Aide du Mac ouvre l'aide de md Viewer (⌘?), comme toute app Mac.
        CommandGroup(replacing: .help) {
            Button(tr("Aide de md Viewer")) {
                NotificationCenter.default.post(name: .okiaAide, object: nil)
            }
            .keyboardShortcut("?", modifiers: .command)
            Button(tr("Nouveautés de la 1.7")) {
                NotificationCenter.default.post(name: .okiaNouveautes, object: nil)
            }
            Divider()
            Button(tr("Voir un exemple")) { global?.exemple() }
                .disabled(global == nil)
        }
    }

    /// Le menu Fichier : ouvrir, créer, le coffre, puis ce que l'écran y ajoute.
    @ViewBuilder private var commandesFichier: some View {
        // « Ouvrir… » (⌘O) et « Nouvelle fenêtre » (⌘N) sont ceux du système, sur Mac comme sur
        // iPad : `open:` est reçu par `AppDelegate`.
        // Pour comparer (1.4) : ce document dans une autre fenêtre.
        CommandeNouvelleFenetre()
        Menu(tr("Nouveau document")) {
            if let g = global { g.nouveauDocument }
        }
        .disabled(global == nil)
        Button(tr("Nouvelle pensée")) { global?.nouvellePensee() }
            .keyboardShortcut("n", modifiers: [.command, .shift])
            .disabled(global == nil)
        Divider()
        Button(tr("Importer un document…")) {
            NotificationCenter.default.post(name: .okiaImporter, object: nil)
        }
        .keyboardShortcut("i", modifiers: [.command, .shift])
        #if targetEnvironment(macCatalyst)
        Button(tr("Dossier d’import surveillé…")) {
            NotificationCenter.default.post(name: .okiaDossierSurveille, object: nil)
        }
        #endif
        Button(tr("Analyser le coffre…")) {
            NotificationCenter.default.post(name: .okiaAnalyseCoffre, object: nil)
        }
        .keyboardShortcut("k", modifiers: [.command, .shift])
        Button(tr("Fichiers du coffre…")) {
            NotificationCenter.default.post(name: .okiaFichiersCoffre, object: nil)
        }
        .keyboardShortcut("o", modifiers: [.command, .shift])
        Button(tr("Rechercher dans le coffre…")) {
            NotificationCenter.default.post(name: .okiaRechercheCoffre, object: nil)
        }
        .keyboardShortcut("f", modifiers: [.command, .shift])
        Button(tr("Interroger le coffre…")) {
            NotificationCenter.default.post(name: .okiaInterrogerCoffre, object: nil)
        }
        .keyboardShortcut("j", modifiers: [.command, .shift])
        Button(tr("Toutes les annotations…")) {
            NotificationCenter.default.post(name: .okiaAnnotations, object: nil)
        }
        .keyboardShortcut("a", modifiers: [.command, .shift])
        // Relire le coffre sans attendre la relecture suivante (Patrick, 12/11/2026).
        Button(tr("Recharger le coffre")) {
            Task { await VaultStore.partage.rafraichirEnArrierePlan(forcee: true) }
        }
        .keyboardShortcut("r", modifiers: .command)
        if let v = ecran?.fichier {
            Divider()
            v
        }
    }
}
