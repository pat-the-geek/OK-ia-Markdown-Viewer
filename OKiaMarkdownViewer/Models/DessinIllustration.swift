import Foundation

// 1.7 — L'illustration d'un document (Patrick, 13/12/2026 : « insérer une illustration svg générée
// par le LLM intégré : en haut du document pour tout le texte ou avant ou après le texte
// sélectionné »).
//
// Sur l'appareil, le modèle choisit une scène, une palette et une légende ; le dessin, lui, est
// fait ici, par le code : le modèle de l'appareil écrit des SVG pauvres ou cassés (vu avec Siri le
// 2/11/2026), une scène dessinée par le code s'affiche toujours. Même graine, même dessin ; « Une
// autre proposition » change la graine.
//
// Sans dépendance (ni `tr`, ni UIKit) : se teste hors de l'app.

enum DessinIllustration {
    enum Scene: String, CaseIterable, Sendable {
        case paysage, montagnes, ville, vagues, reseau, croissance, cosmos, idees
    }

    enum Palette: String, CaseIterable, Sendable {
        case aube, ocean, foret, nuit, papier, ardoise

        /// Ciel haut, ciel bas, accent (soleil), clair, moyen, sombre.
        var couleurs: [String] {
            switch self {
            case .aube: ["#FFD6A5", "#FFB4A2", "#FFF1C1", "#F4845F", "#C8553D", "#6D2E46"]
            case .ocean: ["#A9D6F5", "#E8F4FD", "#FFD166", "#48CAE4", "#0096C7", "#023E8A"]
            case .foret: ["#CDEBD3", "#F1FAEE", "#FFE08A", "#74C69D", "#40916C", "#1B4332"]
            case .nuit: ["#0B1D3A", "#3A2E6E", "#F9E7A1", "#7B6FE0", "#4A2FB0", "#140C30"]
            case .papier: ["#FFE3C2", "#FFF4E6", "#F28C28", "#F6B26B", "#D9822B", "#7A3E10"]
            case .ardoise: ["#D5DEE7", "#F7F9FB", "#F5A623", "#9AA9B8", "#5C7080", "#22303C"]
            }
        }
    }

    static let largeur = 1200, hauteur = 600

    /// La légende sans le modèle : le premier titre `#` du texte, sinon sa première ligne, coupée à
    /// un mot près au-delà de 60 caractères (« … »).
    static func legendeParDefaut(_ t: String) -> String {
        let lignes = t.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        return lignes.first { $0.hasPrefix("#") }.map { $0.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces) }
            ?? lignes.first { !$0.isEmpty }.map { l -> String in
                guard l.count > 60 else { return l }
                let debut = l.prefix(60)
                return (debut.lastIndex(of: " ").map { String(debut[..<$0]) } ?? String(debut)) + "…"
            } ?? ""
    }

    /// Sans réponse du modèle : la scène et la palette d'après les mots du texte (français,
    /// anglais, allemand, italien, espagnol), sinon des idées sur papier.
    static func choixParMots(_ texte: String) -> (Scene, Palette) {
        let t = texte.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let mots: [(Scene, Palette, [String])] = [
            (.montagnes, .ocean, ["montagne", "sommet", "alpin", "glacier", "mountain", "summit", "berg", "gipfel", "montagna", "montana", "randonn", "hiking"]),
            (.vagues, .ocean, ["mer ", "ocean", "plage", "vague", "bateau", "voyage", "sea ", "beach", "wave", "travel", "meer", "reise", "mare", "viaggio", "playa", "viaje"]),
            (.croissance, .ardoise, ["croissance", "chiffre", "economi", "financ", "budget", "vente", "march", "growth", "revenue", "sales", "wachstum", "umsatz", "crescita", "crecimiento", "statisti", "%"]),
            (.reseau, .papier, ["reseau", "internet", "donnee", "logiciel", "numerique", "intelligence artificielle", "network", "data", "software", "digital", "netzwerk", "daten", "rete", "red ", "mcp", "api"]),
            (.cosmos, .nuit, ["espace", "planete", "etoile", "univers", "science", "recherche", "space", "planet", "star", "universe", "research", "weltraum", "forschung", "spazio", "espacio"]),
            (.ville, .ardoise, ["ville", "urbain", "entreprise", "societe", "politique", "city", "urban", "company", "business", "stadt", "firma", "citta", "ciudad", "empresa"]),
            (.paysage, .foret, ["nature", "foret", "jardin", "campagne", "arbre", "climat", "forest", "garden", "tree", "climate", "natur", "wald", "garten", "natura", "bosco", "naturaleza"]),
        ]
        var meilleur: (Scene, Palette, Int) = (.idees, .papier, 0)
        for (scene, palette, liste) in mots {
            let n = liste.reduce(0) { $0 + t.components(separatedBy: $1).count - 1 }
            if n > meilleur.2 { meilleur = (scene, palette, n) }
        }
        return (meilleur.0, meilleur.1)
    }

    /// Le SVG de la scène, 1200 × 600.
    static func svg(_ scene: Scene, _ palette: Palette, graine: UInt64) -> String {
        var g = Graine(graine)
        let c = palette.couleurs
        let corps: String
        switch scene {
        case .paysage: corps = paysage(c, &g)
        case .montagnes: corps = montagnes(c, &g)
        case .ville: corps = ville(c, &g)
        case .vagues: corps = vagues(c, &g)
        case .reseau: corps = reseau(c, &g)
        case .croissance: corps = croissance(c, &g)
        case .cosmos: corps = cosmos(c, &g)
        case .idees: corps = idees(c, &g)
        }
        return #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1200 600" width="1200" height="600">"#
            + corps + "</svg>"
    }

    // MARK: Les scènes

    private static func ciel(_ c: [String], haut: String? = nil, bas: String? = nil) -> String {
        """
        <defs><linearGradient id="ciel" x1="0" y1="0" x2="0" y2="1">\
        <stop offset="0" stop-color="\(haut ?? c[0])"/><stop offset="1" stop-color="\(bas ?? c[1])"/>\
        </linearGradient></defs><rect width="1200" height="600" fill="url(#ciel)"/>
        """
    }

    private static func soleil(_ c: [String], _ g: inout Graine, y: ClosedRange<Double> = 120...200) -> String {
        let x = g.entre(220, 980), yy = g.entre(y), r = g.entre(60, 95)
        return "<circle cx=\"\(n(x))\" cy=\"\(n(yy))\" r=\"\(n(r * 1.9))\" fill=\"\(c[2])\" opacity=\"0.25\"/>"
            + "<circle cx=\"\(n(x))\" cy=\"\(n(yy))\" r=\"\(n(r))\" fill=\"\(c[2])\"/>"
    }

    /// Une ligne ondulée de gauche à droite, fermée par le bas : des points au hasard, reliés en
    /// courbe douce (Catmull-Rom), qui débordent des deux bords pour que la ligne y reste lisse.
    private static func colline(base: Double, amplitude: Double, pas: Double, couleur: String, _ g: inout Graine, opacite: Double = 1) -> String {
        var p: [(Double, Double)] = []
        var x = -pas
        while x <= 1200 + pas * 2 {
            p.append((x, base + g.entre(-amplitude, amplitude)))
            x += pas
        }
        var d = "M\(n(p[0].0)) 600 L\(n(p[0].0)) \(n(p[0].1))"
        for i in 0..<(p.count - 1) {
            let p0 = p[max(0, i - 1)], p1 = p[i], p2 = p[i + 1], p3 = p[min(p.count - 1, i + 2)]
            let c1 = (p1.0 + (p2.0 - p0.0) / 6, p1.1 + (p2.1 - p0.1) / 6)
            let c2 = (p2.0 - (p3.0 - p1.0) / 6, p2.1 - (p3.1 - p1.1) / 6)
            d += " C\(n(c1.0)) \(n(c1.1)) \(n(c2.0)) \(n(c2.1)) \(n(p2.0)) \(n(p2.1))"
        }
        return "<path d=\"\(d) L\(n(p[p.count - 1].0)) 600 Z\" fill=\"\(couleur)\" opacity=\"\(n(opacite, 2))\"/>"
    }

    private static func paysage(_ c: [String], _ g: inout Graine) -> String {
        ciel(c) + soleil(c, &g)
            + colline(base: 370, amplitude: 55, pas: g.entre(260, 360), couleur: c[3], &g)
            + colline(base: 450, amplitude: 45, pas: g.entre(220, 320), couleur: c[4], &g)
            + colline(base: 530, amplitude: 28, pas: g.entre(300, 420), couleur: c[5], &g)
    }

    private static func montagnes(_ c: [String], _ g: inout Graine) -> String {
        var s = ciel(c) + soleil(c, &g, y: 100...170)
        func chaine(_ base: Double, _ hMin: Double, _ hMax: Double, _ couleur: String, neige: Bool, _ g: inout Graine) -> String {
            var x = g.entre(-150, -40), t = ""
            while x < 1200 {
                let l = g.entre(220, 360), h = g.entre(hMin, hMax), sommet = x + l / 2 + g.entre(-30, 30)
                t += "<polygon points=\"\(n(x)),\(n(base)) \(n(sommet)),\(n(base - h)) \(n(x + l)),\(n(base))\" fill=\"\(couleur)\"/>"
                if neige {
                    let f = 0.24
                    let ax = sommet - (sommet - x) * f, bx = sommet + (x + l - sommet) * f, y = base - h * (1 - f)
                    t += "<polygon points=\"\(n(ax)),\(n(y)) \(n(sommet)),\(n(base - h)) \(n(bx)),\(n(y)) \(n(sommet + 8)),\(n(y + 14)) \(n(sommet - 10)),\(n(y + 6))\" fill=\"#FFFFFF\" opacity=\"0.92\"/>"
                }
                x += l * g.entre(0.55, 0.8)
            }
            return t
        }
        s += chaine(470, 170, 260, c[3], neige: false, &g)
        s += chaine(540, 200, 320, c[4], neige: true, &g)
        s += "<rect y=\"530\" width=\"1200\" height=\"70\" fill=\"\(c[5])\"/>"
        return s
    }

    private static func ville(_ c: [String], _ g: inout Graine) -> String {
        var s = ciel(c) + soleil(c, &g, y: 110...170)
        var x = -20.0
        while x < 1200 {
            let l = g.entre(60, 120), h = g.entre(170, 320)
            s += "<rect x=\"\(n(x))\" y=\"\(n(560 - h))\" width=\"\(n(l))\" height=\"\(n(h + 40))\" fill=\"\(c[3])\"/>"
            x += l + g.entre(4, 16)
        }
        x = -30
        while x < 1200 {
            let l = g.entre(70, 140), h = g.entre(110, 260), haut = 600 - h
            s += "<rect x=\"\(n(x))\" y=\"\(n(haut))\" width=\"\(n(l))\" height=\"\(n(h))\" fill=\"\(c[5])\"/>"
            var fy = haut + 18
            while fy < 580 {
                var fx = x + 12
                while fx + 14 < x + l - 8 {
                    if g.entre(0, 1) < 0.45 {
                        s += "<rect x=\"\(n(fx))\" y=\"\(n(fy))\" width=\"14\" height=\"18\" fill=\"\(c[2])\" opacity=\"0.85\"/>"
                    }
                    fx += 26
                }
                fy += 32
            }
            x += l + g.entre(6, 20)
        }
        return s
    }

    private static func vagues(_ c: [String], _ g: inout Graine) -> String {
        var s = ciel(c) + soleil(c, &g, y: 190...260)
        let couches: [(Double, String, Double)] = [(330, c[3], 0.7), (390, c[3], 1), (450, c[4], 0.9), (520, c[5], 1)]
        for (base, couleur, op) in couches {
            let a = g.entre(14, 26), l = g.entre(160, 260)
            var x = -g.entre(0, l)
            var d = "M\(n(x)) 600 L\(n(x)) \(n(base))"
            while x < 1200 {
                d += " q\(n(l / 4)) \(n(-a)) \(n(l / 2)) 0 t\(n(l / 2)) 0"
                x += l
            }
            s += "<path d=\"\(d) L\(n(x)) 600 Z\" fill=\"\(couleur)\" opacity=\"\(n(op, 2))\"/>"
        }
        return s
    }

    private static func reseau(_ c: [String], _ g: inout Graine) -> String {
        var s = ciel(c, haut: c[1], bas: c[0])
        var points: [(Double, Double, Double)] = []
        var essais = 0
        while points.count < 16 && essais < 400 {
            essais += 1
            let p = (g.entre(80, 1120), g.entre(70, 530), g.entre(10, 26))
            if points.allSatisfy({ hypot($0.0 - p.0, $0.1 - p.1) > 120 }) { points.append(p) }
        }
        for (i, a) in points.enumerated() {
            for b in points[(i + 1)...] where hypot(a.0 - b.0, a.1 - b.1) < 330 {
                s += "<line x1=\"\(n(a.0))\" y1=\"\(n(a.1))\" x2=\"\(n(b.0))\" y2=\"\(n(b.1))\" stroke=\"\(c[4])\" stroke-width=\"3\" opacity=\"0.45\"/>"
            }
        }
        for (i, p) in points.enumerated() {
            let couleur = [c[2], c[4], c[5], c[3]][i % 4]
            s += "<circle cx=\"\(n(p.0))\" cy=\"\(n(p.1))\" r=\"\(n(p.2 * 1.8))\" fill=\"\(couleur)\" opacity=\"0.18\"/>"
            s += "<circle cx=\"\(n(p.0))\" cy=\"\(n(p.1))\" r=\"\(n(p.2))\" fill=\"\(couleur)\" stroke=\"#FFFFFF\" stroke-width=\"4\"/>"
        }
        return s
    }

    private static func croissance(_ c: [String], _ g: inout Graine) -> String {
        var s = ciel(c, haut: c[1], bas: c[0])
        for y in stride(from: 120, through: 480, by: 90) {
            s += "<line x1=\"90\" y1=\"\(y)\" x2=\"1110\" y2=\"\(y)\" stroke=\"\(c[5])\" stroke-width=\"2\" opacity=\"0.12\"/>"
        }
        let nb = 7, pas = 1000.0 / Double(nb)
        var hauteur = g.entre(70, 110)
        var sommets: [(Double, Double)] = []
        for i in 0..<nb {
            let x = 110 + Double(i) * pas, l = pas * 0.58
            let y = 520 - hauteur
            s += "<rect x=\"\(n(x))\" y=\"\(n(y))\" width=\"\(n(l))\" height=\"\(n(hauteur))\" rx=\"10\" fill=\"\(i % 2 == 0 ? c[3] : c[4])\"/>"
            sommets.append((x + l / 2, y - 30))
            hauteur = min(420, hauteur + g.entre(25, 70))
        }
        s += "<line x1=\"80\" y1=\"520\" x2=\"1120\" y2=\"520\" stroke=\"\(c[5])\" stroke-width=\"4\"/>"
        let ligne = sommets.map { "\(n($0.0)),\(n($0.1))" }.joined(separator: " ")
        s += "<polyline points=\"\(ligne)\" fill=\"none\" stroke=\"\(c[5])\" stroke-width=\"6\" stroke-linejoin=\"round\" stroke-linecap=\"round\"/>"
        for p in sommets {
            s += "<circle cx=\"\(n(p.0))\" cy=\"\(n(p.1))\" r=\"10\" fill=\"\(c[2])\" stroke=\"\(c[5])\" stroke-width=\"4\"/>"
        }
        if let a = sommets.last, sommets.count > 1 {
            let b = sommets[sommets.count - 2]
            let angle = atan2(a.1 - b.1, a.0 - b.0) * 180 / .pi
            s += "<polygon points=\"0,-16 30,0 0,16\" fill=\"\(c[5])\" transform=\"translate(\(n(a.0 + 14)) \(n(a.1 - 6))) rotate(\(n(angle, 1)))\"/>"
        }
        return s
    }

    private static func cosmos(_ c: [String], _ g: inout Graine) -> String {
        var s = ciel(c, haut: "#0A0E24", bas: c[5])
        for _ in 0..<90 {
            s += "<circle cx=\"\(n(g.entre(0, 1200)))\" cy=\"\(n(g.entre(0, 600)))\" r=\"\(n(g.entre(0.8, 2.6), 1))\" fill=\"#FFFFFF\" opacity=\"\(n(g.entre(0.35, 1), 2))\"/>"
        }
        let x = g.entre(380, 820), y = g.entre(260, 340), r = g.entre(120, 160)
        s += """
        <defs><radialGradient id="planete" cx="0.35" cy="0.35" r="0.75">\
        <stop offset="0" stop-color="\(c[3])"/><stop offset="1" stop-color="\(c[4])"/></radialGradient></defs>
        """
        s += "<ellipse cx=\"\(n(x))\" cy=\"\(n(y))\" rx=\"\(n(r * 1.9))\" ry=\"\(n(r * 0.45))\" fill=\"none\" stroke=\"\(c[2])\" stroke-width=\"10\" opacity=\"0.55\" transform=\"rotate(-14 \(n(x)) \(n(y)))\"/>"
        s += "<circle cx=\"\(n(x))\" cy=\"\(n(y))\" r=\"\(n(r))\" fill=\"url(#planete)\"/>"
        // L'avant de l'anneau passe devant la planète.
        s += "<path d=\"M\(n(x - r * 1.9)) \(n(y)) A\(n(r * 1.9)) \(n(r * 0.45)) 0 0 0 \(n(x + r * 1.9)) \(n(y))\" fill=\"none\" stroke=\"\(c[2])\" stroke-width=\"10\" opacity=\"0.85\" transform=\"rotate(-14 \(n(x)) \(n(y)))\"/>"
        let lx = x + r * g.entre(2.1, 2.6) * (g.entre(0, 1) < 0.5 ? -1 : 1)
        s += "<circle cx=\"\(n(min(1140, max(60, lx))))\" cy=\"\(n(g.entre(90, 180)))\" r=\"\(n(g.entre(22, 36)))\" fill=\"\(c[2])\"/>"
        return s
    }

    private static func idees(_ c: [String], _ g: inout Graine) -> String {
        var s = ciel(c, haut: c[1], bas: c[0])
        let cx = g.entre(520, 680), cy = 300.0, r = g.entre(130, 160)
        let centres = [(cx - r * 0.62, cy - r * 0.36), (cx + r * 0.62, cy - r * 0.36), (cx, cy + r * 0.66)]
        for (i, p) in centres.enumerated() {
            s += "<circle cx=\"\(n(p.0))\" cy=\"\(n(p.1))\" r=\"\(n(r))\" fill=\"\([c[3], c[4], c[2]][i])\" opacity=\"0.72\"/>"
        }
        for _ in 0..<16 {
            var x = g.entre(40, 1160)
            if abs(x - cx) < 320 { x = x < cx ? x - 300 : x + 300 }
            guard x > 30 && x < 1170 else { continue }
            let y = g.entre(60, 540), t = g.entre(10, 26)
            let couleur = [c[2], c[3], c[4], c[5]][Int(g.entre(0, 3.99))]
            switch Int(g.entre(0, 2.99)) {
            case 0: s += "<circle cx=\"\(n(x))\" cy=\"\(n(y))\" r=\"\(n(t))\" fill=\"\(couleur)\"/>"
            case 1: s += "<rect x=\"\(n(x - t))\" y=\"\(n(y - t))\" width=\"\(n(t * 2))\" height=\"\(n(t * 2))\" rx=\"\(n(t / 3))\" fill=\"\(couleur)\" transform=\"rotate(\(n(g.entre(0, 45))) \(n(x)) \(n(y)))\"/>"
            default: s += "<polygon points=\"\(n(x)),\(n(y - t)) \(n(x + t)),\(n(y + t)) \(n(x - t)),\(n(y + t))\" fill=\"\(couleur)\"/>"
            }
        }
        return s
    }

    // MARK: Outils

    private static func n(_ v: Double, _ decimales: Int = 0) -> String {
        decimales == 0 ? String(Int(v.rounded())) : String(format: "%.\(decimales)f", v)
    }

    /// SplitMix64 : un hasard reproductible.
    struct Graine {
        private var etat: UInt64
        init(_ graine: UInt64) { etat = graine &+ 0x9E37_79B9_7F4A_7C15 }
        mutating func suivant() -> UInt64 {
            etat &+= 0x9E37_79B9_7F4A_7C15
            var z = etat
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        mutating func entre(_ a: Double, _ b: Double) -> Double {
            a + Double(suivant() >> 11) / Double(1 << 53) * (b - a)
        }
        mutating func entre(_ r: ClosedRange<Double>) -> Double { entre(r.lowerBound, r.upperBound) }
    }
}
