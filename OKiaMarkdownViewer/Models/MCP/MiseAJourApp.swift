import SwiftUI
import UserNotifications
#if targetEnvironment(macCatalyst)
import ServiceManagement
#endif

/// 1.7 — Le Mac du coffre et ses appareils reliés à la même version de md Viewer. Aucune app ne se
/// met à jour elle-même sur un autre Mac : l'App Store ou TestFlight le font. md Viewer dit donc,
/// là où on le voit, qui est en retard, et ouvre la page où le mettre à jour (Patrick, 14/12/2026 :
/// l'iMac en retard coupait à 1 Mo les écritures de l'iPad, et seul un réglage enfoui le disait).
enum MiseAJourApp {
    static let idApp = "6781039895"
    /// Les notifications « mettez à jour ce Mac » : leur toucher ouvre la mise à jour.
    static let prefixeNotification = "okia.maj."

    /// « 1.7 (315) » → 315.
    nonisolated static func build(_ v: String) -> Int? {
        guard let o = v.lastIndex(of: "("), let f = v.lastIndex(of: ")"), o < f else { return nil }
        return Int(v[v.index(after: o)..<f].trimmingCharacters(in: .whitespaces))
    }

    /// « 1.7 (315) » → [1, 7].
    nonisolated static func numeros(_ v: String) -> [Int] {
        let courte = v.split(separator: "(").first.map(String.init) ?? v
        return courte.trimmingCharacters(in: .whitespaces).split(separator: ".").compactMap { Int($0) }
    }

    /// `a` est-elle plus récente que `b` ? Le build d'abord — il ne fait que monter, d'une version
    /// à l'autre —, sinon le numéro de version.
    nonisolated static func plusRecente(_ a: String, que b: String) -> Bool {
        if let x = build(a), let y = build(b) { return x > y }
        let x = numeros(a), y = numeros(b)
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p > q }
        }
        return false
    }

    /// Une version d'essai (TestFlight, ou Xcode) : elle se met à jour dans TestFlight.
    static var estTestFlight: Bool {
        Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
    }

    /// Ouvre la page où mettre md Viewer à jour : TestFlight pour une version d'essai, l'App Store
    /// sinon ; la page web de l'App Store si rien ne s'ouvre.
    @MainActor static func ouvrirLaMiseAJour() {
        let page: URL
        if estTestFlight {
            page = URL(string: "itms-beta://")!
        } else {
            #if targetEnvironment(macCatalyst)
            page = URL(string: "macappstore://apps.apple.com/app/id\(idApp)")!
            #else
            page = URL(string: "itms-apps://apps.apple.com/app/id\(idApp)")!
            #endif
        }
        UIApplication.shared.open(page) { ouvert in
            guard !ouvert, let web = URL(string: "https://apps.apple.com/app/id\(idApp)") else { return }
            UIApplication.shared.open(web)
        }
    }

    // MARK: Le Mac du coffre

    private static let cleNotifiee = "okia.maj.versionNotifiee"

    /// Sur le Mac du coffre : un appareil relié vient de dire sa version. Plus récente que celle de
    /// ce Mac : une notification, une seule fois par version.
    @MainActor static func appareilVenu(nom: String, version: String) {
        guard plusRecente(version, que: ServeurMCPCoffre.versionApp),
              UserDefaults.standard.string(forKey: cleNotifiee) != version else { return }
        UserDefaults.standard.set(version, forKey: cleNotifiee)
        let moi = ServeurMCPCoffre.versionApp
        Task { @MainActor in
            let centre = UNUserNotificationCenter.current()
            guard (try? await centre.requestAuthorization(options: [.alert, .sound])) == true else { return }
            let contenu = UNMutableNotificationContent()
            contenu.title = tr("Mettez à jour md Viewer sur ce Mac")
            contenu.body = tr("%1$@ a md Viewer %2$@, ce Mac %3$@ : ce qui s’écrit sur l’appareil pourrait ne pas arriver dans le coffre. Mettez ce Mac à jour, puis rouvrez md Viewer.",
                              nom, version, moi)
            try? await centre.add(UNNotificationRequest(identifier: prefixeNotification + UUID().uuidString,
                                                        content: contenu, trigger: nil))
        }
    }
}

/// Sur l'appareil relié : le Mac du coffre, ou cet appareil, n'a pas la dernière version. Sur
/// l'accueil et dans les réglages (`EtatLiaisonMac`).
struct VersionDuMacAvertissement: View {
    @ObservedObject private var client = ClientMac.partage
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    /// Un avertissement à montrer ? (Le triangle d'un en-tête replié, `EtatLiaisonMac`.)
    @MainActor static func aSignaler(_ client: ClientMac) -> Bool {
        let moi = ServeurMCPCoffre.versionApp
        guard let v = client.versionMac else { return client.derniereSynchro != nil }
        return MiseAJourApp.plusRecente(moi, que: v) || MiseAJourApp.plusRecente(v, que: moi)
    }

    var body: some View {
        let moi = ServeurMCPCoffre.versionApp
        if let v = client.versionMac, MiseAJourApp.plusRecente(moi, que: v) {
            Label(tr("Le Mac du coffre a md Viewer %1$@, cet appareil %2$@ : mettez à jour md Viewer sur le Mac (App Store ou TestFlight), puis rouvrez-le. D’ici là, ce que vous écrivez ici pourrait ne pas lui parvenir.",
                     v, moi),
                  systemImage: "exclamationmark.triangle")
                .font(.footnote)
                .foregroundStyle(orange)
        } else if client.versionMac == nil, client.derniereSynchro != nil {
            Label(tr("Le Mac a une version plus ancienne de md Viewer : mettez-le à jour."),
                  systemImage: "exclamationmark.triangle")
                .font(.footnote)
                .foregroundStyle(orange)
        } else if let v = client.versionMac, MiseAJourApp.plusRecente(v, que: moi) {
            VStack(alignment: .leading, spacing: 4) {
                Label(tr("Le Mac du coffre a une version plus récente de md Viewer (%@) : mettez à jour cet appareil.", v),
                      systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(orange)
                Button(tr("Mettre à jour")) { MiseAJourApp.ouvrirLaMiseAJour() }
                    .font(.footnote.weight(.medium))
                    .buttonStyle(.borderless)
                    .tint(orange)
            }
        }
    }
}

/// Sur le Mac du coffre : un appareil relié a une version plus récente que ce Mac.
struct MacEnRetardAvertissement: View {
    @ObservedObject private var relies = AppareilsRelies.partage

    var body: some View {
        let moi = ServeurMCPCoffre.versionApp
        if let a = relies.appareils.first(where: { $0.version.map { MiseAJourApp.plusRecente($0, que: moi) } ?? false }),
           let v = a.version {
            VStack(alignment: .leading, spacing: 6) {
                Label(tr("%1$@ a md Viewer %2$@, ce Mac %3$@ : mettez ce Mac à jour, puis rouvrez md Viewer.", a.nom, v, moi),
                      systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                Button(tr("Mettre à jour ce Mac")) { MiseAJourApp.ouvrirLaMiseAJour() }
            }
        }
    }
}

#if targetEnvironment(macCatalyst)
/// Sur le Mac du coffre : md Viewer s'ouvre à l'ouverture de session, et le coffre revient seul
/// après un redémarrage.
struct OuvrirALaSession: View {
    @State private var statut = SMAppService.mainApp.status

    var body: some View {
        Toggle(tr("Ouvrir md Viewer à l’ouverture de session"), isOn: Binding(
            get: { statut == .enabled || statut == .requiresApproval },
            set: { actif in
                if actif { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
                statut = SMAppService.mainApp.status
            }))
        if statut == .requiresApproval {
            Button(tr("Autoriser dans les Réglages Système…")) { SMAppService.openSystemSettingsLoginItems() }
        }
    }
}
#endif
