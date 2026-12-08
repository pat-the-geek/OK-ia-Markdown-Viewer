import SwiftUI
import UIKit

// 1.7 — Les thèmes du texte de l'éditeur (Patrick, 8/12/2026) : le Markdown en couleurs, comme dans
// un éditeur de code. L'aperçu, lui, garde le thème de lecture de l'app (`ReaderTheme`).
// Chaque couleur a sa valeur claire et sombre : le thème suit l'apparence de l'appareil.

enum ThemeEditeur: String, CaseIterable, Identifiable {
    case document, couleurs, code, solarized

    var id: String { rawValue }

    var nom: String {
        switch self {
        case .document:  return tr("Document")
        case .couleurs:  return tr("Texte coloré")
        case .code:      return tr("Code")
        case .solarized: return "Solarized"
        }
    }

    static var courant: ThemeEditeur {
        ThemeEditeur(rawValue: UserDefaults.standard.string(forKey: cle) ?? "") ?? .document
    }
    static let cle = "okia.themeEditeur"

    var palette: PaletteEditeur {
        switch self {
        case .document:
            return PaletteEditeur(
                fond: .systemBackground, texte: .label, titre: .label, marque: Surligneur.accent,
                gras: nil, italique: nil, lien: .link, adresse: .secondaryLabel,
                code: .label, codeFond: .quaternarySystemFill, citation: .secondaryLabel,
                commentaire: .tertiaryLabel, mono: false, titresGrands: true)
        case .couleurs:
            return PaletteEditeur(
                fond: .systemBackground, texte: .label,
                titre: .dyn(0xC2410C, 0xFB923C), marque: Surligneur.accent,
                gras: .dyn(0xB91C1C, 0xF87171), italique: .dyn(0x7C3AED, 0xC4B5FD),
                lien: .dyn(0x2563EB, 0x60A5FA), adresse: .secondaryLabel,
                code: .dyn(0x047857, 0x34D399), codeFond: .quaternarySystemFill,
                citation: .dyn(0x0F766E, 0x5EEAD4), commentaire: .tertiaryLabel,
                mono: false, titresGrands: true)
        case .code:
            // Les couleurs d'un éditeur de code, en clair et en sombre.
            return PaletteEditeur(
                fond: .dyn(0xFFFFFF, 0x1F1F24), texte: .dyn(0x1D1D1F, 0xDFDFE0),
                titre: .dyn(0x9B2393, 0xFC5FA3), marque: .dyn(0x643820, 0xFD8F3F),
                gras: .dyn(0x3900A0, 0xD0A8FF), italique: .dyn(0x0F68A0, 0x41A1C0),
                lien: .dyn(0x0E0EFF, 0x6699FF), adresse: .dyn(0x5D6C79, 0x7F8C98),
                code: .dyn(0xC41A16, 0xFC6A5D), codeFond: .dyn(0xF4F4F4, 0x29292E),
                citation: .dyn(0x326D74, 0x67B7A4), commentaire: .dyn(0x5D6C79, 0x6C7986),
                mono: true, titresGrands: false)
        case .solarized:
            return PaletteEditeur(
                fond: .dyn(0xFDF6E3, 0x002B36), texte: .dyn(0x586E75, 0x93A1A1),
                titre: .dyn(0xCB4B16, 0xCB4B16), marque: .dyn(0xB58900, 0xB58900),
                gras: .dyn(0xDC322F, 0xDC322F), italique: .dyn(0x6C71C4, 0x6C71C4),
                lien: .dyn(0x268BD2, 0x268BD2), adresse: .dyn(0x93A1A1, 0x586E75),
                code: .dyn(0x2AA198, 0x2AA198), codeFond: .dyn(0xEEE8D5, 0x073642),
                citation: .dyn(0x859900, 0x859900), commentaire: .dyn(0x93A1A1, 0x586E75),
                mono: true, titresGrands: false)
        }
    }
}

/// Le jour ou la nuit de l'éditeur (Patrick, 9/12/2026 : « Pour l'éditeur on doit pouvoir choisir
/// le mode nuit »). Chaque thème a déjà ses couleurs sombres, et l'aperçu suit `prefers-color-scheme`.
/// Seul l'éditeur change, pas le reste de l'app. Depuis la 1.7, le texte et l'aperçu ont chacun le
/// leur (Patrick, 8/12/2026 : « On doit pouvoir choisir le mode jour / nuit indépendamment pour
/// chaque partie : éditeur / document ») ; l'aperçu part du réglage d'avant, commun aux deux.
enum ApparenceEditeur: String, CaseIterable, Identifiable {
    case appareil, jour, nuit

    var id: String { rawValue }
    static let cle = "okia.apparenceEditeur"
    static let cleApercu = "okia.apparenceApercu"

    var nom: String {
        switch self {
        case .appareil: return tr("Comme l’appareil")
        case .jour:     return tr("Jour")
        case .nuit:     return tr("Nuit")
        }
    }

    var symbole: String {
        switch self {
        case .appareil: return "circle.lefthalf.filled"
        case .jour:     return "sun.max"
        case .nuit:     return "moon"
        }
    }

    var schema: ColorScheme? {
        switch self {
        case .appareil: return nil
        case .jour:     return .light
        case .nuit:     return .dark
        }
    }
}

/// Les couleurs d'un thème du texte. `gras` et `italique` à nil : la couleur du texte.
struct PaletteEditeur {
    let fond: UIColor
    let texte: UIColor
    let titre: UIColor
    /// Les `#` des titres et les puces des listes.
    let marque: UIColor
    let gras: UIColor?
    let italique: UIColor?
    let lien: UIColor
    /// L'adresse d'un lien, les références, les séparateurs.
    let adresse: UIColor
    let code: UIColor
    let codeFond: UIColor
    let citation: UIColor
    /// Les commentaires : notes de l'orateur et marques de l'app.
    let commentaire: UIColor
    /// Tout le texte en chasse fixe, comme dans un éditeur de code.
    let mono: Bool
    /// Les titres plus grands que le texte ; sinon seulement en gras.
    let titresGrands: Bool
}

extension UIColor {
    /// Une couleur claire et sa variante sombre.
    static func dyn(_ clair: UInt32, _ sombre: UInt32) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: sombre) : UIColor(hex: clair) }
    }

    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
