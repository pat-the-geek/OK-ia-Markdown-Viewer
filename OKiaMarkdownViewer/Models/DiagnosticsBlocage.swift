import Foundation
import MetricKit

/// 1.7 — Les rapports de blocage et de plantage que le système remet à l'app (MetricKit), gardés
/// sur l'appareil pour qu'on puisse les partager.
///
/// Le 9/12/2026, md Viewer s'est figé sur l'iMac de Patrick juste après un ajout par MCP, et il a
/// fallu le forcer à quitter, sans rapport à lire. Le système note pourtant où l'app était
/// retenue (la pile du fil principal) et le remet à l'app, au plus tard le lendemain. Ces
/// rapports restent ici, dans Application Support : rien ne part sur le réseau. Réglages › Base
/// locale du coffre › Journal des opérations les propose au partage.
final class DiagnosticsBlocage: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    static let partage = DiagnosticsBlocage()

    /// Au lancement : l'app s'abonne ; les rapports en attente arrivent ensuite.
    func demarrer() {
        MXMetricManager.shared.add(self)
        // Ceux déjà remis avant que l'app s'abonne, s'il y en a.
        let passes = MXMetricManager.shared.pastDiagnosticPayloads
        if !passes.isEmpty { garder(passes) }
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) { garder(payloads) }

    /// Un fichier JSON par remise, s'il contient un blocage ou un plantage ; 30 jours, 20 fichiers.
    private func garder(_ payloads: [MXDiagnosticPayload]) {
        guard let dossier = Self.dossier else { return }
        try? FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        let jour = ISO8601DateFormatter()
        jour.formatOptions = [.withFullDate, .withTime, .withColonSeparatorInTime]
        for p in payloads {
            let utile = !(p.hangDiagnostics ?? []).isEmpty || !(p.crashDiagnostics ?? []).isEmpty
            guard utile else { continue }
            let nom = "md Viewer " + jour.string(from: p.timeStampEnd).replacingOccurrences(of: ":", with: "-") + ".json"
            try? p.jsonRepresentation().write(to: dossier.appendingPathComponent(nom), options: .atomic)
        }
        Self.elaguer()
    }

    static var dossier: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Rapports de blocage", isDirectory: true)
    }

    /// Les rapports gardés, le plus récent d'abord.
    static func rapports() -> [URL] {
        guard let dossier,
              let fichiers = try? FileManager.default.contentsOfDirectory(
                  at: dossier, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles])
        else { return [] }
        func date(_ u: URL) -> Date {
            (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        }
        return fichiers.filter { $0.pathExtension == "json" }.sorted { date($0) > date($1) }
    }

    private static func elaguer() {
        let limite = Date().addingTimeInterval(-30 * 24 * 3600)
        for (i, u) in rapports().enumerated() {
            let d = (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            // Des fichiers de l'app elle-même, hors du coffre : retirés, pas mis à la Corbeille.
            if i >= 20 || d < limite { try? FileManager.default.removeItem(at: u) }
        }
    }
}
