import Foundation

/// 1.6 — lu, non lu (Patrick, 4/12/2026 : « peut-on gérer quand un document a été lu, affiché avec
/// un signe s'il n'a pas été lu, pouvoir filtrer les non lus et afficher ces informations dans le
/// panel du fichier »).
///
/// Une marque par document du coffre, sous l'identifiant du panneau « Fichiers du coffre »
/// (`coffre:sous-dossier/nom`, `analyse:…`) : positive, la date de la dernière lecture ; négative,
/// « marqué comme non lu » à cette date. Les marques voyagent par le stockage clé-valeur d'iCloud :
/// lu sur l'iPhone, lu sur le Mac. Deux appareils qui ont marqué le même document : la marque la
/// plus récente l'emporte.
///
/// Un document sans marque est **non lu s'il est arrivé ou a changé depuis le début du suivi** :
/// le jour où la 1.6 s'installe, le coffre entier n'apparaît pas d'un coup en non lu — seuls les
/// nouveaux rapports le sont.
@MainActor
final class LecturesCoffre: ObservableObject {
    static let partage = LecturesCoffre()

    /// identifiant → secondes depuis 1970 ; négatif : marqué non lu.
    @Published private(set) var marques: [String: Double] = [:]
    /// Le début du suivi : un document plus ancien, jamais ouvert, compte pour lu.
    @Published private(set) var debut = Date()

    private let cle = "okia.lectures"
    private let store = NSUbiquitousKeyValueStore.default
    /// Le stockage clé-valeur d'iCloud est borné à 1 Mo : au-delà, les plus anciennes marques s'en vont.
    private let maxMarques = 5000

    private init() {
        NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                                               object: store, queue: .main) { [weak self] note in
            let cles = note.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String] ?? []
            MainActor.assumeIsolated {
                guard let self, cles.isEmpty || cles.contains(self.cle) else { return }
                self.fusionner(self.store.dictionary(forKey: self.cle))
            }
        }
        store.synchronize()
        // Le stockage local d'abord (iCloud peut être coupé), puis ce qu'iCloud apporte.
        let local = UserDefaults.standard.dictionary(forKey: cle)
        let nuage = store.dictionary(forKey: cle)
        if local == nil && nuage == nil {
            debut = Date()
            enregistrer()
        } else {
            debut = .distantFuture
            fusionner(local, enregistrerSiChange: false)
            fusionner(nuage, enregistrerSiChange: false)
            if debut == .distantFuture { debut = Date() }
            enregistrer()
        }
    }

    // MARK: - Lire

    /// Non lu : marqué non lu, ou jamais ouvert et arrivé (ou changé) depuis le début du suivi.
    func nonLu(_ id: String, modifie: Date) -> Bool {
        if let v = marques[id] { return v < 0 }
        return modifie >= debut
    }

    /// La date de la dernière lecture dans md Viewer, sur l'un des appareils.
    func luLe(_ id: String) -> Date? {
        guard let v = marques[id], v > 0 else { return nil }
        return Date(timeIntervalSince1970: v)
    }

    // MARK: - Marquer

    func marquerLu(_ id: String) { marquer([id], lu: true) }
    func marquerNonLu(_ id: String) { marquer([id], lu: false) }

    func marquer(_ ids: [String], lu: Bool) {
        guard !ids.isEmpty else { return }
        let t = Date().timeIntervalSince1970
        var m = marques
        for id in ids { m[id] = lu ? t : -t }
        marques = m
        enregistrer()
    }

    /// Le document affiché dans le lecteur : lu, s'il est du coffre.
    func noterLecture(de url: URL) {
        let client = ModeCoffre.courant == .client
        Task {
            let racine = client ? nil : await VaultStore.partage.racineHorsFil()
            let id = await Task.detached(priority: .utility) {
                Self.identifiant(de: url, racine: racine, client: client)
            }.value
            if let id { marquerLu(id) }
        }
    }

    /// L'identifiant du panneau « Fichiers du coffre » d'un fichier : un document du coffre, un
    /// document analysé, ou — sur un appareil relié — la copie reçue du Mac. Nil hors du coffre.
    nonisolated static func identifiant(de url: URL, racine: URL?, client: Bool) -> String? {
        let p = url.cheminSansDisque
        func sous(_ dossier: URL) -> String? {
            let d = dossier.cheminSansDisque
            guard p.hasPrefix(d + "/") else { return nil }
            let r = String(p.dropFirst(d.count + 1))
            return r.isEmpty ? nil : r
        }
        if client {
            guard let r = sous(ClientMac.dossierCache) else { return nil }
            if r.hasPrefix("coffre/") { return "coffre:" + r.dropFirst("coffre/".count) }
            if r.hasPrefix("analyse/") { return "analyse:" + r.dropFirst("analyse/".count) }
            return nil
        }
        if let r = sous(RangementDocuments.dossierAnalyses()) { return "analyse:" + r }
        if let racine, let r = sous(racine) {
            // L'identifiant de `VaultReport` : « sous-dossier/nom », « /nom » à la racine.
            return "coffre:" + (r as NSString).deletingLastPathComponent + "/" + (r as NSString).lastPathComponent
        }
        return nil
    }

    // MARK: - Garder

    private func fusionner(_ d: [String: Any]?, enregistrerSiChange: Bool = true) {
        guard let d else { return }
        var change = false
        if let t = d["debut"] as? Double {
            let autre = Date(timeIntervalSince1970: t)
            if autre < debut { debut = autre; change = true }
        }
        if let lu = d["marques"] as? [String: Any] {
            var m = marques
            for (id, valeur) in lu {
                guard let v = (valeur as? NSNumber)?.doubleValue else { continue }
                if let ici = m[id], abs(ici) >= abs(v) { continue }
                m[id] = v
                change = true
            }
            if change { marques = m }
        }
        if change && enregistrerSiChange { enregistrer() }
    }

    private func enregistrer() {
        if marques.count > maxMarques {
            let gardees = marques.sorted { abs($0.value) > abs($1.value) }.prefix(maxMarques)
            marques = Dictionary(uniqueKeysWithValues: gardees.map { ($0.key, $0.value) })
        }
        let d: [String: Any] = ["debut": debut.timeIntervalSince1970, "marques": marques]
        UserDefaults.standard.set(d, forKey: cle)
        store.set(d, forKey: cle)
    }
}
