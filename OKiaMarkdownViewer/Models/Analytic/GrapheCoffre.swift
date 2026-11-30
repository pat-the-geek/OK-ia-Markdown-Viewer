import Foundation

/// 1.6 — Le graphe du coffre (TACHES-1.6.md, « Dix fonctions de plus », point 2 ; option Analytic) :
/// les entités les plus présentes, reliées par leurs documents communs — les « Souvent avec » de
/// chaque fiche, vus d'un coup. L'épaisseur d'un lien dit combien de documents elles partagent.
///
/// Pour un graphe qui se lise (Patrick, 30/11/2026 : « Il faut un système d'auto placement des
/// entités pour avoir un diagramme agréable à lire ») :
/// - **Peu de liens, les bons** : chaque nom garde ses trois liens les plus *significatifs* — leur
///   affinité (documents communs rapportés à la présence de chacun), pas leur nombre brut : sinon
///   « États-Unis », cité partout, se reliait à tout et nouait la pelote.
/// - **Les grappes** : les noms liés entre eux forment des groupes (propagation d'étiquettes) ;
///   chacune se dispose seule (Fruchterman-Reingold), puis elles se rangent dans le cadre.
/// - **À la même échelle sur les deux axes**, en points : rien ne s'étire.
/// - **Sans chevauchement** : chaque nœud occupe sa photo et son nom ; une dernière passe écarte
///   ceux qui se recouvrent.
/// Calculée hors du fil principal, toujours la même pour les mêmes entités.
struct GrapheCoffre: Sendable {

    /// Ce qu'il faut d'une entité pour la placer.
    struct Entree: Sendable {
        let id: String
        let nom: String
        let documents: Set<String>
    }

    struct Noeud: Identifiable, Sendable {
        let id: String
        /// Le nombre de documents de l'entité : la taille du nœud.
        let poids: Int
        /// Position en points, au zoom 1 (le cadre donné à `construire`).
        var x: Double
        var y: Double
        let diametre: Double
        /// La largeur estimée de son nom, en points.
        let largeurNom: Double
        /// Sa grappe.
        let groupe: Int
    }

    struct Lien: Sendable, Hashable {
        let a: Int
        let b: Int
        let communs: Int
    }

    var noeuds: [Noeud]
    var liens: [Lien]
    /// Les entités qui ne partagent aucun document avec les autres : laissées hors du graphe.
    var isolees = 0

    /// La taille d'un nœud, la même partout (le graphe et sa vue).
    static func diametre(poids: Int, maxPoids: Int) -> Double {
        22 + 34 * sqrt(Double(poids) / Double(max(maxPoids, 1)))
    }

    /// La largeur d'un nom en `caption2` moyen, estimée.
    static func largeurNom(_ nom: String) -> Double { min(Double(nom.count) * 6.4 + 10, 170) }

    /// Le graphe de ces entités (les plus présentes d'abord), placé dans un cadre de cette taille.
    static func construire(_ entrees: [Entree], largeur: Double, hauteur: Double,
                           voisins: Int = 3, iterations: Int = 450) -> GrapheCoffre {
        let n = entrees.count
        guard n > 0, largeur > 50, hauteur > 50 else { return GrapheCoffre(noeuds: [], liens: [], isolees: 0) }

        // Les documents communs, et l'affinité (cosinus) de chaque paire.
        var communs = [[Int]](repeating: [Int](repeating: 0, count: n), count: n)
        var affinite = [[Double]](repeating: [Double](repeating: 0, count: n), count: n)
        for i in 0..<n {
            for j in (i + 1)..<max(i + 1, n) {
                let c = entrees[i].documents.intersection(entrees[j].documents).count
                guard c > 0 else { continue }
                let a = Double(c) / sqrt(Double(entrees[i].documents.count * entrees[j].documents.count))
                communs[i][j] = c; communs[j][i] = c
                affinite[i][j] = a; affinite[j][i] = a
            }
        }
        // Chaque nœud garde ses `voisins` liens les plus significatifs.
        var gardes = Set<Lien>()
        for i in 0..<n {
            let meilleurs = (0..<n).filter { $0 != i && communs[i][$0] > 0 }
                .sorted { (affinite[i][$0], communs[i][$0], -$0) > (affinite[i][$1], communs[i][$1], -$1) }
                .prefix(voisins)
            for j in meilleurs { gardes.insert(Lien(a: min(i, j), b: max(i, j), communs: communs[i][j])) }
        }
        let reliees = Array(Set(gardes.flatMap { [$0.a, $0.b] })).sorted()
        let isolees = n - reliees.count
        guard !reliees.isEmpty else { return GrapheCoffre(noeuds: [], liens: [], isolees: isolees) }
        var rang: [Int: Int] = [:]
        for (k, i) in reliees.enumerated() { rang[i] = k }
        var liens: [Lien] = []
        var poidsLien: [Lien: Double] = [:]
        for l in gardes {
            guard let a = rang[l.a], let b = rang[l.b] else { continue }
            let nouveau = Lien(a: a, b: b, communs: l.communs)
            liens.append(nouveau)
            poidsLien[nouveau] = affinite[l.a][l.b]
        }
        liens.sort { ($0.a, $0.b) < ($1.a, $1.b) }
        return disposer(reliees.map { entrees[$0] }, liens: liens, affinites: poidsLien,
                        isolees: isolees, largeur: largeur, hauteur: hauteur, iterations: iterations)
    }

    // MARK: - Les grappes

    /// Propagation d'étiquettes, dans un ordre fixe : chaque nœud prend l'étiquette la plus forte
    /// parmi ses voisins, jusqu'à ce que rien ne bouge.
    private static func grappes(_ n: Int, liens: [Lien], affinites: [Lien: Double]) -> [Int] {
        var voisins = [[(Int, Double)]](repeating: [], count: n)
        for l in liens {
            let w = affinites[l] ?? 0.1
            voisins[l.a].append((l.b, w)); voisins[l.b].append((l.a, w))
        }
        var etiquette = Array(0..<n)
        for _ in 0..<30 {
            var change = false
            for i in 0..<n {
                var score: [Int: Double] = [:]
                for (j, w) in voisins[i] { score[etiquette[j], default: 0] += w }
                let actuelle = score[etiquette[i]] ?? 0
                var meilleure = etiquette[i], meilleurScore = actuelle
                for (e, s) in score where s > meilleurScore || (s == meilleurScore && e < meilleure && s > actuelle) {
                    meilleure = e; meilleurScore = s
                }
                if meilleure != etiquette[i] { etiquette[i] = meilleure; change = true }
            }
            if !change { break }
        }
        // Une grappe plus liée à une autre qu'à elle-même (ou petite et liée ailleurs) la rejoint :
        // sinon de longs traits traversaient le graphe d'une grappe à l'autre.
        for _ in 0..<n {
            var interne: [Int: Double] = [:], taille: [Int: Int] = [:]
            var croise: [Int: [Int: Double]] = [:]
            for e in etiquette { taille[e, default: 0] += 1 }
            for l in liens {
                let w = affinites[l] ?? 0.1
                let a = etiquette[l.a], b = etiquette[l.b]
                if a == b { interne[a, default: 0] += w } else {
                    croise[a, default: [:]][b, default: 0] += w
                    croise[b, default: [:]][a, default: 0] += w
                }
            }
            let candidates = croise.compactMap { (e, autres) -> (Int, Int, Double)? in
                guard let (cible, w) = autres.max(by: { ($0.value, -$0.key) < ($1.value, -$1.key) }) else { return nil }
                let petite = (taille[e] ?? 0) <= 3
                return w >= (interne[e] ?? 0) * (petite ? 0.25 : 0.8) ? (e, cible, w) : nil
            }
            // La plus petite d'abord, une par tour.
            guard let (e, cible, _) = candidates.min(by: {
                ((taille[$0.0] ?? 0), $0.0) < ((taille[$1.0] ?? 0), $1.0)
            }) else { break }
            for i in 0..<n where etiquette[i] == e { etiquette[i] = cible }
        }
        // Renumérotées 0, 1, 2… des plus grandes aux plus petites.
        var tailles: [Int: Int] = [:]
        for e in etiquette { tailles[e, default: 0] += 1 }
        let ordre = tailles.sorted { ($0.value, -$0.key) > ($1.value, -$1.key) }.map(\.key)
        var numero: [Int: Int] = [:]
        for (k, e) in ordre.enumerated() { numero[e] = k }
        return etiquette.map { numero[$0] ?? 0 }
    }

    // MARK: - La disposition

    /// Ce qu'occupe un nœud autour de son centre : sa photo, et son nom en dessous.
    private struct Emprise { let demiLargeur: Double; let haut: Double; let bas: Double }

    /// En deux temps : chaque grappe se dispose seule, à sa taille naturelle (des liens d'environ
    /// une photo et un nom de long) ; puis les grappes, comme des blocs, se rangent en rangées dans
    /// le cadre, les plus grandes d'abord, à la même échelle sur les deux axes. Étirer le tout pour
    /// remplir le cadre poussait les grappes dans les coins et les écrasait en lignes.
    private static func disposer(_ entrees: [Entree], liens: [Lien], affinites: [Lien: Double], isolees: Int,
                                 largeur: Double, hauteur: Double, iterations: Int) -> GrapheCoffre {
        let n = entrees.count
        let maxPoids = entrees.map(\.documents.count).max() ?? 1
        let diam = entrees.map { diametre(poids: $0.documents.count, maxPoids: maxPoids) }
        let lnom = entrees.map { largeurNom($0.nom) }
        let emprise = (0..<n).map { Emprise(demiLargeur: max(diam[$0], lnom[$0]) / 2 + 6,
                                            haut: diam[$0] / 2 + 4, bas: diam[$0] / 2 + 22) }
        let groupe = grappes(n, liens: liens, affinites: affinites)
        let nbGroupes = (groupe.max() ?? 0) + 1
        var membres = [[Int]](repeating: [], count: nbGroupes)
        for i in 0..<n { membres[groupe[i]].append(i) }
        let maxAff = affinites.values.max() ?? 1

        var px = [Double](repeating: 0, count: n), py = [Double](repeating: 0, count: n)

        // 1. Chaque grappe, autour de (0, 0).
        struct Bloc { let g: Int; let minX: Double; let minY: Double; let largeur: Double; let hauteur: Double }
        var blocs: [Bloc] = []
        for g in 0..<nbGroupes {
            let m = membres[g]
            let interieurs = liens.filter { groupe[$0.a] == g && groupe[$0.b] == g }
            placerGrappe(m, liens: interieurs, affinites: affinites, maxAff: maxAff,
                         diam: diam, emprise: emprise, px: &px, py: &py, iterations: iterations)
            let minX = m.map { px[$0] - emprise[$0].demiLargeur }.min() ?? 0
            let maxX = m.map { px[$0] + emprise[$0].demiLargeur }.max() ?? 0
            let minY = m.map { py[$0] - emprise[$0].haut }.min() ?? 0
            let maxY = m.map { py[$0] + emprise[$0].bas }.max() ?? 0
            blocs.append(Bloc(g: g, minX: minX, minY: minY, largeur: maxX - minX, hauteur: maxY - minY))
        }

        // 2. Les blocs en rangées : la largeur de rangée qui laisse la plus grande échelle.
        let marge = 12.0, ecart = 34.0
        let w = max(largeur - 2 * marge, 40), h = max(hauteur - 2 * marge, 40)
        let ordre = blocs.sorted { ($0.hauteur * $0.largeur, -$0.g) > ($1.hauteur * $1.largeur, -$1.g) }
        func ranger(_ limite: Double) -> (rangees: [[Bloc]], largeur: Double, hauteur: Double) {
            var rangees: [[Bloc]] = [[]]
            var x = 0.0
            for b in ordre {
                if !rangees[rangees.count - 1].isEmpty, x + b.largeur > limite + 0.5 {
                    rangees.append([]); x = 0
                }
                rangees[rangees.count - 1].append(b)
                x += b.largeur + ecart
            }
            let largeurs = rangees.map { r in r.map(\.largeur).reduce(0, +) + ecart * Double(max(r.count - 1, 0)) }
            let hauteurs = rangees.map { r in r.map(\.hauteur).max() ?? 0 }
            return (rangees, largeurs.max() ?? 0,
                    hauteurs.reduce(0, +) + ecart * Double(max(rangees.count - 1, 0)))
        }
        let plusLarge = ordre.map(\.largeur).max() ?? 1
        let total = ordre.map(\.largeur).reduce(0, +) + ecart * Double(max(ordre.count - 1, 0))
        var meilleur = ranger(total)
        var echelle = min(w / max(meilleur.largeur, 1), h / max(meilleur.hauteur, 1))
        for k in 0...40 {
            let essai = ranger(plusLarge + (total - plusLarge) * Double(k) / 40)
            let e = min(w / max(essai.largeur, 1), h / max(essai.hauteur, 1))
            if e > echelle + 1e-6 { meilleur = essai; echelle = e }
        }
        // Plus petit que le cadre : on écarte un peu, sans tout étirer.
        echelle = min(echelle, 1.35)

        // Chaque rangée centrée, chaque bloc centré dans sa rangée ; les centres des nœuds mis à
        // l'échelle (pas leur taille), le tout centré dans le cadre.
        var y = 0.0
        for r in meilleur.rangees {
            let hr = r.map(\.hauteur).max() ?? 0
            let lr = r.map(\.largeur).reduce(0, +) + ecart * Double(max(r.count - 1, 0))
            var x = (meilleur.largeur - lr) / 2
            for b in r {
                let ox = x - b.minX, oy = y + (hr - b.hauteur) / 2 - b.minY
                for i in membres[b.g] { px[i] += ox; py[i] += oy }
                x += b.largeur + ecart
            }
            y += hr + ecart
        }
        let dxCadre = marge + (w - meilleur.largeur * echelle) / 2
        let dyCadre = marge + (h - meilleur.hauteur * echelle) / 2
        for i in 0..<n {
            px[i] = px[i] * echelle + dxCadre
            py[i] = py[i] * echelle + dyCadre
        }

        // 3. Serré pour tenir (petit écran, beaucoup de noms) : on réécarte, dans le cadre.
        if echelle < 1 {
            ecarter(Array(0..<n), emprise: emprise, px: &px, py: &py, passes: 80, cadre: (largeur, hauteur))
        }
        for i in 0..<n {
            px[i] = min(max(px[i], emprise[i].demiLargeur), largeur - emprise[i].demiLargeur)
            py[i] = min(max(py[i], emprise[i].haut), hauteur - emprise[i].bas)
        }

        var noeuds: [Noeud] = []
        for i in 0..<n {
            noeuds.append(Noeud(id: entrees[i].id, poids: entrees[i].documents.count, x: px[i], y: py[i],
                                diametre: diam[i], largeurNom: lnom[i], groupe: groupe[i]))
        }
        return GrapheCoffre(noeuds: noeuds, liens: liens, isolees: isolees)
    }

    /// Une grappe seule, sans bord (Fruchterman-Reingold) : des liens d'environ une photo et un nom
    /// de long, les plus présents au cœur, puis plus de chevauchement.
    private static func placerGrappe(_ m: [Int], liens: [Lien], affinites: [Lien: Double], maxAff: Double,
                                     diam: [Double], emprise: [Emprise],
                                     px: inout [Double], py: inout [Double], iterations: Int) {
        guard m.count > 1 else {
            if let i = m.first { px[i] = 0; py[i] = 0 }
            return
        }
        let moyenne = m.map { emprise[$0].demiLargeur * 2 }.reduce(0, +) / Double(m.count)
        let k = 40 + moyenne
        // Départ : une spirale, dans l'ordre de présence.
        for (r, i) in m.enumerated() {
            let rayon = k * 0.55 * sqrt(Double(r))
            let angle = Double(r) * 2.399963
            px[i] = rayon * cos(angle); py[i] = rayon * sin(angle)
        }
        var temperature = k * 1.5
        let refroidissement = temperature / Double(iterations + 1)
        var dx = [Int: Double](), dy = [Int: Double]()
        for _ in 0..<iterations {
            for i in m { dx[i] = 0; dy[i] = 0 }
            for (a, i) in m.enumerated() {
                for j in m[(a + 1)...] {
                    var ex = px[i] - px[j], ey = py[i] - py[j]
                    var d = sqrt(ex * ex + ey * ey)
                    if d < 0.01 { ex = Double(i - j) * 0.1; ey = 0.1; d = 0.15 }
                    let f = k * k / d
                    dx[i]! += ex / d * f; dy[i]! += ey / d * f
                    dx[j]! -= ex / d * f; dy[j]! -= ey / d * f
                }
            }
            for l in liens {
                let ex = px[l.a] - px[l.b], ey = py[l.a] - py[l.b]
                let d = max(sqrt(ex * ex + ey * ey), 0.01)
                let f = d * d / k * (0.5 + (affinites[l] ?? 0) / maxAff)
                dx[l.a]! -= ex / d * f; dy[l.a]! -= ey / d * f
                dx[l.b]! += ex / d * f; dy[l.b]! += ey / d * f
            }
            for i in m {
                // Une gravité douce : une grappe mal reliée reste groupée. Un peu plus forte en
                // hauteur : les grappes s'allongent comme l'écran se lit, en largeur.
                dx[i]! -= px[i] * 0.03
                dy[i]! -= py[i] * 0.05
                let d = max(sqrt(dx[i]! * dx[i]! + dy[i]! * dy[i]!), 1e-9)
                let pas = min(d, temperature)
                px[i] += dx[i]! / d * pas
                py[i] += dy[i]! / d * pas
            }
            temperature = max(temperature - refroidissement, 0.5)
        }
        ecarter(m, emprise: emprise, px: &px, py: &py, passes: 150, cadre: nil)
    }

    /// Écarte les nœuds dont les emprises se recouvrent, le long de l'axe où le recouvrement est le
    /// plus petit ; ramenés dans le cadre après chaque passe, s'il y en a un.
    private static func ecarter(_ m: [Int], emprise: [Emprise], px: inout [Double], py: inout [Double],
                                passes: Int, cadre: (largeur: Double, hauteur: Double)?) {
        for _ in 0..<passes {
            var bouge = false
            for (a, i) in m.enumerated() {
                for j in m[(a + 1)...] {
                    let ox = min(px[i] + emprise[i].demiLargeur, px[j] + emprise[j].demiLargeur)
                        - max(px[i] - emprise[i].demiLargeur, px[j] - emprise[j].demiLargeur)
                    let oy = min(py[i] + emprise[i].bas, py[j] + emprise[j].bas)
                        - max(py[i] - emprise[i].haut, py[j] - emprise[j].haut)
                    guard ox > 0, oy > 0 else { continue }
                    bouge = true
                    if ox < oy {
                        let s: Double = px[i] < px[j] || (px[i] == px[j] && i < j) ? -1 : 1
                        px[i] += s * (ox / 2 + 0.5); px[j] -= s * (ox / 2 + 0.5)
                    } else {
                        let s: Double = py[i] < py[j] || (py[i] == py[j] && i < j) ? -1 : 1
                        py[i] += s * (oy / 2 + 0.5); py[j] -= s * (oy / 2 + 0.5)
                    }
                }
            }
            if let cadre {
                for i in m {
                    px[i] = min(max(px[i], emprise[i].demiLargeur), cadre.largeur - emprise[i].demiLargeur)
                    py[i] = min(max(py[i], emprise[i].haut), cadre.hauteur - emprise[i].bas)
                }
            }
            if !bouge { break }
        }
    }
}
