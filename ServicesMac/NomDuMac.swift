import AppKit
import SystemConfiguration

/// 1.6 — Le nom de ce Mac tel que Réglages Système > Général > Informations l'affiche
/// (« iMac de Patrick »), pour « Coffre de iMac de Patrick » sur les appareils reliés.
///
/// Catalyst n'y a pas accès : `UIDevice` rend « iPad », et le nom réseau (`gethostname`) peut être
/// celui que donne le routeur, une adresse matérielle (Patrick, 1/12/2026 : « Coffre de
/// 36:67:a1:7c:b6:cb »). L'app demande ce nom-ci au module AppKit.
@objc(NomDuMacMd)
final class NomDuMacMd: NSObject {
    @objc static func nom() -> String? {
        if let n = SCDynamicStoreCopyComputerName(nil, nil) as String?, !n.isEmpty { return n }
        return Host.current().localizedName
    }
}
