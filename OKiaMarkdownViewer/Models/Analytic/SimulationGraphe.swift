import Foundation
import Combine

/// 1.6 — Le graphe du coffre, vivant comme celui d'Obsidian (Patrick, 30/11/2026 : « Il faut que le
/// diagramme soit vivant », « qu'il bouge comme dans Obsidian. Il ne devrait pas être bloqué dans
/// un rectangle mais s'étendre »).
///
/// Une physique de graphe à la manière de d3-force, sans cadre :
/// - les nœuds se repoussent (charge), les liens les retiennent (ressorts), une gravité douce garde
///   les grappes ensemble, et les photos ne se recouvrent pas ;
/// - à l'ouverture, tout part du centre et s'étend ;
/// - un nœud se prend du doigt et entraîne le réseau ; lâché, il y retourne librement ;
/// - l'énergie (`alpha`) décroît : le graphe se pose, puis la simulation s'arrête d'elle-même.
/// Coordonnées « du monde » en points, l'origine au centre du graphe ; la vue les place à l'écran.
@MainActor
final class SimulationGraphe: ObservableObject {
    /// Change à chaque pas : la vue se redessine.
    @Published private(set) var pas = 0
    /// Le nœud tenu, pour souligner ses liens.
    @Published private(set) var tenu: Int?
    /// La simulation tourne (l'ouverture, un nœud tenu, le retour au repos).
    @Published private(set) var enMouvement = false

    private(set) var x: [Double] = []
    private(set) var y: [Double] = []
    private var vx: [Double] = [], vy: [Double] = []
    private var rayon: [Double] = []
    private var liens: [(a: Int, b: Int, longueur: Double, force: Double, biais: Double)] = []
    private var alpha = 0.0
    private var alphaCible = 0.0
    private var minuterie: Timer?

    // Les réglages, en points du monde.
    private let charge = -420.0
    private let distanceMaxCharge = 520.0
    private let gravite = 0.035

    /// Un nouveau graphe. Départ : la disposition de `GrapheCoffre`, resserrée au centre (`entree`)
    /// pour l'envol, ou telle quelle.
    func charger(_ g: GrapheCoffre, entree: Bool) {
        let n = g.noeuds.count
        guard n > 0 else { x = []; y = []; return }
        let cx = g.noeuds.map(\.x).reduce(0, +) / Double(n)
        let cy = g.noeuds.map(\.y).reduce(0, +) / Double(n)
        let serre = entree ? 0.12 : 1
        x = g.noeuds.map { ($0.x - cx) * serre }
        y = g.noeuds.map { ($0.y - cy) * serre }
        vx = [Double](repeating: 0, count: n); vy = vx
        rayon = g.noeuds.map { $0.diametre / 2 }
        // d3 : la force d'un lien est l'inverse du degré du moins relié ; le biais répartit la
        // correction selon le degré de chaque bout.
        var degre = [Int](repeating: 0, count: n)
        for l in g.liens { degre[l.a] += 1; degre[l.b] += 1 }
        liens = g.liens.map { l in
            let da = Double(degre[l.a]), db = Double(degre[l.b])
            return (l.a, l.b, 70 + rayon[l.a] + rayon[l.b], 1 / min(da, db), da / (da + db))
        }
        tenu = nil
        alphaCible = 0
        pas += 1
        if entree {
            // Le temps que la feuille finisse de s'ouvrir : sinon l'envol se fait derrière elle.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                MainActor.assumeIsolated { self?.reveiller(1) }
            }
        } else {
            // Mouvement réduit : la physique tourne sans rien montrer, puis on affiche le résultat.
            alpha = 1
            for _ in 0..<300 { avancer(montrer: false); if alpha < 0.002 { break } }
            alpha = 0
            pas += 1
        }
    }

    // MARK: - Le doigt

    /// Le nœud `i` suit le doigt (en coordonnées du monde).
    func tenir(_ i: Int, en p: CGPoint) {
        guard x.indices.contains(i) else { return }
        if tenu != i { tenu = i }
        x[i] = p.x; y[i] = p.y
        vx[i] = 0; vy[i] = 0
        alphaCible = 0.3
        reveiller(max(alpha, 0.3))
    }

    /// Lâché : il retourne dans le réseau, et tout se pose.
    func lacher() {
        tenu = nil
        alphaCible = 0
        reveiller(max(alpha, 0.1))
    }

    /// Le rectangle qu'occupent les nœuds (photo comprise, et la place du nom en dessous).
    func emprise() -> CGRect? {
        guard !x.isEmpty else { return nil }
        var minX = Double.infinity, minY = Double.infinity, maxX = -Double.infinity, maxY = -Double.infinity
        for i in x.indices {
            minX = min(minX, x[i] - rayon[i] - 30); maxX = max(maxX, x[i] + rayon[i] + 30)
            minY = min(minY, y[i] - rayon[i]); maxY = max(maxY, y[i] + rayon[i] + 22)
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    // MARK: - La physique

    private func reveiller(_ a: Double) {
        alpha = a
        if !enMouvement { enMouvement = true }
        guard minuterie == nil else { return }
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.avancer(montrer: true) }
        }
        // `.common` : un geste en cours ne l'arrête pas.
        RunLoop.main.add(t, forMode: .common)
        minuterie = t
    }

    private func avancer(montrer: Bool) {
        let n = x.count
        alpha += (alphaCible - alpha) * 0.0228
        if montrer, alpha < 0.002, tenu == nil {
            minuterie?.invalidate(); minuterie = nil
            alpha = 0
            enMouvement = false
            return
        }
        let tenu = self.tenu
        func libre(_ i: Int) -> Bool { i != tenu }

        // Les liens : des ressorts à leur longueur (d3 forceLink).
        for l in liens {
            var dx = x[l.b] + vx[l.b] - x[l.a] - vx[l.a]
            var dy = y[l.b] + vy[l.b] - y[l.a] - vy[l.a]
            if dx == 0 && dy == 0 { dx = 0.01; dy = 0.01 }
            let d = sqrt(dx * dx + dy * dy)
            let k = (d - l.longueur) / d * alpha * l.force
            dx *= k; dy *= k
            if libre(l.b) { vx[l.b] -= dx * l.biais; vy[l.b] -= dy * l.biais }
            if libre(l.a) { vx[l.a] += dx * (1 - l.biais); vy[l.a] += dy * (1 - l.biais) }
        }
        // La charge : chacun repousse les autres (d3 forceManyBody, sans approximation : 120 nœuds
        // au plus).
        let dmax2 = distanceMaxCharge * distanceMaxCharge
        for i in 0..<n {
            for j in (i + 1)..<max(i + 1, n) {
                var dx = x[j] - x[i], dy = y[j] - y[i]
                var d2 = dx * dx + dy * dy
                guard d2 < dmax2 else { continue }
                if d2 < 1 { dx = Double((i * 7 + j) % 5) - 2 + 0.5; dy = 0.5; d2 = dx * dx + dy * dy }
                let w = charge * alpha / d2
                if libre(j) { vx[j] -= dx * w; vy[j] -= dy * w }
                if libre(i) { vx[i] += dx * w; vy[i] += dy * w }
            }
        }
        // La gravité : rien ne s'éloigne seul (d3 forceX / forceY vers le centre).
        for i in 0..<n where libre(i) {
            vx[i] -= x[i] * gravite * alpha
            vy[i] -= y[i] * gravite * alpha
        }
        // Le frottement, puis le mouvement (vitesse plafonnée : l'envol se voit).
        for i in 0..<n where libre(i) {
            vx[i] *= 0.6; vy[i] *= 0.6
            let v = sqrt(vx[i] * vx[i] + vy[i] * vy[i])
            if v > 14 { vx[i] *= 14 / v; vy[i] *= 14 / v }
            x[i] += vx[i]; y[i] += vy[i]
        }
        // Pas de photo sur une autre (d3 forceCollide, sur les positions).
        for i in 0..<n {
            for j in (i + 1)..<max(i + 1, n) {
                let dx = x[j] - x[i], dy = y[j] - y[i]
                let r = rayon[i] + rayon[j] + 10
                let d2 = dx * dx + dy * dy
                guard d2 < r * r else { continue }
                let d = max(sqrt(d2), 0.01)
                let k = (r - d) / d * 0.5
                let ux = d2 < 0.0001 ? 0.5 : dx * k, uy = d2 < 0.0001 ? 0.5 : dy * k
                switch (libre(i), libre(j)) {
                case (false, false): break
                case (false, true): x[j] += 2 * ux; y[j] += 2 * uy
                case (true, false): x[i] -= 2 * ux; y[i] -= 2 * uy
                case (true, true): x[i] -= ux; y[i] -= uy; x[j] += ux; y[j] += uy
                }
            }
        }
        if montrer { pas &+= 1 }
    }
}
