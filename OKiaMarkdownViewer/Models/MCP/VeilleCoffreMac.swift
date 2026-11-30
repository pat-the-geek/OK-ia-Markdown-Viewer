import Foundation

/// 1.6 — Le Mac qui sert le coffre le relit régulièrement de lui-même (Patrick, 30/11/2026 : « le
/// serveur doit régulièrement voir si le coffre a été modifié »).
///
/// Jusqu'ici, deux choses le faisaient : la surveillance de la fenêtre (`VaultWatcher`, lancée par
/// l'interface) et la question d'un appareil (`mdviewer_app_changes`, qui relit la liste et attend
/// deux secondes la lecture). En mode serveur, l'interface rangée, rien ne garantissait la première ;
/// la seconde laissait l'appareil rapporter un état d'avant la lecture des nouveaux documents.
///
/// Ici, au niveau du modèle et tant que le serveur tourne : toutes les vingt secondes, la liste du
/// coffre est relue si elle date (15 s, 60 s sur un partage réseau) ; si elle a changé, les
/// documents nouveaux ou modifiés sont lus dans la base — textes, Markdown, vignettes — et l'analyse
/// suit son réglage. La prochaine question d'un appareil trouve tout prêt, avec la bonne date.
@MainActor
final class VeilleCoffreMac {
    static let partage = VeilleCoffreMac()

    private var minuterie: Timer?
    private var enCours = false
    /// La liste vue au dernier passage : ses fichiers et leurs dates.
    private var empreinte = ""
    private let intervalle: TimeInterval = 20

    var active: Bool { minuterie != nil }

    func demarrer() {
        guard minuterie == nil else { return }
        let t = Timer(timeInterval: intervalle, repeats: true) { _ in
            MainActor.assumeIsolated { VeilleCoffreMac.partage.passer() }
        }
        // `.common` : un menu ouvert ou un geste ne la suspend pas.
        RunLoop.main.add(t, forMode: .common)
        minuterie = t
        passer()
    }

    func arreter() {
        minuterie?.invalidate()
        minuterie = nil
    }

    private func passer() {
        guard !enCours, ModeCoffre.courant != .client else { return }
        let vault = VaultStore.partage
        guard vault.hasFolder else { return }
        enCours = true
        Task { @MainActor in
            defer { enCours = false }
            let age = Date().timeIntervalSince(vault.derniereLecture)
            if age > (vault.reseau ? 60 : 15) { await vault.rafraichirEnArrierePlan() }
            let nouvelle = vault.reports.map { "\($0.id)|\($0.modified.timeIntervalSince1970)" }.joined(separator: "\n")
            guard nouvelle != empreinte else { return }
            #if DEBUG
            print("[veille] le coffre a changé :", vault.reports.count, "documents", empreinte.isEmpty ? "(premier passage)" : "")
            #endif
            empreinte = nouvelle
            RechercheCoffre.partage.surChangementDuCoffre()
            AnalyseCoffre.partage.surChangementDuCoffre(vault)
        }
    }
}
