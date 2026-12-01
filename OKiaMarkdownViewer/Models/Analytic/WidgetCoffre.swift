import Foundation
import WidgetKit

/// 1.6 — Ce que l'app donne au widget du point de la semaine (`InstantaneCoffre`) : après chaque
/// analyse du coffre, chaque visite du point de la semaine, et dès que la liste du coffre change
/// (Patrick, 1/12/2026 : « est-ce que le widget se met à jour tout seul ? » — « Oui, fais-le »).
/// Les documents arrivés se comptent sur la liste du coffre, sans attendre l'analyse ; les noms
/// qui ressortent restent ceux de l'analyse. Seulement avec l'option Analytic.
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
        // Les documents de l'analyse (documents analysés hors du coffre compris), et ceux que la
        // liste du coffre montre arrivés depuis, même pas encore analysés.
        var arrives = point.documents.map { (id: $0.id, nom: $0.nom, date: $0.arrivee) }
        let connus = Set(arrives.map(\.id))
        if ModeCoffre.courant != .client {
            for r in VaultStore.partage.reports where r.modified >= depuis && !connus.contains(r.id) {
                arrives.append((r.id, (r.name as NSString).deletingPathExtension, r.modified))
            }
        }
        arrives.sort { $0.date > $1.date }
        #if DEBUG
        print("[widget] publier :", arrives.count, "documents depuis le", depuis, "·", point.documents.count, "de l'analyse")
        #endif
        let i = InstantaneCoffre(maj: Date(), depuis: depuis, nouveaux: arrives.count,
                                 titres: arrives.prefix(3).map(\.nom), noms: Array(noms.prefix(4)),
                                 suivis: suivis)
        if i.ecrire() { WidgetCenter.shared.reloadAllTimelines() }
    }
}
