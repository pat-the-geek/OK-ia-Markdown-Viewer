#if targetEnvironment(macCatalyst)
import Foundation
import UIKit

/// macOS only: periodically polls the vault and reports newly arrived reports so the app can
/// auto-open them. The poll reads off the main thread (`rafraichirEnArrierePlan`) : the vault may
/// be a slow network share. Polling (vs. a single FS event source) is used because
/// reports may land in several "rapports-*" subfolders, and iCLoud sync itself isn't instant.
/// Runs only while the app is active (iOS suspends background apps, so this is Catalyst-only).
@MainActor
final class VaultWatcher {
    private let vault: VaultStore
    private let onNew: (VaultReport) -> Void

    private var timer: Timer?
    private var lastNewest: Date = .distantPast
    /// 1.7 : les documents déjà vus. Seul un document NOUVEAU s'ouvre de lui-même — un document
    /// modifié (par un assistant, un appareil relié, un autre programme) restait le plus récent et
    /// s'ouvrait par-dessus ce que faisait l'utilisateur. Le 11/12/2026, une écriture par MCP dans
    /// le plan de test l'a ouvert sous les Réglages de l'iMac : l'accueil masqué désactive sa feuille,
    /// tout s'est grisé, seul Échap la fermait (« cette situation bloque l'app »).
    private var connus: Set<String> = []
    /// Une relecture en cours : la suivante attend qu'elle finisse.
    private var enCours = false
    private let interval: TimeInterval = 5
    /// Un coffre sur un volume réseau (un partage à travers Tailscale) se relit moins souvent : tout
    /// relire toutes les cinq secondes faisait un trafic permanent.
    private let intervalReseau: TimeInterval = 60

    init(vault: VaultStore, onNew: @escaping (VaultReport) -> Void) {
        self.vault = vault
        self.onNew = onNew
    }

    func start() {
        stop()
        guard vault.hasFolder else { return }
        // Baseline: don't auto-open an existing report at startup, only future arrivals. Lue hors du
        // fil principal : le coffre est peut-être un partage lent.
        lastNewest = vault.reports.first?.modified ?? .distantPast
        connus = Set(vault.reports.map(\.id))
        enCours = true
        Task { @MainActor in
            await vault.rafraichirEnArrierePlan()
            lastNewest = max(lastNewest, vault.reports.first?.modified ?? .distantPast)
            connus.formUnion(vault.reports.map(\.id))
            enCours = false
        }

        let t = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        timer = t
    }

    /// Une feuille, une alerte ou l'éditeur est ouvert dans une fenêtre de l'app.
    private static var occupe: Bool {
        if !SessionEdition.toutes.isEmpty { return true }
        return UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .contains { $0.rootViewController?.presentedViewController != nil }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard !enCours else { return }
        if vault.reseau, Date().timeIntervalSince(vault.derniereLecture) < intervalReseau { return }
        enCours = true
        Task { @MainActor in
            await vault.rafraichirEnArrierePlan()
            enCours = false
            guard let newest = vault.reports.first else { return }
            let vus = connus
            connus = Set(vault.reports.map(\.id))
            guard newest.modified > lastNewest else { return }
            lastNewest = newest.modified
            // Un document nouveau seulement, et pas pendant que l'utilisateur est ailleurs : une
            // feuille ouverte (Réglages, recherche…) ou un document dans l'éditeur.
            guard !vus.contains(newest.id), !Self.occupe else { return }
            onNew(newest)
        }
    }
}
#endif
