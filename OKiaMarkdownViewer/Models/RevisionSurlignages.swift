import Foundation
import UserNotifications
import UIKit

/// 1.6 — La révision des surlignages (TACHES-1.6.md, « Dix fonctions de plus », point 5) : chaque
/// jour, quelques passages surlignés ou soulignés reviennent, comme la revue quotidienne de
/// Readwise, sans nuage.
///
/// - **Le tirage** : d'abord les passages dont le tour est venu (les plus en retard d'abord), puis
///   des passages jamais revus, tirés au sort — le même tirage toute la journée.
/// - **L'espacement** : un passage revu revient plus tard, de plus en plus tard (2, 5, 12, 30, 75,
///   puis 180 jours) ; « Ne plus revoir » l'écarte.
/// - **Le rappel** : une notification locale chaque matin, seulement si on la demande.
///
/// Tout reste sur l'appareil (`UserDefaults`) : ni les passages ni leur rythme ne partent ailleurs.
@MainActor
final class RevisionSurlignages: ObservableObject {
    static let partage = RevisionSurlignages()

    static let parJour = 5
    static let intervalles: [Double] = [2, 5, 12, 30, 75, 180]
    static let identifiantRappel = "okia.revision.rappel"
    static let cleRappel = "okia.revision.rappel"
    static let heureRappel = 9

    /// Où en est un passage.
    struct Etat: Codable, Equatable {
        var niveau = 0
        var prochaine = Date.distantPast
        var exclu = false
    }

    /// Le tirage du jour.
    private struct Jour: Codable {
        var jour: String
        var ids: [String]
        var faits: [String]
    }

    @Published private(set) var etats: [String: Etat] = [:]
    @Published private(set) var ids: [String] = []
    @Published private(set) var faits: [String] = []

    private let defauts = UserDefaults.standard
    private let cleEtats = "okia.revision.etats"
    private let cleJour = "okia.revision.jour"

    private init() {
        if let d = defauts.data(forKey: cleEtats), let e = try? JSONDecoder().decode([String: Etat].self, from: d) {
            etats = e
        }
        if let d = defauts.data(forKey: cleJour), let j = try? JSONDecoder().decode(Jour.self, from: d),
           j.jour == Self.jourDe(Date()) {
            ids = j.ids
            faits = j.faits
        }
    }

    /// Les passages du jour qui restent à revoir.
    var restants: [String] { ids.filter { !faits.contains($0) } }

    nonisolated static func jourDe(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    /// Tire les passages du jour parmi `candidats` (les identifiants des passages surlignés ou
    /// soulignés qui existent encore). Le tirage déjà fait aujourd'hui reste, sauf les passages
    /// disparus depuis.
    func tirer(parmi candidats: [String], maintenant: Date = Date()) {
        // Rien encore de lu : le tirage du jour ne s'efface pas.
        guard !candidats.isEmpty else { return }
        let jour = Self.jourDe(maintenant)
        let existants = Set(candidats)
        if let d = defauts.data(forKey: cleJour), let j = try? JSONDecoder().decode(Jour.self, from: d), j.jour == jour {
            ids = j.ids.filter(existants.contains)
            faits = j.faits.filter(existants.contains)
            if !ids.isEmpty { enregistrerJour(jour); return }
        }
        let libres = candidats.filter { !(etats[$0]?.exclu ?? false) }
        let dus = libres.filter { etats[$0].map { $0.prochaine <= maintenant } ?? false }
            .sorted { (etats[$0]?.prochaine ?? .distantPast) < (etats[$1]?.prochaine ?? .distantPast) }
        // Les nouveaux, mélangés d'une façon propre au jour : le même tirage toute la journée.
        // (`hashValue` change à chaque lancement : la graine est le jour lui-même, 20261130.)
        var generateur = Hasard(graine: (UInt64(jour.replacingOccurrences(of: "-", with: "")) ?? 0) ^ 0x9E3779B97F4A7C15)
        let nouveaux = libres.filter { etats[$0] == nil }.shuffled(using: &generateur)
        ids = Array((dus + nouveaux).prefix(Self.parJour))
        faits = []
        enregistrerJour(jour)
    }

    /// Revu : il reviendra plus tard, puis de plus en plus tard.
    func revu(_ id: String, maintenant: Date = Date()) {
        var e = etats[id] ?? Etat()
        let jours = Self.intervalles[min(e.niveau, Self.intervalles.count - 1)]
        e.niveau += 1
        e.prochaine = Calendar.current.startOfDay(for: maintenant).addingTimeInterval(jours * 86_400)
        etats[id] = e
        marquerFait(id)
    }

    /// Ne plus le revoir.
    func ecarter(_ id: String) {
        var e = etats[id] ?? Etat()
        e.exclu = true
        etats[id] = e
        marquerFait(id)
    }

    private func marquerFait(_ id: String) {
        if !faits.contains(id) { faits.append(id) }
        if let d = try? JSONEncoder().encode(etats) { defauts.set(d, forKey: cleEtats) }
        enregistrerJour(Self.jourDe(Date()))
    }

    private func enregistrerJour(_ jour: String) {
        if let d = try? JSONEncoder().encode(Jour(jour: jour, ids: ids, faits: faits)) { defauts.set(d, forKey: cleJour) }
    }

    // MARK: - Le rappel du matin

    var rappelActif: Bool { defauts.bool(forKey: Self.cleRappel) }

    /// Active ou coupe le rappel. Rend faux si le système a refusé les notifications.
    func regler(rappel actif: Bool) async -> Bool {
        let centre = UNUserNotificationCenter.current()
        guard actif else {
            centre.removePendingNotificationRequests(withIdentifiers: [Self.identifiantRappel])
            defauts.set(false, forKey: Self.cleRappel)
            objectWillChange.send()
            return true
        }
        let accorde = (try? await centre.requestAuthorization(options: [.alert, .sound])) ?? false
        guard accorde else {
            defauts.set(false, forKey: Self.cleRappel)
            objectWillChange.send()
            return false
        }
        let contenu = UNMutableNotificationContent()
        contenu.title = tr("Vos surlignages du jour")
        contenu.body = tr("Quelques passages que vous avez surlignés vous attendent.")
        contenu.sound = .default
        var heure = DateComponents()
        heure.hour = Self.heureRappel
        let demande = UNNotificationRequest(identifier: Self.identifiantRappel, content: contenu,
                                            trigger: UNCalendarNotificationTrigger(dateMatching: heure, repeats: true))
        try? await centre.add(demande)
        defauts.set(true, forKey: Self.cleRappel)
        objectWillChange.send()
        return true
    }
}

/// Un générateur reproductible (SplitMix64) : le tirage du jour ne change pas d'une ouverture à
/// l'autre.
struct Hasard: RandomNumberGenerator {
    private var etat: UInt64
    init(graine: UInt64) { etat = graine }
    mutating func next() -> UInt64 {
        etat &+= 0x9E3779B97F4A7C15
        var z = etat
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

extension Notification.Name {
    /// Le rappel du matin touché : la révision s'ouvre.
    static let okiaRevision = Notification.Name("okia.revision")
}

/// Le rappel touché ouvre la révision ; reçu app ouverte, il s'affiche quand même.
extension AppDelegate: UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        #if DEBUG
        // Harnais : OKIA_NOTIF_ESSAI demande l'autorisation et pose le rappel du matin dans 8 s,
        // pour essayer le toucher sur une notification (plantage du build 297, 12/12/2026).
        if ProcessInfo.processInfo.environment["OKIA_NOTIF_ESSAI"] != nil {
            Task {
                let centre = UNUserNotificationCenter.current()
                _ = try? await centre.requestAuthorization(options: [.alert, .sound])
                let contenu = UNMutableNotificationContent()
                contenu.title = "md Viewer"
                contenu.body = "Essai : toucher cette notification"
                try? await centre.add(UNNotificationRequest(identifier: RevisionSurlignages.identifiantRappel, content: contenu,
                                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 8, repeats: false)))
            }
        }
        #endif
        return true
    }

    // Les formes à `completionHandler`, pas les `async` : celles-ci rendent la main au système
    // depuis un fil de Swift Concurrency, et UIKit arrête l'app (« Call must be made on main
    // thread ») — le plantage au toucher d'une notification, depuis la 1.6 (builds 245 et 297).
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let identifiant = response.notification.request.identifier
        let lien = (response.notification.request.content.userInfo["lien"] as? String).flatMap(URL.init(string:))
        DispatchQueue.main.async {
            defer { completionHandler() }
            // 1.6, un nom suivi : son document, par son lien md Viewer (`NomsSuivis`).
            if identifiant.hasPrefix(NomsSuivis.prefixeNotification) {
                guard let lien else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { UIApplication.shared.open(lien) }
                return
            }
            guard identifiant == RevisionSurlignages.identifiantRappel else { return }
            // Un instant : au lancement par la notification, l'accueil doit d'abord être là.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                NotificationCenter.default.post(name: .okiaRevision, object: nil)
            }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        DispatchQueue.main.async { completionHandler([.banner, .sound]) }
    }
}
