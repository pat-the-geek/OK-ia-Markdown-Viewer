import Foundation
import WidgetKit

/// 1.6 — Ce que l'app donne au widget du point de la semaine (`InstantaneCoffre`) : après chaque
/// analyse du coffre, chaque visite du point de la semaine, et dès que la liste du coffre change
/// (Patrick, 1/12/2026 : « est-ce que le widget se met à jour tout seul ? » — « Oui, fais-le »).
/// Les documents arrivés se comptent sur la liste du coffre, sans attendre l'analyse ; les noms
/// qui ressortent restent ceux de l'analyse.
///
/// Le widget est pour tous (annoncé ainsi dans la 1.6 ; Patrick, 8/12/2026 : « Corrige le code ») :
/// sans l'option Analytic, il compte et nomme les documents arrivés dans le coffre ; les noms qui
/// ressortent et les noms suivis, qui viennent de l'analyse, restent à l'option.
@MainActor
enum WidgetCoffre {
    static func publier() {
        #if DEBUG
        if ModeDemo.widgetsIntouchables { return }
        #endif
        let option = AchatAnalytic.partage.acces
        let analyse = AnalyseCoffre.partage
        let depuis = PointSemaine.derniereVisite ?? Date().addingTimeInterval(-7 * 86_400)
        let point = option ? analyse.pointDeLaSemaine(depuis: depuis) : nil
        let noms = point.map { p in p.nouvelles.map(\.entite.nom) + p.hausses.map(\.entite.entite.nom) } ?? []
        let suivis = !option ? [] : NomsSuivis.partage.suivis.map {
            InstantaneCoffre.Suivi(nom: $0.nom, nouveaux: $0.arrivees.filter { $0.le >= depuis }.count)
        }
        // Les documents de l'analyse (documents analysés hors du coffre compris), et ceux que la
        // liste du coffre montre arrivés depuis, même pas encore analysés.
        var arrives = (point?.documents ?? []).map { (id: $0.id, nom: $0.nom, date: $0.arrivee) }
        let connus = Set(arrives.map(\.id))
        if ModeCoffre.courant != .client {
            for r in VaultStore.partage.reports where r.modified >= depuis && !connus.contains(r.id) {
                arrives.append((r.id, (r.name as NSString).deletingPathExtension, r.modified))
            }
        }
        // Les pensées ont leur mur : elles ne comptent pas parmi les documents arrivés.
        arrives.removeAll { FichiersPensees.estFichierPensee($0.id) }
        arrives.sort { $0.date > $1.date }
        #if DEBUG
        print("[widget] publier :", arrives.count, "documents depuis le", depuis, "·", point?.documents.count ?? 0, "de l'analyse")
        #endif
        let i = InstantaneCoffre(maj: Date(), depuis: depuis, nouveaux: arrives.count,
                                 titres: arrives.prefix(3).map(\.nom), noms: Array(noms.prefix(4)),
                                 suivis: suivis)
        if i.ecrire() { WidgetCenter.shared.reloadTimelines(ofKind: "PointSemaine") }
        // 1.7 : les widgets du dernier document ajouté et des récents suivent les mêmes moments.
        WidgetDocuments.publier()
    }
}
