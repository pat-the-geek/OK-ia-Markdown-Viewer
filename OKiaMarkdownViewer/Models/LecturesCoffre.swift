import Combine
import Foundation

/// 1.6 — lu, non lu (Patrick, 4/12/2026 : « peut-on gérer quand un document a été lu, affiché avec
/// un signe s'il n'a pas été lu, pouvoir filtrer les non lus et afficher ces informations dans le
/// panel du fichier »).
///
/// Une marque par document, sous l'identifiant du panneau « Fichiers du coffre »
/// (`coffre:sous-dossier/nom`, `analyse:…`) : positive, la date de la dernière lecture ; négative,
/// « marqué comme non lu » à cette date.
///
/// **Une marque appartient à un coffre, pas au compte** (Patrick : « Attention. Le coffre n'est pas
/// forcément dans iCloud »). Chaque marque est rangée sous l'**espace** de son coffre :
/// - `icloud:` + le chemin dans iCloud Drive — le même coffre sur tous les appareils du compte ;
/// - `reseau:` + le nom du partage — le même partage choisi sur le Mac et sur l'iPhone, comme le
///   reconnaît déjà `CoffrePartage` ;
/// - `appareil:` + cet appareil + le chemin — un dossier local : ses marques ne valent qu'ici ;
/// - sur un appareil relié, l'espace du coffre **de son Mac**, que le Mac donne
///   (`mdviewer_app_changes`, `reading_spaces`) : lu sur l'iPhone relié, lu sur le Mac.
///
/// Les marques voyagent par le stockage clé-valeur d'iCloud (celui du compte, quel que soit
/// l'endroit du coffre) : deux appareils ne mélangent jamais deux coffres, puisque chacun ne lit
/// que l'espace du sien. La marque la plus récente l'emporte.
///
/// Un document sans marque est **non lu s'il est arrivé ou a changé depuis le début du suivi** :
/// le jour où la 1.6 s'installe, le coffre entier n'apparaît pas d'un coup en non lu — seuls les
/// nouveaux rapports le sont.
@MainActor
final class LecturesCoffre: ObservableObject {
    static let partage = LecturesCoffre()

    /// espace, séparateur, identifiant → secondes depuis 1970 ; négatif : marqué non lu.
    @Published private(set) var marques: [String: Double] = [:]
    /// Le début du suivi : un document plus ancien, jamais ouvert, compte pour lu.
    @Published private(set) var debut = Date()
    /// L'espace du coffre de cet appareil, et celui de ses documents analysés.
    @Published private(set) var espaceCoffre: String?
    @Published private(set) var espaceAnalyses: String?
    /// Sur un appareil relié : les espaces du coffre du Mac (`coffre`, `analyse`).
    @Published private(set) var espacesDuMac: [String: String]

    private let cle = "okia.lectures"
    private let cleEspacesDuMac = "okia.lectures.espacesDuMac"
    private let store = NSUbiquitousKeyValueStore.default
    /// Le stockage clé-valeur d'iCloud est borné à 1 Mo : au-delà, les plus anciennes marques s'en vont.
    private let maxMarques = 5000
    /// Entre l'espace et l'identifiant : un caractère qu'aucun chemin ne porte.
    private static let separateur = "\u{1F}"
    private var suivi: AnyCancellable?

    private init() {
        espacesDuMac = UserDefaults.standard.dictionary(forKey: cleEspacesDuMac) as? [String: String] ?? [:]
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
        // Le coffre choisi, changé ou renommé (le vrai nom d'un partage arrive après) : son espace.
        // `$folderName` parle avant d'écrire : l'espace se calcule après, hors du fil.
        suivi = VaultStore.partage.$folderName.sink { [weak self] _ in self?.actualiserEspaces() }
    }

    // MARK: - Lire

    /// Non lu : marqué non lu, ou jamais ouvert et arrivé (ou changé) depuis le début du suivi.
    /// Faux tant que le coffre n'est pas connu.
    func nonLu(_ id: String, modifie: Date) -> Bool {
        guard let k = cle(id) else { return false }
        if let v = marques[k] { return v < 0 }
        return modifie >= debut
    }

    /// La date de la dernière lecture dans md Viewer, sur l'un des appareils.
    func luLe(_ id: String) -> Date? {
        guard let k = cle(id), let v = marques[k], v > 0 else { return nil }
        return Date(timeIntervalSince1970: v)
    }

    // MARK: - Marquer

    func marquerLu(_ id: String) { marquer([id], lu: true) }
    func marquerNonLu(_ id: String) { marquer([id], lu: false) }

    func marquer(_ ids: [String], lu: Bool) {
        let cles = ids.compactMap(cle)
        guard !cles.isEmpty else { return }
        let t = Date().timeIntervalSince1970
        var m = marques
        for k in cles { m[k] = lu ? t : -t }
        marques = m
        enregistrer()
    }

    /// Le document affiché dans le lecteur : lu, s'il est du coffre.
    func noterLecture(de url: URL) {
        Task { if let id = await identifiant(pour: url) { marquerLu(id) } }
    }

    /// L'identifiant d'un fichier affiché, calculé hors du fil principal. Nil hors du coffre.
    func identifiant(pour url: URL) async -> String? {
        let client = ModeCoffre.courant == .client
        let racine = client ? nil : await VaultStore.partage.racineHorsFil()
        return await Task.detached(priority: .utility) {
            Self.identifiant(de: url, racine: racine, client: client)
        }.value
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

    // MARK: - Le coffre d'une marque

    /// L'espace d'un dossier : le même sur deux appareils seulement s'il s'agit du même coffre.
    nonisolated static func espace(de dossier: URL, reseau: Bool, nom: String?, appareil: String) -> String {
        let p = dossier.standardizedFileURL.path
        let e: String
        if let r = p.range(of: "/Mobile Documents/") {
            e = "icloud:" + p[r.upperBound...]
        } else if reseau, let nom, !nom.isEmpty {
            e = "reseau:" + nom
        } else {
            e = "appareil:" + appareil + ":" + dossier.cheminSansDisque
        }
        return e.precomposedStringWithCanonicalMapping
    }

    /// Recalcule l'espace du coffre et celui des documents analysés.
    func actualiserEspaces() {
        let appareil = CoffrePartage.idAppareil
        Task {
            let v = VaultStore.partage
            let racine = await v.racinePourVignettes()
            let reseau = v.reseau, nom = v.folderName
            let (ec, ea) = await Task.detached(priority: .utility) {
                (racine.map { Self.espace(de: $0, reseau: reseau, nom: nom, appareil: appareil) },
                 Self.espace(de: RangementDocuments.dossierAnalyses(), reseau: false, nom: nil, appareil: appareil))
            }.value
            if espaceCoffre != ec { espaceCoffre = ec }
            if espaceAnalyses != ea { espaceAnalyses = ea }
        }
    }

    /// Pour les appareils reliés à ce Mac : les espaces de son coffre.
    func espacesPourLesAppareils() -> [String: String] {
        var d: [String: String] = [:]
        d["coffre"] = espaceCoffre
        d["analyse"] = espaceAnalyses
        return d
    }

    /// Un appareil relié : les espaces que son Mac a donnés (vide : un autre Mac, pas encore connu).
    func adopterEspacesDuMac(_ d: [String: String]) {
        guard d != espacesDuMac else { return }
        espacesDuMac = d
        UserDefaults.standard.set(d, forKey: cleEspacesDuMac)
    }

    private func espace(pour id: String) -> String? {
        let analyse = id.hasPrefix("analyse:")
        if ModeCoffre.courant == .client {
            if let e = espacesDuMac[analyse ? "analyse" : "coffre"] { return e }
            // Un Mac d'un build plus ancien ne dit pas son espace : ses marques restent ici.
            guard let l = ClientMac.partage.lien else { return nil }
            return "mac:" + l.nomMac + (analyse ? ":analyses" : "")
        }
        return analyse ? espaceAnalyses : espaceCoffre
    }

    /// La clé d'un document : l'espace de son coffre, puis son identifiant. Nil tant que l'espace
    /// n'est pas connu. Aussi celle de sa position de lecture (`PositionsLecture`).
    func cle(_ id: String) -> String? {
        espace(pour: id).map { $0 + Self.separateur + id.precomposedStringWithCanonicalMapping }
    }

    // MARK: - Garder

    /// `{debut, espaces: {espace: {identifiant: date}}}` : l'espace n'est écrit qu'une fois.
    private func fusionner(_ d: [String: Any]?, enregistrerSiChange: Bool = true) {
        guard let d else { return }
        var change = false
        if let t = d["debut"] as? Double {
            let autre = Date(timeIntervalSince1970: t)
            if autre < debut { debut = autre; change = true }
        }
        if let espaces = d["espaces"] as? [String: Any] {
            var m = marques
            var changeMarques = false
            for (espace, contenu) in espaces {
                guard let lu = contenu as? [String: Any] else { continue }
                for (id, valeur) in lu {
                    guard let v = (valeur as? NSNumber)?.doubleValue else { continue }
                    let k = espace + Self.separateur + id
                    if let ici = m[k], abs(ici) >= abs(v) { continue }
                    m[k] = v
                    changeMarques = true
                }
            }
            if changeMarques { marques = m; change = true }
        }
        if change && enregistrerSiChange { enregistrer() }
    }

    private func enregistrer() {
        if marques.count > maxMarques {
            let gardees = marques.sorted { abs($0.value) > abs($1.value) }.prefix(maxMarques)
            marques = Dictionary(uniqueKeysWithValues: gardees.map { ($0.key, $0.value) })
        }
        var espaces: [String: [String: Double]] = [:]
        for (k, v) in marques {
            guard let r = k.range(of: Self.separateur) else { continue }
            espaces[String(k[..<r.lowerBound]), default: [:]][String(k[r.upperBound...])] = v
        }
        let d: [String: Any] = ["debut": debut.timeIntervalSince1970, "espaces": espaces]
        UserDefaults.standard.set(d, forKey: cle)
        store.set(d, forKey: cle)
    }
}
