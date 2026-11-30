import Foundation

/// 1.6 — Le graphe du coffre (TACHES-1.6.md, « Dix fonctions de plus », point 2 ; option Analytic) :
/// les entités les plus présentes, reliées par leurs documents communs — les « Souvent avec » de
/// chaque fiche, vus d'un coup. L'épaisseur d'un lien dit combien de documents elles partagent.
///
/// La disposition est une simulation de forces (Fruchterman-Reingold) : les noms qui partagent
/// beaucoup de documents se rapprochent, les autres s'écartent ; les grappes de sujets se voient
/// sans lien à écrire. Calculée hors du fil principal, toujours la même pour les mêmes entités.
struct GrapheCoffre: Sendable {

    /// Ce qu'il faut d'une entité pour la placer.
    struct Entree: Sendable {
        let id: String
        let documents: Set<String>
    }

    struct Noeud: Identifiable, Sendable {
        let id: String
        /// Le nombre de documents de l'entité : la taille du nœud.
        let poids: Int
        /// Position dans le carré unité.
        var x: Double
        var y: Double
    }

    struct Lien: Sendable, Hashable {
        let a: Int
        let b: Int
        let communs: Int
    }

    var noeuds: [Noeud]
    var liens: [Lien]
    /// Les entités qui ne partagent aucun document avec les autres : laissées hors du graphe (placées,
    /// elles partaient aux bords et tassaient la grappe qui compte au milieu).
    var isolees = 0

    /// Le graphe de ces entités (déjà choisies : les plus présentes). Chaque nœud garde ses
    /// `voisins` liens les plus forts : au-delà, le graphe n'est plus qu'une pelote.
    static func construire(_ entrees: [Entree], voisins: Int = 6, iterations: Int = 400) -> GrapheCoffre {
        let n = entrees.count
        guard n > 0 else { return GrapheCoffre(noeuds: [], liens: [], isolees: 0) }

        // Les documents communs de chaque paire.
        var communs = [[Int]](repeating: [Int](repeating: 0, count: n), count: n)
        for i in 0..<n {
            for j in (i + 1)..<max(i + 1, n) {
                let c = entrees[i].documents.intersection(entrees[j].documents).count
                communs[i][j] = c
                communs[j][i] = c
            }
        }
        var gardes = Set<Lien>()
        for i in 0..<n {
            let meilleurs = (0..<n).filter { $0 != i && communs[i][$0] > 0 }
                .sorted { (communs[i][$0], -$0) > (communs[i][$1], -$1) }
                .prefix(voisins)
            for j in meilleurs { gardes.insert(Lien(a: min(i, j), b: max(i, j), communs: communs[i][j])) }
        }
        // Seules les entités reliées se placent ; les indices des liens suivent.
        let reliees = Array(Set(gardes.flatMap { [$0.a, $0.b] })).sorted()
        let isolees = n - reliees.count
        guard !reliees.isEmpty else { return GrapheCoffre(noeuds: [], liens: [], isolees: isolees) }
        let rang = Dictionary(uniqueKeysWithValues: reliees.enumerated().map { ($1, $0) })
        let liens = gardes.map { Lien(a: rang[$0.a]!, b: rang[$0.b]!, communs: $0.communs) }
            .sorted { ($0.a, $0.b) < ($1.a, $1.b) }
        return disposer(reliees.map { entrees[$0] }, liens: liens, isolees: isolees, iterations: iterations)
    }

    /// La disposition par forces des entités reliées.
    private static func disposer(_ entrees: [Entree], liens: [Lien], isolees: Int, iterations: Int) -> GrapheCoffre {
        let n = entrees.count

        // Départ : une spirale, les plus présents au centre — le même départ donne le même graphe.
        var px = [Double](repeating: 0, count: n), py = [Double](repeating: 0, count: n)
        for i in 0..<n {
            let r = 0.05 + 0.45 * sqrt(Double(i) / Double(max(n, 1)))
            let angle = Double(i) * 2.399963   // l'angle d'or
            px[i] = 0.5 + r * cos(angle)
            py[i] = 0.5 + r * sin(angle)
        }
        let k = sqrt(1.0 / Double(n)) * 0.9
        let maxCommuns = Double(liens.map(\.communs).max() ?? 1)
        var temperature = 0.1
        let refroidissement = temperature / Double(iterations + 1)
        var dx = [Double](repeating: 0, count: n), dy = [Double](repeating: 0, count: n)
        for _ in 0..<iterations {
            for i in 0..<n { dx[i] = 0; dy[i] = 0 }
            // Répulsion entre tous les nœuds.
            for i in 0..<n {
                for j in (i + 1)..<max(i + 1, n) {
                    var ex = px[i] - px[j], ey = py[i] - py[j]
                    var d = sqrt(ex * ex + ey * ey)
                    if d < 1e-6 { ex = 0.001 * Double(i - j); ey = 0.001; d = 0.0015 }
                    let f = k * k / d
                    dx[i] += ex / d * f; dy[i] += ey / d * f
                    dx[j] -= ex / d * f; dy[j] -= ey / d * f
                }
            }
            // Attraction le long des liens, plus forte pour beaucoup de documents communs.
            for l in liens {
                let ex = px[l.a] - px[l.b], ey = py[l.a] - py[l.b]
                let d = max(sqrt(ex * ex + ey * ey), 1e-6)
                let f = d * d / k * (0.5 + Double(l.communs) / maxCommuns)
                dx[l.a] -= ex / d * f; dy[l.a] -= ey / d * f
                dx[l.b] += ex / d * f; dy[l.b] += ey / d * f
            }
            // Une légère gravité vers le centre : les nœuds sans lien ne s'enfuient pas.
            for i in 0..<n {
                dx[i] += (0.5 - px[i]) * 0.05
                dy[i] += (0.5 - py[i]) * 0.05
                let d = max(sqrt(dx[i] * dx[i] + dy[i] * dy[i]), 1e-9)
                let pas = min(d, temperature)
                px[i] += dx[i] / d * pas
                py[i] += dy[i] / d * pas
            }
            temperature = max(temperature - refroidissement, 0.002)
        }

        // Les nœuds trop proches s'écartent : deux photos l'une sur l'autre ne se lisent pas.
        let ecartMin = 0.9 * k
        for _ in 0..<60 {
            var bouge = false
            for i in 0..<n {
                for j in (i + 1)..<max(i + 1, n) {
                    let ex = px[i] - px[j], ey = py[i] - py[j]
                    let d = sqrt(ex * ex + ey * ey)
                    guard d < ecartMin else { continue }
                    let ux = d > 1e-9 ? ex / d : 1, uy = d > 1e-9 ? ey / d : 0
                    let pousse = (ecartMin - d) / 2
                    px[i] += ux * pousse; py[i] += uy * pousse
                    px[j] -= ux * pousse; py[j] -= uy * pousse
                    bouge = true
                }
            }
            if !bouge { break }
        }

        // Ramenés dans le carré unité.
        let minX = px.min() ?? 0, maxX = px.max() ?? 1, minY = py.min() ?? 0, maxY = py.max() ?? 1
        let etendue = max(maxX - minX, maxY - minY, 1e-6)
        let bordX = (1 - (maxX - minX) / etendue) / 2
        let bordY = (1 - (maxY - minY) / etendue) / 2
        var noeuds: [Noeud] = []
        for i in 0..<n {
            let x: Double = (px[i] - minX) / etendue + bordX
            let y: Double = (py[i] - minY) / etendue + bordY
            noeuds.append(Noeud(id: entrees[i].id, poids: entrees[i].documents.count, x: x, y: y))
        }
        return GrapheCoffre(noeuds: noeuds, liens: liens, isolees: isolees)
    }
}
