import Foundation

/// 1.7 — Le rythme auquel on relève un document ouvert qu'un autre appareil peut modifier (Patrick,
/// 14/12/2026 : « Si tu détectes que des changements sont en cours sur le document ouvert tu
/// intensifies le refresh et tu diminues l'activité si les changements se stoppent sur l'autre
/// machine »).
///
/// Un changement vu : la relève suivante vient vite (`vif`). Chaque relève sans rien de neuf
/// espace la suivante (×1,5), jusqu'au rythme de repos ; après un long calme, le repos lui-même
/// s'allonge (`calme`), pour ne pas tenir l'appareil et le réseau éveillés pour rien.
struct RythmeSuivi: Equatable {
    /// Juste après un changement : l'autre appareil écrit sans doute encore.
    var vif: TimeInterval = 1
    /// Le rythme ordinaire d'un document ouvert.
    var repos: TimeInterval = 5
    /// Après `delaiCalme` sans changement.
    var calme: TimeInterval = 10
    var delaiCalme: TimeInterval = 120

    private(set) var intervalle: TimeInterval
    private(set) var dernierChangement: Date?
    private var debut: Date

    init(vif: TimeInterval = 1, repos: TimeInterval = 5, calme: TimeInterval = 10,
         delaiCalme: TimeInterval = 120, maintenant: Date = Date()) {
        self.vif = vif; self.repos = repos; self.calme = calme; self.delaiCalme = delaiCalme
        intervalle = repos
        debut = maintenant
    }

    /// Le document a changé ailleurs : la relève s'intensifie.
    mutating func changement(_ maintenant: Date = Date()) {
        dernierChangement = maintenant
        intervalle = vif
    }

    /// Rien de neuf à cette relève : la suivante s'espace.
    mutating func rienDeNeuf(_ maintenant: Date = Date()) {
        let depuis = maintenant.timeIntervalSince(dernierChangement ?? debut)
        let plafond = depuis >= delaiCalme ? calme : repos
        intervalle = min(plafond, max(vif, intervalle * 1.5))
    }

    /// L'appareil revient au document (premier plan, réouverture) : rythme ordinaire.
    mutating func reprendre(_ maintenant: Date = Date()) {
        debut = maintenant
        dernierChangement = nil
        intervalle = repos
    }

    /// Les changements sont-ils « en cours » (vus il y a moins de `repos` × 3) ?
    func enCours(_ maintenant: Date = Date()) -> Bool {
        guard let d = dernierChangement else { return false }
        return maintenant.timeIntervalSince(d) < repos * 3
    }
}
