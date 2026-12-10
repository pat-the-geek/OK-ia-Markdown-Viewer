import Foundation

/// 1.7 (1 bis) — Les mises en page prêtes de l'éditeur de présentations : du Markdown ordinaire,
/// posé comme une diapositive neuve après celle du curseur. Le diaporama (`presentation.js`,
/// `miseEnPage`) les reconnaît à leur forme : un titre seul, un chiffre en titre, une citation
/// seule, et le repère `<!-- okia:colonne -->` entre deux colonnes, invisible ailleurs (un
/// commentaire HTML) — le fichier reste lisible partout.
enum MiseEnPageDiapositive: String, CaseIterable, Identifiable {
    case titreSeul, titreEtListe, deuxColonnes, grandeImage, citation, chiffreCle, carte, diagramme

    var id: String { rawValue }

    /// Le repère des deux colonnes, que `presentation.js` cherche (`COLONNE`).
    static let repereColonne = "<!-- okia:colonne -->"

    var libelle: String {
        switch self {
        case .titreSeul:    return tr("Titre seul")
        case .titreEtListe: return tr("Titre et liste")
        case .deuxColonnes: return tr("Deux colonnes")
        case .grandeImage:  return tr("Grande image")
        case .citation:     return tr("Citation")
        case .chiffreCle:   return tr("Chiffre clé")
        case .carte:        return tr("Carte")
        case .diagramme:    return tr("Diagramme")
        }
    }

    var symbole: String {
        switch self {
        case .titreSeul:    return "textformat.size.larger"
        case .titreEtListe: return "list.bullet.rectangle"
        case .deuxColonnes: return "rectangle.split.2x1"
        case .grandeImage:  return "photo"
        case .citation:     return "quote.opening"
        case .chiffreCle:   return "number"
        case .carte:        return "map"
        case .diagramme:    return "flowchart"
        }
    }

    /// Le Markdown de la diapositive, et ce qu'on sélectionne après l'avoir posée (le texte à
    /// remplacer d'abord) ; nil : le curseur à la fin (la grande image, qu'on choisit ensuite).
    var markdown: (texte: String, aSelectionner: String?) {
        let titre = tr("Titre de la diapositive")
        switch self {
        case .titreSeul:
            return ("# \(titre)\n\n\(tr("Sous-titre"))", titre)
        case .titreEtListe:
            return ("## \(titre)\n\n- \(tr("Premier point"))\n- \(tr("Deuxième point"))\n- \(tr("Troisième point"))", titre)
        case .deuxColonnes:
            return ("## \(titre)\n\n\(tr("Ce qui va à gauche."))\n\n\(Self.repereColonne)\n\n\(tr("Ce qui va à droite."))", titre)
        case .grandeImage:
            return ("## \(titre)\n\n", nil)
        case .citation:
            let phrase = tr("Une phrase qui mérite d’être retenue.")
            return ("> \(phrase)\n>\n> — \(tr("Auteur"))", phrase)
        case .chiffreCle:
            return ("# 42 %\n\n\(tr("Ce que ce chiffre veut dire."))", "42 %")
        case .carte:
            return ("## \(titre)\n\n```leaflet\nid: carte\nlat: 46.8065\nlong: 7.1620\ndefaultZoom: 13\nmarker: default, 46.8065, 7.1620, Fribourg\n```", titre)
        case .diagramme:
            return ("## \(titre)\n\n```mermaid\nflowchart LR\n  A[\(tr("Étape 1"))] --> B[\(tr("Étape 2"))] --> C[\(tr("Étape 3"))]\n```", titre)
        }
    }

    /// 1.7 (1 bis) — La diapositive du curseur dans `texte` (le corps de l'éditeur) : entre les
    /// séparateurs `---` qui l'entourent, hors des blocs de code, sans les lignes vides du bord.
    /// Une diapositive vide rend une plage vide, où son texte s'écrira.
    static func plageDiapositive(dans texte: String, curseur: Int) -> NSRange {
        let ns = texte as NSString
        let c = min(max(0, curseur), ns.length)
        let ligneCurseur = ns.lineRange(for: NSRange(location: c, length: 0))
        var debut = 0, fin = ns.length, dansCode = false
        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: .byLines) { ligne, r, englobe, stop in
            let l = (ligne ?? "").trimmingCharacters(in: .whitespaces)
            if l.hasPrefix("```") || l.hasPrefix("~~~") { dansCode.toggle(); return }
            guard !dansCode, l.range(of: #"^-{3,}$"#, options: .regularExpression) != nil else { return }
            // Le curseur sur un séparateur : la diapositive qui le suit.
            if r.location <= ligneCurseur.location { debut = NSMaxRange(englobe) } else { fin = r.location; stop.pointee = true }
        }
        var r = NSRange(location: debut, length: max(0, fin - debut))
        let blancs = CharacterSet.whitespacesAndNewlines
        while r.length > 0, let u = UnicodeScalar(ns.character(at: r.location)), blancs.contains(u) {
            r.location += 1; r.length -= 1
        }
        while r.length > 0, let u = UnicodeScalar(ns.character(at: NSMaxRange(r) - 1)), blancs.contains(u) {
            r.length -= 1
        }
        return r
    }

    /// Où poser une diapositive neuve dans `texte` (le corps de l'éditeur) : juste avant le
    /// séparateur `---` qui termine la diapositive du curseur — hors d'un bloc de code, comme le
    /// découpe le diaporama — ou à la fin. Rend la place et le texte à y insérer, et le décalage,
    /// dans ce texte, du début de la diapositive neuve.
    static func insertion(_ md: String, dans texte: String, curseur: Int) -> (position: Int, texte: String, debut: Int) {
        let ns = texte as NSString
        let c = min(max(0, curseur), ns.length)
        let ligneCurseur = ns.lineRange(for: NSRange(location: c, length: 0)).location
        var fin = ns.length, trouve = false, dansCode = false
        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: .byLines) { ligne, r, _, stop in
            let l = (ligne ?? "").trimmingCharacters(in: .whitespaces)
            if l.hasPrefix("```") || l.hasPrefix("~~~") { dansCode.toggle(); return }
            guard !dansCode, r.location >= ligneCurseur,
                  l.range(of: #"^-{3,}$"#, options: .regularExpression) != nil else { return }
            fin = r.location
            trouve = true
            stop.pointee = true
        }
        if ns.length == 0 { return (0, md + "\n", 0) }
        let avantFin = ns.substring(to: fin)
        let avant: String
        if avantFin.hasSuffix("\n\n") { avant = "" } else if avantFin.hasSuffix("\n") { avant = "\n" } else { avant = "\n\n" }
        let insere = avant + "---\n\n" + md + (trouve ? "\n\n" : "\n")
        return (fin, insere, fin + (avant as NSString).length + 5)
    }
}
