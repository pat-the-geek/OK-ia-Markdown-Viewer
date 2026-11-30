import Foundation
import Combine

/// 1.6 — Le graphe du coffre, vivant (Patrick, 30/11/2026 : « Il faut que le diagramme soit
/// vivant »). La disposition calculée par `GrapheCoffre` est l'état de repos ; une petite physique,
/// à la manière de d3-force, l'anime :
/// - à l'ouverture, les noms partent du centre et rejoignent leur place ;
/// - un nœud se prend du doigt : ses voisins suivent au bout de leurs liens (des ressorts dont la
///   longueur de repos est celle de la disposition), les autres s'écartent, puis tout se pose ;
///   lâché, il reste où on l'a mis.
/// Elle s'arrête d'elle-même une fois posée (`alpha` sous un seuil) : rien ne tourne pour rien.
@MainActor
final class SimulationGraphe: ObservableObject {
    /// Change à chaque pas : la vue se redessine.
    @Published private(set) var pas = 0
    /// Le nœud tenu, pour souligner ses liens.
    @Published private(set) var tenu: Int?

    private(set) var x: [Double] = []
    private(set) var y: [Double] = []
    private var vx: [Double] = [], vy: [Double] = []
    /// La place de repos de chaque nœud (celle de la disposition, puis celle où on l'a lâché).
    private var maisonX: [Double] = [], maisonY: [Double] = []
    private var rayon: [Double] = []
    private var liens: [(a: Int, b: Int, longueur: Double)] = []
    private var cadre = CGSize.zero
    /// Les nœuds lâchés : ils restent où on les a mis, les autres s'arrangent autour.
    private var epingles = Set<Int>()
    private var alpha = 0.0
    private var alphaCible = 0.0
    private var minuterie: Timer?

    /// Une nouvelle disposition. `entree` : les nœuds jaillissent du centre.
    func charger(_ g: GrapheCoffre, cadre: CGSize, entree: Bool) {
        let n = g.noeuds.count
        self.cadre = cadre
        maisonX = g.noeuds.map(\.x); maisonY = g.noeuds.map(\.y)
        rayon = g.noeuds.map { $0.diametre / 2 + 3 }
        liens = g.liens.map { l in
            let dx = maisonX[l.a] - maisonX[l.b], dy = maisonY[l.a] - maisonY[l.b]
            return (l.a, l.b, sqrt(dx * dx + dy * dy))
        }
        vx = [Double](repeating: 0, count: n); vy = vx
        tenu = nil
        epingles = []
        if entree {
            let cx = cadre.width / 2, cy = cadre.height / 2
            x = maisonX.map { cx + ($0 - cx) * 0.06 }
            y = maisonY.map { cy + ($0 - cy) * 0.06 }
            pas += 1
            // Le temps que la feuille finisse de s'ouvrir : sinon l'envol se fait derrière elle.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                MainActor.assumeIsolated { self?.reveiller(1) }
            }
        } else {
            x = maisonX; y = maisonY
            alpha = 0
            pas += 1
        }
    }

    // MARK: - Le doigt

    /// Le nœud `i` suit le doigt (position au zoom 1).
    func tenir(_ i: Int, en p: CGPoint) {
        guard x.indices.contains(i) else { return }
        if tenu != i { tenu = i }
        x[i] = min(max(p.x, rayon[i]), cadre.width - rayon[i])
        y[i] = min(max(p.y, rayon[i]), cadre.height - rayon[i])
        vx[i] = 0; vy[i] = 0
        alphaCible = 0.3
        reveiller(max(alpha, 0.3))
    }

    /// Lâché : il reste là, et le reste se pose.
    func lacher() {
        if let i = tenu, x.indices.contains(i) {
            maisonX[i] = x[i]; maisonY[i] = y[i]
            epingles.insert(i)
        }
        tenu = nil
        alphaCible = 0
        reveiller(max(alpha, 0.2))
    }

    // MARK: - La physique

    /// Le pas où la simulation s'est réveillée : une borne, au cas où rien ne se poserait.
    private var debut = 0

    private func reveiller(_ a: Double) {
        alpha = a
        debut = pas
        guard minuterie == nil else { return }
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.avancer() }
        }
        // `.common` : le défilement ne l'arrête pas.
        RunLoop.main.add(t, forMode: .common)
        minuterie = t
    }

    private func avancer() {
        let n = x.count
        alpha += (alphaCible - alpha) * 0.03
        // Posé : plus d'énergie, et plus rien ne bouge (la vitesse plafonnée retardait l'arrivée).
        let bouge = vx.indices.contains { vx[$0] * vx[$0] + vy[$0] * vy[$0] > 0.0025 }
        if alpha < 0.004 && tenu == nil && (!bouge || pas - debut > 900) {
            minuterie?.invalidate(); minuterie = nil
            alpha = 0
            return
        }
        // Le retour à sa place : la disposition reste lisible.
        // Un rappel qui ne s'éteint pas tout à fait : chacun finit à sa place.
        let rappel = 0.015 + 0.05 * alpha
        func fixe(_ i: Int) -> Bool { i == tenu || epingles.contains(i) }
        for i in 0..<n where !fixe(i) {
            vx[i] += (maisonX[i] - x[i]) * rappel
            vy[i] += (maisonY[i] - y[i]) * rappel
        }
        // Les liens, des ressorts à leur longueur de repos : les voisins suivent.
        for l in liens {
            let dx = x[l.b] - x[l.a], dy = y[l.b] - y[l.a]
            let d = max(sqrt(dx * dx + dy * dy), 0.01)
            let f = (d - l.longueur) / d * 0.25 * alpha
            if !fixe(l.a) { vx[l.a] += dx * f; vy[l.a] += dy * f }
            if !fixe(l.b) { vx[l.b] -= dx * f; vy[l.b] -= dy * f }
        }
        // Le frottement, puis le mouvement.
        for i in 0..<n where !fixe(i) {
            vx[i] *= 0.62; vy[i] *= 0.62
            // Une vitesse plafonnée : l'envol se voit (près d'une seconde) au lieu d'un éclair.
            let v = sqrt(vx[i] * vx[i] + vy[i] * vy[i])
            if v > 9 { vx[i] *= 9 / v; vy[i] *= 9 / v }
            x[i] += vx[i]; y[i] += vy[i]
        }
        // Pas de photo sur une autre : on écarte ce qui se recouvre.
        for i in 0..<n {
            for j in (i + 1)..<max(i + 1, n) {
                let dx = x[j] - x[i], dy = y[j] - y[i]
                let min = rayon[i] + rayon[j]
                let d2 = dx * dx + dy * dy
                guard d2 < min * min else { continue }
                let d = max(sqrt(d2), 0.01)
                let recouvre = (min - d) / d * 0.5
                let ux = d2 < 0.0001 ? 0.5 : dx * recouvre, uy = d2 < 0.0001 ? 0.5 : dy * recouvre
                switch (fixe(i), fixe(j)) {
                case (true, true): break
                case (true, false): x[j] += 2 * ux; y[j] += 2 * uy
                case (false, true): x[i] -= 2 * ux; y[i] -= 2 * uy
                case (false, false): x[i] -= ux; y[i] -= uy; x[j] += ux; y[j] += uy
                }
            }
        }
        for i in 0..<n {
            x[i] = Swift.min(Swift.max(x[i], rayon[i]), cadre.width - rayon[i])
            y[i] = Swift.min(Swift.max(y[i], rayon[i]), cadre.height - rayon[i])
        }
        pas &+= 1
    }

}
