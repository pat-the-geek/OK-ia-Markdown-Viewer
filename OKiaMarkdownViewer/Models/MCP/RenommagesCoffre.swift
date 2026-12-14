import Foundation

/// 1.7 — Les documents du coffre renommés ou déplacés sur ce Mac, gardés 30 jours (Patrick,
/// 14/12/2026 : « Lorsqu'on crée un document dans un device, il s'appelle sans titre et si on
/// l'ouvre sur un autre device son raccourci s'appelle sans titre […] et donne de la confusion »).
/// Un « Sans titre » prend le nom de son titre sur le Mac ; l'appareil relié qui l'avait ouvert
/// sous l'ancien nom l'apprend ici (`mdviewer_app_changes`, clé `renamed`) : sa copie, ses récents
/// et son texte en attente suivent. Une écriture encore adressée à l'ancien nom va au nouveau — elle
/// était refusée (« Document inconnu »), et le texte écrit sur l'appareil se perdait.
/// Identifiants « coffre:/… », comme ceux des appareils.
enum RenommagesCoffre {
    private static let cle = "okia.renommagesCoffre"
    private static let duree: TimeInterval = 30 * 86_400
    private static let verrou = NSLock()

    private struct Entree: Codable { let vers: String; let le: Double }

    private static func lire() -> [String: Entree] {
        guard let d = UserDefaults.standard.data(forKey: cle),
              let j = try? JSONDecoder().decode([String: Entree].self, from: d) else { return [:] }
        let limite = Date().timeIntervalSince1970 - duree
        return j.filter { $0.value.le > limite }
    }

    private static func ecrire(_ j: [String: Entree]) {
        if j.isEmpty { UserDefaults.standard.removeObject(forKey: cle) }
        else if let d = try? JSONEncoder().encode(j) { UserDefaults.standard.set(d, forKey: cle) }
    }

    /// Un document a changé de nom (ou de dossier).
    static func noter(de ancien: String, vers nouvel: String) {
        guard ancien != nouvel, ancien.hasPrefix("coffre:"), nouvel.hasPrefix("coffre:") else { return }
        verrou.lock(); defer { verrou.unlock() }
        var j = lire()
        let maintenant = Date().timeIntervalSince1970
        // Le nouveau nom redevient un document (un retour à un nom d'avant) ; ce qui menait à
        // l'ancien mène au nouveau, sans chaîne à suivre.
        j[nouvel] = nil
        for (k, e) in j where e.vers == ancien { j[k] = Entree(vers: nouvel, le: maintenant) }
        j[ancien] = Entree(vers: nouvel, le: maintenant)
        ecrire(j)
    }

    /// Le même, d'après les fichiers : rien s'ils ne sont pas dans le coffre `racine`.
    static func noter(de avant: URL, vers apres: URL, racine: URL?) {
        guard let racine, let a = identifiant(avant, racine: racine), let b = identifiant(apres, racine: racine) else { return }
        noter(de: a, vers: b)
    }

    /// « coffre:/dossier/nom.md » d'un fichier du coffre (« coffre:/nom.md » à sa racine).
    static func identifiant(_ u: URL, racine: URL) -> String? {
        let f = u.standardizedFileURL.resolvingSymlinksInPath().path
        var d = racine.standardizedFileURL.resolvingSymlinksInPath().path
        if !d.hasSuffix("/") { d += "/" }
        guard f.hasPrefix(d) else { return nil }
        let rel = String(f.dropFirst(d.count))
        return "coffre:" + (rel.contains("/") ? rel : "/" + rel)
    }

    /// L'identifiant actuel d'un document renommé ; nil s'il ne l'a pas été.
    static func actuel(_ id: String) -> String? {
        verrou.lock(); defer { verrou.unlock() }
        return lire()[id]?.vers
    }

    /// Pour les appareils : ancien → nouvel, sans les anciens noms repris depuis par un autre
    /// document (un nouveau « Sans titre »).
    static func pourLesAppareils(existants: Set<String>) -> [String: String] {
        verrou.lock(); defer { verrou.unlock() }
        return lire().filter { !existants.contains($0.key) }.mapValues(\.vers)
    }
}
