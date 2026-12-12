import Foundation

extension Notification.Name {
    /// Un dossier vient d'être ouvert à md Viewer : le lecteur refait le rendu, ses images avec.
    static let okiaDossierAutorise = Notification.Name("okia.dossierAutorise")
}

/// 1.7 — Les dossiers ouverts à md Viewer pour les images d'un document hors du coffre (Patrick,
/// 12/12/2026 : un article rangé dans Téléchargements avec ses trois SVG, aucun affiché).
///
/// Ouvrir un fichier ne donne à l'app que ce fichier, pas son dossier : les images d'à côté lui
/// restaient interdites, leur lecture échouait sans bruit et la page retirait l'image cassée. Le
/// lecteur propose alors d'autoriser le dossier (`BandeauImagesDossier`) ; le signet le garde pour
/// les fois suivantes, comme celui du coffre.
enum DossiersAutorises {
    private static let cle = "okia.dossiersAutorises"
    /// Les plus récents d'abord ; au-delà, le plus ancien s'oublie.
    private static let maximum = 40

    nonisolated private static var signets: [Data] {
        get { (UserDefaults.standard.array(forKey: cle) as? [Data]) ?? [] }
        set { UserDefaults.standard.set(Array(newValue.prefix(maximum)), forKey: cle) }
    }

    /// Retient l'accès au dossier choisi dans le sélecteur. Faux si le signet n'a pas pu être fait.
    @discardableResult
    nonisolated static func autoriser(_ dossier: URL) -> Bool {
        let acces = dossier.startAccessingSecurityScopedResource()
        defer { if acces { dossier.stopAccessingSecurityScopedResource() } }
        guard let signet = try? dossier.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        else { return false }
        let chemin = dossier.standardizedFileURL.path
        signets = [signet] + signets.filter { VaultStore.cheminNote($0)?.standardizedFileURL.path != chemin }
        return true
    }

    /// Le fichier est dans un dossier autorisé (au chemin noté du signet, sans le résoudre).
    nonisolated static func couvre(_ fichier: URL) -> Bool {
        let chemin = fichier.standardizedFileURL.path
        return signets.contains { s in
            guard let d = VaultStore.cheminNote(s)?.standardizedFileURL.path else { return false }
            return chemin.hasPrefix(d + "/")
        }
    }

    /// Le dossier autorisé qui contient ce fichier, résolu : l'accès à ouvrir pour lire ses images.
    /// Nil s'il n'y en a pas. Hors du fil principal de préférence : résout un signet.
    nonisolated static func portee(pour fichier: URL) -> URL? {
        let chemin = fichier.standardizedFileURL.path
        for s in signets {
            guard let d = VaultStore.cheminNote(s)?.standardizedFileURL.path, chemin.hasPrefix(d + "/") else { continue }
            var perime = false
            guard let u = try? URL(resolvingBookmarkData: s, options: [.withoutMounting], relativeTo: nil,
                                   bookmarkDataIsStale: &perime) else { continue }
            if perime { autoriser(u) }
            return u
        }
        return nil
    }
}
