import Foundation

/// 1.7 — reprendre la lecture là où on l'a laissée (Patrick, 13/12/2026 : « Est-ce qu'on peut
/// mémoriser l'emplacement de la dernière lecture dans le document … ? », « Cela me permet de
/// continuer une lecture »).
///
/// La position est celle que donne la page (`positionLecture` de render.js) : le début du texte
/// du paragraphe en haut de l'écran, son rang en secours, et la part déjà passée sous la barre. Elle
/// vaut donc sur tous les écrans — Duo, iPad, Mac — et survit à un document qui a changé.
///
/// Un document du coffre range sa position sous la clé de ses marques « lu / non lu »
/// (`LecturesCoffre.cle`) : l'espace de son coffre, puis son identifiant. Elle voyage par le
/// stockage clé-valeur d'iCloud comme elles — lu jusqu'ici sur l'iPhone, repris là sur le Mac — et
/// deux coffres ne se mélangent jamais. Un document hors du coffre garde la sienne sur cet appareil.
///
/// Lu jusqu'au bout, ou remonté tout en haut : la position s'efface (une marque vide, datée, pour
/// que l'effacement l'emporte aussi sur les autres appareils). La plus récente l'emporte.
@MainActor
final class PositionsLecture {
    static let partage = PositionsLecture()

    struct Position: Equatable {
        var texte: String
        var rang: Int
        var part: Double
        var date: Double
        /// Une marque vide : rien à reprendre.
        var vide: Bool { texte.isEmpty && rang == 0 && part == 0 }

        var pourLaPage: [String: Any] { ["texte": texte, "rang": rang, "part": part] }
    }

    /// Où ranger la position d'un document : la clé, et si elle voyage (document du coffre).
    struct Place: Equatable {
        let cle: String
        let partagee: Bool
    }

    private let clePartagee = "okia.positions"
    private let cleLocale = "okia.positions.locales"
    private let store = NSUbiquitousKeyValueStore.default
    /// Le stockage clé-valeur d'iCloud est borné à 1 Mo, et les marques « lu » y sont déjà : les
    /// positions des 200 documents lus le plus récemment, ici comme sur l'appareil.
    private let maxPositions = 200
    private var partagees: [String: Position] = [:]
    private var locales: [String: Position] = [:]

    private init() {
        locales = Self.lire(UserDefaults.standard.dictionary(forKey: cleLocale))
        partagees = Self.lire(UserDefaults.standard.dictionary(forKey: clePartagee))
        fusionner(store.dictionary(forKey: clePartagee))
        NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                                               object: store, queue: .main) { [weak self] note in
            let cles = note.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String] ?? []
            MainActor.assumeIsolated {
                guard let self, cles.isEmpty || cles.contains(self.clePartagee) else { return }
                self.fusionner(self.store.dictionary(forKey: self.clePartagee))
            }
        }
    }

    // MARK: - Lire, garder

    /// La place d'un fichier : sa clé du coffre, sinon son chemin sur cet appareil. L'espace du coffre
    /// se calcule juste après le lancement : un document ouvert avant l'attend (2 s au plus), sans
    /// quoi sa position se cherchait sous son chemin, et la lecture ne reprenait pas (vu au simulateur).
    func place(pour url: URL) async -> Place {
        if let id = await LecturesCoffre.partage.identifiant(pour: url) {
            for _ in 0..<20 {
                if let cle = LecturesCoffre.partage.cle(id) { return Place(cle: cle, partagee: true) }
                try? await Task.sleep(for: .milliseconds(100))
                if Task.isCancelled { break }
            }
        }
        return Place(cle: url.standardizedFileURL.path, partagee: false)
    }

    /// 1.7 — Les clés des documents du coffre dont une lecture est en cours (une position à reprendre,
    /// d'ici ou d'un autre appareil) : un appareil relié les télécharge avant les autres, pour les
    /// lire sans réseau (Patrick, 15/12/2026 : « on essaie de prendre les lectures en cours et les
    /// derniers fichiers du coffre »).
    func clesEnCours() -> Set<String> {
        Set(partagees.filter { !$0.value.vide }.keys)
    }

    /// La position à reprendre ; nil s'il n'y en a pas (jamais lu, lu jusqu'au bout, ou en haut).
    func position(_ place: Place) -> Position? {
        let p = place.partagee ? partagees[place.cle] : locales[place.cle]
        return p.flatMap { $0.vide ? nil : $0 }
    }

    /// Ce que la page envoie quand le défilement s'arrête.
    func noter(_ d: [String: Any], place: Place) {
        let debut = d["debut"] as? Bool ?? false, fin = d["fin"] as? Bool ?? false
        let t = Date().timeIntervalSince1970
        let p = (debut || fin)
            ? Position(texte: "", rang: 0, part: 0, date: t)
            : Position(texte: d["texte"] as? String ?? "",
                       rang: (d["rang"] as? NSNumber)?.intValue ?? 0,
                       part: (d["part"] as? NSNumber)?.doubleValue ?? 0,
                       date: t)
        let avant = place.partagee ? partagees[place.cle] : locales[place.cle]
        // Une marque vide sur un document jamais repris : rien à écrire.
        if p.vide && (avant == nil || avant!.vide) { return }
        if let avant, avant.texte == p.texte, avant.rang == p.rang, abs(avant.part - p.part) < 0.02 { return }
        if place.partagee {
            partagees[place.cle] = p
            enregistrer(partagees, cle: clePartagee, nuage: true)
        } else {
            locales[place.cle] = p
            enregistrer(locales, cle: cleLocale, nuage: false)
        }
    }

    // MARK: - Ranger

    private static func lire(_ d: [String: Any]?) -> [String: Position] {
        var r: [String: Position] = [:]
        for (k, v) in d ?? [:] {
            guard let e = v as? [String: Any], let date = (e["d"] as? NSNumber)?.doubleValue else { continue }
            r[k] = Position(texte: e["t"] as? String ?? "", rang: (e["r"] as? NSNumber)?.intValue ?? 0,
                            part: (e["p"] as? NSNumber)?.doubleValue ?? 0, date: date)
        }
        return r
    }

    private func fusionner(_ d: [String: Any]?) {
        var change = false
        for (k, p) in Self.lire(d) where (partagees[k]?.date ?? 0) < p.date {
            partagees[k] = p
            change = true
        }
        if change { enregistrer(partagees, cle: clePartagee, nuage: false) }
    }

    private func enregistrer(_ positions: [String: Position], cle: String, nuage: Bool) {
        var gardees = positions
        if gardees.count > maxPositions {
            gardees = Dictionary(uniqueKeysWithValues: positions.sorted { $0.value.date > $1.value.date }
                .prefix(maxPositions).map { ($0.key, $0.value) })
            if cle == clePartagee { partagees = gardees } else { locales = gardees }
        }
        let d: [String: Any] = gardees.mapValues { ["t": $0.texte, "r": $0.rang, "p": $0.part, "d": $0.date] }
        UserDefaults.standard.set(d, forKey: cle)
        if nuage { store.set(d, forKey: cle) }
    }
}
