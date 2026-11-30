import Foundation
import WidgetKit

/// 1.6 — Ce que l'app donne au widget du point de la semaine (`InstantaneCoffre`) : après chaque
/// analyse du coffre et chaque visite du point de la semaine. Seulement avec l'option Analytic.
@MainActor
enum WidgetCoffre {
    static func publier() {
        guard AchatAnalytic.partage.acces else { return }
        let analyse = AnalyseCoffre.partage
        let depuis = PointSemaine.derniereVisite ?? Date().addingTimeInterval(-7 * 86_400)
        let point = analyse.pointDeLaSemaine(depuis: depuis)
        let noms = (point.nouvelles.map(\.entite.nom) + point.hausses.map(\.entite.entite.nom))
        let suivis = NomsSuivis.partage.suivis.map {
            InstantaneCoffre.Suivi(nom: $0.nom, nouveaux: $0.arrivees.filter { $0.le >= depuis }.count)
        }
        let i = InstantaneCoffre(maj: Date(), depuis: depuis, nouveaux: point.documents.count,
                                 titres: point.documents.prefix(3).map(\.nom), noms: Array(noms.prefix(4)),
                                 suivis: suivis)
        if i.ecrire() { WidgetCenter.shared.reloadAllTimelines() }
    }
}
