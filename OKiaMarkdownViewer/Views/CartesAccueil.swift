import SwiftUI
import CryptoKit
import ImageIO
import UniformTypeIdentifiers

/// L'accueil en cartes : une grille, chaque carte avec la vignette de son document, à la place des
/// lignes (1.4, Patrick, 28/10/2026 : « sur Mac, un affichage plus spectaculaire avec des
/// thumbnails de document », puis « aussi sur iPhone petit écran »). Les sections, leurs
/// intitulés et leurs menus restent ceux de la liste ; la liste revient aux tailles de texte
/// d'accessibilité.
extension EnvironmentValues {
    @Entry var accueilEnGrille = false
}

/// Ce qu'une carte montre d'un document : sa première image, sinon son titre et ses premières
/// lignes ; et d'où il vient.
struct ApercuDocument {
    enum Origine: String, Codable {
        case web, pdf, word, powerpoint, analyse

        var libelle: String {
            switch self {
            case .web:        return tr("Fiche web")
            case .pdf:        return "PDF"
            case .word:       return "Word"
            case .powerpoint: return "PowerPoint"
            case .analyse:    return tr("Analyse")
            }
        }
        var symbole: String {
            switch self {
            case .web:        return "safari"
            case .pdf:        return "doc.richtext"
            case .word:       return "doc.text"
            case .powerpoint: return "rectangle.on.rectangle"
            case .analyse:    return "sparkle.magnifyingglass"
            }
        }
    }

    var image: UIImage?
    var titre: String
    var extrait: String
    var origine: Origine?
    /// La clé de ses annotations (`IdentiteDocument.cle`) : la marque « annoté » la cherche.
    var cleAnnotations: String?
    /// Sa clé d'avant la 1.5, quand le document a des commentaires (`IdentiteDocument.cleAncienne`) :
    /// ses annotations y restent tant qu'il n'a pas été rouvert.
    var cleAncienne: String?

    /// L'extrait tel que la carte le montre : le Markdown en ligne rendu (gras, italique, code,
    /// barré). Un extrait d'avant la 1.7, d'un seul tenant, montre au moins ses cases dessinées.
    /// 1.7 : un bloc de code ou un prompt, entre ses clôtures, en chasse fixe et en couleurs
    /// (`ColorationExtrait`), à la taille `police`.
    static func texteExtrait(_ e: String, police: CGFloat = 12) -> AttributedString {
        ColorationExtrait.extrait(e, police: police, enLigne: texteEnLigne)
    }

    private static func texteEnLigne(_ e: String) -> AttributedString {
        var t = e
        if !t.contains("\n") {
            t = t.replacingOccurrences(of: "[ ] ", with: "☐ ").replacingOccurrences(of: "[x] ", with: "☑ ")
                .replacingOccurrences(of: "[X] ", with: "☑ ")
        }
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: t, options: options)) ?? AttributedString(t)
    }
}

extension Notification.Name {
    /// 1.7 : l'aperçu d'un document a été refait (`ApercusDocuments.renouveler`) ; `cles` dans
    /// `userInfo`.
    static let okiaApercuRenouvele = Notification.Name("okiaApercuRenouvele")
}

/// Les aperçus, calculés hors du fil principal et gardés : en mémoire, et sur le disque (le dossier
/// des caches, une fiche et une vignette par chemin). La fiche garde la date de modification du
/// document : un document qui change est relu, et sa vignette remplace l'ancienne. Un document
/// qu'on ne peut pas lire — un partage réseau déconnecté — garde sa dernière vignette (Patrick,
/// 18/11/2026 : « Est-ce que on conserve les vignettes en cache », puis « Corrige »).
@MainActor
final class ApercusDocuments {
    static let partage = ApercusDocuments()
    private var memoire: [String: ApercuDocument] = [:]
    /// Le document de chaque carte, pour la redessiner d'emblée : la grille recrée les cartes qui
    /// sortent de l'écran et reviennent, et chacune repartait vide le temps d'un aller-retour
    /// (Patrick, 13/11/2026 : « ça colle un peu dans la navigation dans la liste des fichiers »).
    private var parCarte: [String: String] = [:]

    /// 1.7 : un document que l'éditeur vient d'enregistrer. Son aperçu se refait tout de suite, et sa
    /// carte se redessine : la mémoire gardait l'ancien tant que l'app tournait (Patrick, 8/12/2026 :
    /// « La vignette du document modifié doit être mise à jour »).
    func renouveler(_ url: URL, racine: URL?) {
        var cles = [url.path]
        if let id = ClientMac.idDuCache(url) { cles.append("id:" + id) }
        let toutes = cles
        Task {
            let a = await Task.detached(priority: .utility) { () -> ApercuDocument? in
                guard let a = Self.relire(url, racine: racine) else { return nil }
                if let i = a.image { for cle in toutes { await Cadrage.calculer(i, cle: cle) } }
                return a
            }.value
            guard let a else { return }
            for cle in toutes { memoire[cle] = a }
            NotificationCenter.default.post(name: .okiaApercuRenouvele, object: nil, userInfo: ["cles": toutes])
        }
    }

    /// 1.7 — Des documents du coffre changés depuis la dernière lecture de sa liste : écrits par un
    /// assistant (MCP), un autre appareil, un autre éditeur. Ceux dont une carte a déjà un aperçu le
    /// refont ; les autres le calculeront quand leur carte paraîtra (Patrick, 13/12/2026 : « il faut
    /// rafraîchir plus rapidement les vignettes sur le Mac » — la mémoire gardait l'ancienne vignette
    /// jusqu'au lancement suivant).
    func renouvelerChanges(_ urls: [URL], racine: URL?) {
        for u in urls where memoire[u.path] != nil { renouveler(u, racine: racine) }
    }

    /// 1.7, appareil relié : des aperçus reçus du Mac. Une carte déjà dessinée gardait l'ancien —
    /// ou le titre seul, quand le Mac n'avait pas encore fait le sien — jusqu'au lancement suivant
    /// (Patrick, 10/12/2026 : « L'illustration n'apparaît pas dans la vignette »). Ceux qu'une carte
    /// a déjà demandés sont relus dans la base, et leurs cartes se redessinent.
    func renouveler(ids: [String]) {
        let anciens = ids.compactMap { id in memoire["id:" + id].map { (id, $0.titre) } }
        guard !anciens.isEmpty else { return }
        for (id, _) in anciens { memoire["id:" + id] = nil }
        Task {
            for (id, titre) in anciens { _ = await apercu(id: id, nom: titre) }
            NotificationCenter.default.post(name: .okiaApercuRenouvele, object: nil,
                                            userInfo: ["cles": anciens.map { "id:" + $0.0 }])
        }
    }

    /// L'aperçu gardé en mémoire sous cette clé (un chemin, ou « id: » et l'identifiant du Mac).
    func enMemoire(_ cle: String) -> ApercuDocument? { memoire[cle] }

    /// L'aperçu d'un document tel qu'il est sur le disque, sans passer par les caches.
    nonisolated private static func relire(_ url: URL, racine: URL?) -> ApercuDocument? {
        let fichier = url.startAccessingSecurityScopedResource()
        let coffre = racine.flatMap { r in
            url.standardizedFileURL.path.hasPrefix(r.standardizedFileURL.path + "/") && r.startAccessingSecurityScopedResource() ? r : nil
        }
        defer {
            if fichier { url.stopAccessingSecurityScopedResource() }
            coffre?.stopAccessingSecurityScopedResource()
        }
        guard let donnees = try? Data(contentsOf: url), let texte = String(data: donnees, encoding: .utf8) else { return nil }
        var a = lire(texte, nom: url.deletingPathExtension().lastPathComponent)
        a.cleAnnotations = IdentiteDocument.cle(fichier: url, octets: donnees)
        a.cleAncienne = IdentiteDocument.cleAncienne(fichier: url, octets: donnees)
        if let source = premiereImage(texte, dossier: url.deletingLastPathComponent()),
           let image = charger(source).flatMap({ reduire($0) }) {
            a.image = prete(image)
        }
        return a
    }

    /// L'aperçu déjà calculé pour cette carte, sans attendre.
    func connu(carte: String) -> (apercu: ApercuDocument, chemin: String)? {
        guard let chemin = parCarte[carte], let a = memoire[chemin] else { return nil }
        return (a, chemin)
    }

    /// `portee` : l'URL dont il faut ouvrir l'accès (le signet d'un récent, la racine du coffre).
    func apercu(_ url: URL, portee: URL?, carte: String? = nil) async -> ApercuDocument {
        // 1.6, appareil client : un récent est la copie d'un document du Mac — son aperçu est dans
        // la base sous l'identifiant du document (Patrick, 30/11/2026 : « je n'ai plus de vignette »).
        if let id = ClientMac.idDuCache(url) {
            return await apercu(id: id, nom: url.deletingPathExtension().lastPathComponent, carte: carte)
        }
        // Un récent d'avant (le même coffre, lu alors sur le disque) : l'aperçu du document du Mac
        // qui porte son nom.
        if ModeCoffre.courant == .client, let id = ClientMac.partage.idPourNomDeFichier(url.lastPathComponent) {
            return await apercu(id: id, nom: url.deletingPathExtension().lastPathComponent, carte: carte)
        }
        let cle = url.path
        if let carte { parCarte[carte] = cle }
        if let a = memoire[cle] { return a }
        // Le cadrage de la vignette avec elle, hors du fil principal (`Cadrage`).
        let client = ModeCoffre.courant == .client
        let a = await Task.detached(priority: .utility) {
            // 1.6 : l'aperçu que la lecture du coffre a rangé dans la base locale, s'il est à jour.
            if let a = Self.depuisLaBase(url, portee: portee) { return a }
            // Libéré dans iCloud : l'aperçu de la base, même d'une version précédente, sinon le nom
            // seul — calculer l'aperçu rapatrierait le fichier entier, pour une carte.
            if Self.libere(url, portee: portee) {
                return Self.depuisLaBase(url, portee: portee, quelleQueSoitLaDate: true)
                    ?? ApercuDocument(image: nil, titre: url.deletingPathExtension().lastPathComponent, extrait: "", origine: nil)
            }
            // Un appareil client ne lit pas le coffre sur le disque : sans aperçu reçu du Mac, celui
            // que le cache de l'app a gardé de l'ancien mode. Un document qui n'est pas du coffre (ouvert
            // depuis Fichiers, déjà sur l'appareil) se lit comme ailleurs : sa carte n'avait que son
            // nom (Patrick, 10/12/2026, le comparatif fornews : « L'illustration n'apparaît pas dans la
            // vignette »).
            if client, let a = Self.depuisAncienCache(url) { return a }
            if client, Self.duCoffreSurLeDisque(url) {
                return ApercuDocument(image: nil, titre: url.deletingPathExtension().lastPathComponent, extrait: "", origine: nil)
            }
            let a = Self.calculer(url, portee: portee)
            if let i = a.image { await Cadrage.calculer(i, cle: cle) }
            return a
        }.value
        memoire[cle] = a
        return a
    }

    /// Appareil client : un fichier du coffre gardé sur l'appareil (celui d'avant le mode relié), ou
    /// une copie des caches de l'app. Ceux-là ne se lisent pas pour une carte ; les autres, oui.
    nonisolated private static func duCoffreSurLeDisque(_ url: URL) -> Bool {
        let p = url.standardizedFileURL.resolvingSymlinksInPath().path
        if p.contains("/Caches/CoffreDuMac/") { return true }
        guard let r = RangementDocuments.racineCoffre()?.standardizedFileURL.resolvingSymlinksInPath().path else { return false }
        return p.hasPrefix(r + "/")
    }

    /// 1.6, appareil client : l'aperçu gardé dans le cache de l'app (« Vignettes-2 ») tel quel, sans
    /// relire le document ni vérifier sa date — le client ne touche pas au disque du coffre.
    nonisolated private static func depuisAncienCache(_ url: URL) -> ApercuDocument? {
        let empreinte = SHA256.hash(data: Data(url.path.utf8)).map { String(format: "%02x", $0) }.joined()
        guard let fiche = dossierCache?.appendingPathComponent(empreinte + ".json"),
              let d = try? Data(contentsOf: fiche), let f = try? JSONDecoder().decode(Fiche.self, from: d) else { return nil }
        let image = f.image ? dossierCache.flatMap { UIImage(contentsOfFile: $0.appendingPathComponent(empreinte + ".jpg").path) }.map { prete($0) } : nil
        return ApercuDocument(image: image, titre: f.titre, extrait: f.extrait, origine: f.origine,
                              cleAnnotations: f.cle, cleAncienne: f.cleAncienne)
    }

    /// 1.6, appareil client : l'aperçu reçu du Mac, rangé dans la base sous l'identifiant du
    /// document (`ClientMac`) ; sans aperçu, le nom seul. Rien ne se lit sur le disque.
    func apercu(id: String, nom: String, carte: String? = nil) async -> ApercuDocument {
        let cle = "id:" + id
        if let carte { parCarte[carte] = cle }
        if let a = memoire[cle] { return a }
        let a = await Task.detached(priority: .utility) { () -> ApercuDocument in
            guard let g = BaseCoffre.partage.apercu(id: id) else {
                return ApercuDocument(image: nil, titre: nom, extrait: "", origine: nil)
            }
            let image = g.image.flatMap { UIImage(data: $0) }.map { Self.prete($0) }
            if image != nil, let c = g.cadre { Cadrage.poser(c, cle: cle) }
            return ApercuDocument(image: image, titre: g.titre, extrait: g.extrait,
                                  origine: g.origine.flatMap(ApercuDocument.Origine.init(rawValue:)),
                                  cleAnnotations: g.cle, cleAncienne: g.cleAncienne)
        }.value
        memoire[cle] = a
        return a
    }

    /// Un document changé : son aperçu en mémoire ne vaut plus.
    func oublier(chemin: String) {
        memoire[chemin] = nil
    }

    /// Tout oublier (la base régénérée).
    func toutOublier() {
        memoire = [:]
        parCarte = [:]
    }

    // MARK: Dans la base locale (1.6)

    /// Le fichier est resté dans iCloud (libéré par l'appareil) : le lire le rapatrierait.
    nonisolated private static func libere(_ url: URL, portee: URL?) -> Bool {
        let acces = portee?.startAccessingSecurityScopedResource() ?? false
        defer { if acces { portee?.stopAccessingSecurityScopedResource() } }
        return RechercheCoffre.resteDansICloud(url)
    }

    /// L'aperçu de la base, si le document n'a pas changé depuis (ou ne répond pas : un partage
    /// déconnecté garde son dernier aperçu). Sa vignette est déjà réduite : elle se décode vite.
    nonisolated private static func depuisLaBase(_ url: URL, portee: URL?, quelleQueSoitLaDate: Bool = false) -> ApercuDocument? {
        guard BaseCoffre.partage.disponible, let g = BaseCoffre.partage.apercu(chemin: url.path) else { return nil }
        if !quelleQueSoitLaDate {
            let acces = portee?.startAccessingSecurityScopedResource() ?? false
            defer { if acces { portee?.stopAccessingSecurityScopedResource() } }
            let modif = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)?
                .timeIntervalSince1970
            guard modif.map({ abs($0 - g.modif) < Date.toleranceModification }) ?? true else { return nil }
            // Un extrait d'une autre forme (avant la 1.7) : le document est relu.
            guard g.forme == formeExtrait || modif == nil else { return nil }
        }
        let image = g.image.flatMap { UIImage(data: $0) }.map(prete)
        if image != nil, let c = g.cadre { Cadrage.poser(c, cle: url.path) }
        return ApercuDocument(image: image, titre: g.titre, extrait: g.extrait,
                              origine: g.origine.flatMap(ApercuDocument.Origine.init(rawValue:)),
                              cleAnnotations: g.cle, cleAncienne: g.cleAncienne)
    }

    /// Calcule l'aperçu d'un document lu par la recherche du coffre et le range dans la base : à la
    /// détection d'un fichier nouveau ou modifié, pas à l'affichage de sa carte (Patrick,
    /// 30/11/2026 : « stocker un thumbnail de la vignette de chaque fichier dans la base au moment
    /// de la détection d'un fichier modifié, afin d'accélérer l'affichage de la liste »). La
    /// vignette : 600 pixels de large au plus, en HEIC de qualité 0,4 (une photo très détaillée, 39 Ko ;
    /// la plupart, bien moins) — la base doit rester légère.
    nonisolated static func rangerDansLaBase(id: String, url: URL, portee: URL?) async {
        let acces = portee?.startAccessingSecurityScopedResource() ?? false
        defer { if acces { portee?.stopAccessingSecurityScopedResource() } }
        // Libéré dans iCloud depuis sa lecture : le lire le rapatrierait. Il attendra son retour.
        if RechercheCoffre.resteDansICloud(url) { return }
        guard let modif = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)?
                .timeIntervalSince1970,
              let donnees = try? Data(contentsOf: url), let texte = String(data: donnees, encoding: .utf8) else { return }
        let nom = url.deletingPathExtension().lastPathComponent
        let a = lire(texte, nom: nom)
        var image: Data?
        var cadre: CGPoint?
        if let source = premiereImage(texte, dossier: url.deletingLastPathComponent()),
           let reduite = charger(source).flatMap({ reduire($0, largeur: 600, echelle: 1) }) {
            image = heic(reduite, qualite: 0.4) ?? reduite.jpegData(compressionQuality: 0.5)
            if let image, let lue = UIImage(data: image) {
                let p = await Cadrage.calculer(prete(lue), cle: url.path)
                if p != Cadrage.parDefaut { cadre = p }
            }
        }
        BaseCoffre.partage.enregistrerApercu(id: id, chemin: url.path, BaseCoffre.Apercu(
            modif: modif, titre: a.titre, extrait: a.extrait, origine: a.origine?.rawValue,
            cle: IdentiteDocument.cle(fichier: url, octets: donnees),
            cleAncienne: IdentiteDocument.cleAncienne(fichier: url, octets: donnees),
            image: image, cadre: cadre, forme: formeExtrait))
        let chemin = url.path
        await MainActor.run { ApercusDocuments.partage.oublier(chemin: chemin) }
    }

    private struct Fiche: Codable {
        var titre: String; var extrait: String; var origine: ApercuDocument.Origine?; var image: Bool
        /// Absente des fiches d'avant la marque « annoté » (B135) : calculée une fois, puis gardée.
        var cle: String?
        var cleAncienne: String?
        /// La règle de la clé : 2 depuis la 1.5, où les commentaires ne comptent plus. Absente,
        /// la clé gardée est à recalculer.
        var regle: Int?
        /// La date de modification du document lu (secondes depuis 1970).
        var modif: Double?
        /// La forme de l'extrait (`formeExtrait`) ; absente avant la 1.7.
        var forme: Int?
        /// Vrai depuis que les images SVG font une vignette (1.6). Une fiche sans image et sans
        /// cette marque est relue une fois : son document a peut-être une couverture SVG.
        var svg: Bool?
    }

    nonisolated private static var caches: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
    }

    /// « Vignettes-2 » : une fiche par chemin. « Vignettes », l'ancien dossier, en avait une par
    /// chemin et date de modification, jamais effacée ; `menage()` le retire.
    nonisolated private static var dossierCache: URL? {
        guard let d = caches?.appendingPathComponent("Vignettes-2", isDirectory: true) else { return nil }
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    /// Une vignette qu'aucune carte n'a montrée depuis ce temps est effacée : son document a été
    /// supprimé, déplacé ou renommé.
    nonisolated static let dureeOubli: TimeInterval = 60 * 24 * 3600

    /// Au lancement, hors du fil principal : l'ancien dossier, puis les vignettes oubliées.
    nonisolated static func menage() {
        let fm = FileManager.default
        if let ancien = caches?.appendingPathComponent("Vignettes", isDirectory: true),
           fm.fileExists(atPath: ancien.path) {
            try? fm.removeItem(at: ancien)
        }
        guard let d = dossierCache,
              let fichiers = try? fm.contentsOfDirectory(at: d, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        let limite = Date().addingTimeInterval(-dureeOubli)
        for f in fichiers where f.pathExtension == "json" {
            guard let vue = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
                  vue < limite else { continue }
            try? fm.removeItem(at: f)
            try? fm.removeItem(at: f.deletingPathExtension().appendingPathExtension("jpg"))
        }
    }

    /// Une fiche lue reste « vue » : sa date est rafraîchie, au plus une fois par jour.
    nonisolated private static func marquerVue(_ fiche: URL) {
        let vue = (try? fiche.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
        guard Date().timeIntervalSince(vue) > 24 * 3600 else { return }
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: fiche.path)
    }

    nonisolated private static func calculer(_ url: URL, portee: URL?) -> ApercuDocument {
        let acces = portee?.startAccessingSecurityScopedResource() ?? false
        defer { if acces { portee?.stopAccessingSecurityScopedResource() } }
        let nom = url.deletingPathExtension().lastPathComponent
        // Nil : le document ne répond pas (un partage déconnecté) — la fiche gardée vaut alors.
        let modif = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)?
            .timeIntervalSince1970
        let empreinte = SHA256.hash(data: Data(url.path.utf8)).map { String(format: "%02x", $0) }.joined()
        let fiche = dossierCache?.appendingPathComponent(empreinte + ".json")
        let vignette = dossierCache?.appendingPathComponent(empreinte + ".jpg")
        if let fiche, let d = try? Data(contentsOf: fiche), var f = try? JSONDecoder().decode(Fiche.self, from: d),
           modif == nil || f.modif == modif, f.image || f.svg == true || modif == nil,
           f.forme == Self.formeExtrait || modif == nil {
            marquerVue(fiche)
            let image = f.image ? vignette.flatMap { UIImage(contentsOfFile: $0.path) }.map(prete) : nil
            if f.cle == nil || f.regle != 2, let donnees = try? Data(contentsOf: url) {
                f.cle = IdentiteDocument.cle(fichier: url, octets: donnees)
                f.cleAncienne = IdentiteDocument.cleAncienne(fichier: url, octets: donnees)
                f.regle = 2
                if let d = try? JSONEncoder().encode(f) { try? d.write(to: fiche) }
            }
            return ApercuDocument(image: image, titre: f.titre, extrait: f.extrait, origine: f.origine,
                                  cleAnnotations: f.cle, cleAncienne: f.cleAncienne)
        }
        // Un document encore dans iCloud (pas téléchargé) : son nom seul. La vignette d'une version
        // précédente est retirée : elle ne correspond plus.
        if let vignette { try? FileManager.default.removeItem(at: vignette) }
        guard let donnees = try? Data(contentsOf: url), let texte = String(data: donnees, encoding: .utf8) else {
            return ApercuDocument(image: nil, titre: nom, extrait: "", origine: nil)
        }
        var a = lire(texte, nom: nom)
        a.cleAnnotations = IdentiteDocument.cle(fichier: url, octets: donnees)
        a.cleAncienne = IdentiteDocument.cleAncienne(fichier: url, octets: donnees)
        if let source = premiereImage(texte, dossier: url.deletingLastPathComponent()),
           let image = charger(source).flatMap({ reduire($0) }) {
            a.image = prete(image)
            if let vignette, let jpeg = image.jpegData(compressionQuality: 0.78) { try? jpeg.write(to: vignette) }
        }
        if let fiche, let d = try? JSONEncoder().encode(Fiche(titre: a.titre, extrait: a.extrait, origine: a.origine, image: a.image != nil, cle: a.cleAnnotations,
                                                                 cleAncienne: a.cleAncienne, regle: 2, modif: modif, forme: Self.formeExtrait, svg: true)) {
            try? d.write(to: fiche)
        }
        return a
    }

    /// Le titre (en-tête YAML, sinon premier titre, sinon le nom), les premières lignes de texte, et
    /// l'origine (le fichier importé, l'adresse d'une page web, un rapport d'analyse).
    nonisolated private static func lire(_ texte: String, nom: String) -> ApercuDocument {
        var corps = Substring(texte)
        var entete: [String: String] = [:]
        if corps.hasPrefix("---\n"), let fin = corps.dropFirst(4).range(of: "\n---") {
            for ligne in corps[corps.index(corps.startIndex, offsetBy: 4)..<fin.lowerBound].split(separator: "\n") {
                guard let deux = ligne.firstIndex(of: ":") else { continue }
                let cle = ligne[..<deux].trimmingCharacters(in: .whitespaces).lowercased()
                let valeur = ligne[ligne.index(after: deux)...].trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
                entete[cle] = valeur
            }
            corps = corps[fin.upperBound...]
        }
        var titre = entete["titre"] ?? entete["title"] ?? ""
        // 1.7 : un document prompt se montre tel qu'il s'écrit, coloré comme un langage (Patrick,
        // 13/12/2026) : rubriques, balises, variables ; sans ses commentaires, notes pour soi.
        if entete["type"]?.lowercased() == "prompt" {
            return lirePrompt(String(corps.prefix(8000)), titre: titre, nom: nom)
        }
        // Les balises HTML d'abord, même sur plusieurs lignes (les en-têtes des revues de presse) ;
        // pas dans les blocs de code, que la vignette garde (1.7).
        let debut = sansBalises(String(corps.prefix(8000)))
        // 1.7 : un en-tête resté « Sans titre » (« Nouveau document ») ne cache pas le titre `#` que
        // le texte a reçu (Patrick, 8/12/2026 : « Je vois toujours sans titre alors qu'il y en a un »).
        if EditionDocument.estNomParDefaut(titre, defaut: "Sans titre") { titre = "" }
        // 1.7 : l'extrait suit le document rendu, pas son code (Patrick, 8/12/2026 : « La vignette
        // doit être calculée sur le document pas sur le code markdown ») — une ligne par paragraphe
        // ou élément, les puces, les cases et les numéros dessinés, le gras et l'italique gardés en
        // Markdown en ligne (`texteExtrait` les rend).
        var lignes: [String] = []
        var total = 0
        var dansBloc = false
        // Les numéros du rendu : une liste numérotée compte à partir de son premier numéro, quels
        // que soient les suivants (« 1. 1. 1. » s'affiche 1, 2, 3). Un numéro par niveau.
        var suivant: [Int: Int] = [:]
        var apresVide = false
        // 1.7 : les deux premiers blocs de code, huit lignes chacun, entre leurs clôtures.
        var blocGarde = false, blocsGardes = 0, lignesDuBloc = 0
        for brute in debut.components(separatedBy: "\n") {
            let l = brute.trimmingCharacters(in: .whitespaces)
            if l.hasPrefix("```") || l.hasPrefix("~~~") {
                if dansBloc {
                    if blocGarde { lignes.append("```"); blocGarde = false }
                } else if blocsGardes < 2, let langage = ColorationExtrait.langage(cloture: l) {
                    lignes.append("```" + langage); blocGarde = true; blocsGardes += 1; lignesDuBloc = 0
                }
                dansBloc.toggle(); continue
            }
            if blocGarde {
                lignesDuBloc += 1
                guard lignesDuBloc <= 8 else { continue }
                let ligne = brute.replacingOccurrences(of: "\t", with: "  ")
                    .replacingOccurrences(of: #"\s+$"#, with: "", options: .regularExpression)
                lignes.append(ligne); total += ligne.count
                continue
            }
            if l.isEmpty { apresVide = true; continue }
            defer { apresVide = false }
            if dansBloc || l.hasPrefix("|") { continue }
            // Une définition de lien, un trait de séparation ou le soulignement d'un titre.
            if l.range(of: #"^\[[^\]]*\]:|^[-*_=]{3,}$"#, options: .regularExpression) != nil { continue }
            if l.hasPrefix("#") {
                suivant = [:]
                let t = l.drop(while: { $0 == "#" || $0 == " " }).description
                if titre.isEmpty { titre = t; continue }
                if let p = propreEnLigne(t), !p.isEmpty { lignes.append("**" + p + "**"); total += p.count }
            } else {
                let niveau = min(3, (brute.prefix { $0 == " " || $0 == "\t" }.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }) / 2)
                let retrait = String(repeating: "  ", count: niveau)
                var marque = "", reste = l
                // Un paragraphe sans retrait après une ligne vide termine les listes.
                if apresVide, niveau == 0, l.range(of: #"^([-*+]|\d{1,9}[.)])( |$)"#, options: .regularExpression) == nil {
                    suivant = [:]
                }
                if let m = l.range(of: #"^[-*+] \[[ xX]\] "#, options: .regularExpression) {
                    marque = l[m].contains(" ] ") ? "☐ " : "☑ "
                    reste = String(l[m.upperBound...])
                } else if let m = l.range(of: #"^[-*+] "#, options: .regularExpression) {
                    marque = "• "; reste = String(l[m.upperBound...])
                    suivant[niveau] = nil
                } else if let m = l.range(of: #"^\d{1,9}[.)]( |$)"#, options: .regularExpression) {
                    let ecrit = Int(l[m].prefix { $0.isNumber }) ?? 1
                    let numero = suivant[niveau] ?? ecrit
                    suivant[niveau] = numero + 1
                    suivant = suivant.filter { $0.key <= niveau }
                    marque = "\(numero). "; reste = String(l[m.upperBound...])
                } else if let m = l.range(of: #"^(> ?)+"#, options: .regularExpression) {
                    marque = "│ "; reste = String(l[m.upperBound...])
                }
                guard let p = propreEnLigne(reste), p.count >= (marque.isEmpty ? 3 : 1) else { continue }
                lignes.append(retrait + marque + p)
                total += p.count + marque.count
            }
            // 1.7 : de quoi remplir une grande vignette (`TailleAccueil.lisible`).
            if total > 1100 { break }
        }
        let source = (entete["source"] ?? "").lowercased()
        let origine: ApercuDocument.Origine? =
            source.hasSuffix(".pdf") ? .pdf
            : source.hasSuffix(".docx") ? .word
            : source.hasSuffix(".pptx") ? .powerpoint
            : entete["url"] != nil ? .web
            : nom.hasSuffix(" — " + tr("analyse")) || nom.hasSuffix(" — analyse") ? .analyse
            : nil
        if blocGarde { lignes.append("```") }
        var extrait = lignes.joined(separator: "\n")
        if extrait.count > 1400 { extrait = String(extrait.prefix(1400)) }
        return ApercuDocument(image: nil, titre: titre.isEmpty ? nom : titre, extrait: extrait, origine: origine)
    }

    /// Le texte sans ses balises HTML, sauf dans les blocs de code : une balise y est du code.
    nonisolated private static func sansBalises(_ texte: String) -> String {
        guard let re = try? NSRegularExpression(pattern: #"^[ \t]*(```|~~~)[^\n]*\n[\s\S]*?(?:^[ \t]*\1[^\n]*$|\z)"#,
                                                options: [.anchorsMatchLines]) else { return texte }
        let ns = texte as NSString
        var sortie = "", dernier = 0
        func hors(_ r: NSRange) -> String {
            ns.substring(with: r).replacingOccurrences(of: #"<[^>]*>"#, with: "\n", options: .regularExpression)
        }
        for m in re.matches(in: texte, range: NSRange(location: 0, length: ns.length)) {
            sortie += hors(NSRange(location: dernier, length: m.range.location - dernier)) + ns.substring(with: m.range)
            dernier = NSMaxRange(m.range)
        }
        return sortie + hors(NSRange(location: dernier, length: ns.length - dernier))
    }

    /// L'extrait d'un document prompt : ses lignes telles qu'elles s'écrivent, en ```prompt, sans
    /// commentaires ni lignes vides ; le titre `#` devient celui de la carte.
    nonisolated private static func lirePrompt(_ corps: String, titre entete: String, nom: String) -> ApercuDocument {
        var titre = entete
        let sansNotes = corps.replacingOccurrences(of: #"<!--[\s\S]*?-->"#, with: "", options: .regularExpression)
        var lignes: [String] = [], total = 0
        for brute in sansNotes.components(separatedBy: "\n") {
            let l = brute.replacingOccurrences(of: "\t", with: "  ")
                .replacingOccurrences(of: #"\s+$"#, with: "", options: .regularExpression)
            guard !l.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
            if l.hasPrefix("# ") {
                let t = String(l.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                if titre.isEmpty { titre = t; continue }
                if t == titre { continue }
            }
            lignes.append(l); total += l.count
            if total > 1100 { break }
        }
        var extrait = lignes.joined(separator: "\n")
        if extrait.count > 1400 { extrait = String(extrait.prefix(1400)) }
        return ApercuDocument(image: nil, titre: titre.isEmpty ? nom : titre,
                              extrait: extrait.isEmpty ? "" : "```prompt\n" + extrait + "\n```", origine: nil)
    }

    /// Le texte d'une ligne, sans les images ni les adresses des liens ; gras, italique, code et
    /// barré restent en Markdown en ligne. Nil : rien à montrer.
    nonisolated private static func propreEnLigne(_ l: String) -> String? {
        let p = l.replacingOccurrences(of: #"!\[[^\]]*\](\([^)]*\)|\[[^\]]*\])"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\[\[[^\]|]+\|([^\]]+)\]\]"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"\[\[([^\]]+)\]\]"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"\[([^\]]+)\](\([^)]*\)|\[[^\]]*\])"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        return p.isEmpty ? nil : p
    }

    /// La forme de l'extrait : 2 depuis la 1.7 (une ligne par élément, marques dessinées), 3 avec les
    /// numéros du rendu, 4 quand un en-tête « Sans titre » laisse la place au titre `#`, 5 quand il
    /// s'allonge pour les grandes vignettes, 6 quand il garde le code et les prompts, colorés. Un aperçu
    /// gardé d'une autre forme est refait.
    nonisolated static let formeExtrait = 6

    /// La première image du document : une balise HTML, une image Markdown en ligne ou par référence.
    nonisolated private static func premiereImage(_ texte: String, dossier: URL) -> String? {
        let motifs = [#"<img\b[^>]*\bsrc="([^"]+)""#, #"!\[[^\]\n]*\]\(([^)\s]+)"#, #"!\[[^\]\n]*\]\[([^\]\n]+)\]"#]
        var meilleur: (position: Int, valeur: String, reference: Bool)?
        let ns = texte as NSString
        for (k, m) in motifs.enumerated() {
            guard let re = try? NSRegularExpression(pattern: m),
                  let r = re.firstMatch(in: texte, range: NSRange(location: 0, length: ns.length)) else { continue }
            if meilleur == nil || r.range.location < meilleur!.position {
                meilleur = (r.range.location, ns.substring(with: r.range(at: 1)), k == 2)
            }
        }
        // Un SVG écrit en clair dans le document (une couverture dessinée par un assistant qui
        // n'a pas pu l'encoder) : par simple recherche, comme les images embarquées.
        let svg = ns.range(of: "<svg", options: .caseInsensitive)
        if svg.location != NSNotFound, meilleur == nil || svg.location < meilleur!.position {
            let apres = svg.location
            let fin = ns.range(of: "</svg>", options: .caseInsensitive, range: NSRange(location: apres, length: ns.length - apres))
            if fin.location != NSNotFound {
                let code = ns.substring(with: NSRange(location: apres, length: fin.location + fin.length - apres))
                return "data:image/svg+xml;base64," + Data(code.utf8).base64EncodedString()
            }
        }
        guard var valeur = meilleur?.valeur else { return nil }
        if meilleur?.reference == true {
            // La définition, par simple recherche : une image embarquée tient sur une ligne de plusieurs
            // centaines de milliers de caractères, qu'une expression régulière ne parcourt pas.
            let debut = ns.range(of: "\n[" + valeur + "]:", options: .caseInsensitive)
            guard debut.location != NSNotFound else { return nil }
            let apres = debut.location + debut.length
            let fin = ns.range(of: "\n", range: NSRange(location: apres, length: ns.length - apres)).location
            valeur = ns.substring(with: NSRange(location: apres, length: (fin == NSNotFound ? ns.length : fin) - apres))
                .trimmingCharacters(in: .whitespaces)
            if let espace = valeur.firstIndex(of: " ") { valeur = String(valeur[..<espace]) }
        }
        if valeur.hasPrefix("data:") || valeur.hasPrefix("http") { return valeur }
        return dossier.appendingPathComponent(valeur.removingPercentEncoding ?? valeur).absoluteString
    }

    nonisolated private static func charger(_ source: String) -> UIImage? {
        // Une image SVG : `UIImage` ne la décode pas, WebKit la dessine (`RenduSVG`).
        if source.lowercased().hasPrefix("data:image/svg") { return RenduSVG.imageEnAttente(source) }
        if source.hasPrefix("data:"), let virgule = source.firstIndex(of: ",") {
            return Data(base64Encoded: String(source[source.index(after: virgule)...]), options: .ignoreUnknownCharacters)
                .flatMap(UIImage.init(data:))
        }
        guard let url = URL(string: source) else { return nil }
        let estSVG = url.pathExtension.lowercased() == "svg"
        if url.isFileURL {
            if estSVG, let d = try? Data(contentsOf: url) {
                return RenduSVG.imageEnAttente("data:image/svg+xml;base64," + d.base64EncodedString())
            }
            return UIImage(contentsOfFile: url.path)
        }
        // Une image d'une page web : celle que le lecteur chargerait aussi. Huit secondes au plus.
        var requete = URLRequest(url: url, timeoutInterval: 8)
        requete.setValue("image/*", forHTTPHeaderField: "Accept")
        let fin = DispatchSemaphore(value: 0)
        var resultat: UIImage?
        var svg: Data?
        URLSession.shared.dataTask(with: requete) { d, reponse, _ in
            let type = (reponse as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Type")?.lowercased() ?? ""
            if estSVG || type.contains("svg") { svg = d } else { resultat = d.flatMap(UIImage.init(data:)) }
            fin.signal()
        }.resume()
        _ = fin.wait(timeout: .now() + 9)
        if let svg { return RenduSVG.imageEnAttente("data:image/svg+xml;base64," + svg.base64EncodedString()) }
        return resultat
    }

    /// L'image prête à dessiner : décodée ici, hors du fil principal, et à la taille d'une carte
    /// (720 pixels de large, une carte de 240 points sur un écran 3x). `UIImage(contentsOfFile:)` ne
    /// décode qu'au premier affichage, sur le fil principal, en pleine taille : chaque carte qui
    /// entrait à l'écran faisait accrocher le défilement.
    nonisolated private static func prete(_ image: UIImage) -> UIImage {
        let w = image.size.width * image.scale, h = image.size.height * image.scale
        guard w > 0, h > 0 else { return image }
        let k = min(1, 720 / w)
        return image.preparingThumbnail(of: CGSize(width: (w * k).rounded(), height: (h * k).rounded()))
            ?? image.preparingForDisplay() ?? image
    }

    /// En HEIC (deux fois plus léger qu'en JPEG à qualité égale) ; nil si l'appareil ne sait pas.
    nonisolated private static func heic(_ image: UIImage, qualite: Double) -> Data? {
        guard let cg = image.cgImage else { return nil }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.heic.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, cg, [kCGImageDestinationLossyCompressionQuality: qualite] as CFDictionary)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }

    /// La vignette : 640 points de large au plus ; une icône (moins de 120 points) n'en est pas une.
    nonisolated private static func reduire(_ image: UIImage, largeur: CGFloat = 640, echelle: CGFloat = 2) -> UIImage? {
        let w = image.size.width, h = image.size.height
        guard w >= 120, h >= 80 else { return nil }
        let k = min(1, largeur / w)
        // Des dimensions paires : le codeur HEIC laissait des lignes grises au bord d'une hauteur
        // impaire.
        let taille = CGSize(width: (w * k / 2).rounded() * 2, height: (h * k / 2).rounded() * 2)
        let format = UIGraphicsImageRendererFormat()
        format.scale = echelle
        return UIGraphicsImageRenderer(size: taille, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: taille)) }
    }
}

/// La taille de l'accueil sur Mac, réglée par les boutons − et + de la barre, ou ⌘− et ⌘+
/// (Patrick, 29/10/2026 : « sur Mac, des boutons + − pour agrandir l'affichage ou le rétrécir ») :
/// les cartes et leur texte. Sur iPhone et iPad, la taille du texte du système suffit.
/// 1.7 : la taille des vignettes, sur tous les appareils (Patrick, 13/12/2026 : « agrandir ou
/// rétrécir la taille des vignettes de document dans la page principale ou les listes de
/// fichiers. La taille choisie est persistée sur l'appareil ») — jusque-là sur Mac seulement.
/// `UserDefaults` de l'appareil, jamais iCloud : un iPhone et un Mac n'ont pas la même place.
/// Les boutons − et +, ⌘− et ⌘+ sur Mac ; le pincement, et « Taille des vignettes » dans un menu.
enum TailleAccueil {
    static let cle = "okia.accueil.taille"
    /// Les crans, de 70 % à 200 % ; 1 est la taille d'origine.
    static let crans: [Double] = [0.7, 0.85, 1, 1.2, 1.45, 1.7, 2]
    /// La liste des fichiers du coffre : la vignette de ses lignes, de 44 points à 176.
    static let cleListe = "okia.fichiers.taille"
    static let cransListe: [Double] = [1, 1.75, 2.75, 4]

    /// À partir de ce cran, une carte montre le texte du document, de quoi le lire (Patrick,
    /// 13/12/2026 : « On devrait pouvoir lire le contenu du document avec une grande vignette ») ;
    /// une carte illustrée garde son image en haut.
    static let lisible = 1.45

    static var surMac: Bool {
        #if targetEnvironment(macCatalyst)
        return true
        #else
        return ProcessInfo.processInfo.isiOSAppOnMac
        #endif
    }

    /// Le cran voisin, plus grand ou plus petit ; le même au bout de l'échelle.
    static func voisin(de t: Double, plus: Bool, crans: [Double] = TailleAccueil.crans) -> Double {
        let i = crans.indices.min { abs(crans[$0] - t) < abs(crans[$1] - t) } ?? 0
        return crans[min(max(i + (plus ? 1 : -1), 0), crans.count - 1)]
    }

    /// Le pincement : écarter les doigts agrandit d'un cran, les rapprocher réduit.
    /// (Voir aussi `ReglageTailleVignettes`, le réglage des menus.)
    static func pincement(_ taille: Binding<Double>, crans: [Double] = TailleAccueil.crans) -> some Gesture {
        MagnifyGesture(minimumScaleDelta: 0.08).onEnded { v in
            guard abs(v.magnification - 1) > 0.12 else { return }
            withAnimation(.snappy) {
                taille.wrappedValue = voisin(de: taille.wrappedValue, plus: v.magnification > 1, crans: crans)
            }
        }
    }

    /// Le texte suit les cartes, sans aller jusqu'aux tailles d'accessibilité : l'accueil y passe
    /// en liste.
    static func texte(_ t: Double) -> DynamicTypeSize {
        switch t {
        case ..<0.8:  return .small
        case ..<0.95: return .medium
        case ..<1.1:  return .large
        case ..<1.3:  return .xLarge
        case ..<1.6:  return .xxLarge
        default:      return .xxxLarge
        }
    }
}

/// La grille d'une section de l'accueil : des cartes de 190 à 260 points, autant que la largeur
/// en admet ; sur iPhone (et le Duo replié), de 140 à 220 points, deux par rangée au moins. À la
/// taille choisie (`TailleAccueil`).
/// Hors d'une `List` (voir `EmptyStateView.body`), sur le fond groupé de l'accueil.
struct GrilleCartes<Contenu: View>: View {
    @Environment(\.horizontalSizeClass) private var tailleHorizontale
    @AppStorage(TailleAccueil.cle) private var taille = 1.0
    @ViewBuilder var contenu: () -> Contenu

    var body: some View {
        let etroit = tailleHorizontale == .compact
        let k = taille
        LazyVGrid(columns: [GridItem(.adaptive(minimum: (etroit ? 140 : 190) * k, maximum: (etroit ? 220 : 260) * k),
                                     spacing: (etroit ? 14 : 20) * k, alignment: .top)],
                  alignment: .leading, spacing: (etroit ? 18 : 24) * k, content: contenu)
            .padding(EdgeInsets(top: 14, leading: 4, bottom: 18, trailing: 4))
    }
}

/// Le bandeau « Repris récemment » : les cartes des dernières consultations sur une rangée qu'on
/// fait défiler de côté, plus petites que celles du coffre, sur un fond teinté.
struct BandeauRepris<Contenu: View>: View {
    @Environment(\.horizontalSizeClass) private var tailleHorizontale
    @AppStorage(TailleAccueil.cle) private var taille = 1.0
    @ViewBuilder var contenu: () -> Contenu
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    var body: some View {
        let etroit = tailleHorizontale == .compact
        let largeur = (etroit ? 128 : 168) * taille
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: (etroit ? 12 : 16) * taille) {
                // Chaque carte à sa hauteur : une mention sur deux lignes rapetissait la vignette.
                contenu().frame(width: largeur).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 18)
        }
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(orange.opacity(0.07)))
        .padding(EdgeInsets(top: 8, leading: 0, bottom: 14, trailing: 0))
    }
}

extension View {
    /// L'en-tête d'une section de l'accueil. En cartes, l'accueil n'est plus une `List`, qui
    /// mettait ses en-têtes en forme : on reprend sa forme, en retrait des cartes.
    func enTeteAccueil() -> some View { modifier(EnTeteAccueil()) }

    /// Une ligne de l'accueil qui n'est pas une carte (choisir le coffre, coffre vide) : en cartes,
    /// le fond arrondi qu'elle avait dans la liste.
    func ligneAccueil() -> some View { modifier(LigneAccueil()) }
}

private struct EnTeteAccueil: ViewModifier {
    @Environment(\.accueilEnGrille) private var enGrille

    func body(content: Content) -> some View {
        if enGrille {
            // Pas de `foregroundStyle` ici : il ôterait aux boutons de l'en-tête (dossier, réglages du
            // coffre) la couleur de l'app ; chaque texte d'en-tête porte le sien.
            content
                .font(.headline)
                .padding(.horizontal, 17)
                .padding(.top, 28)
                .padding(.bottom, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            content
        }
    }
}

private struct LigneAccueil: ViewModifier {
    @Environment(\.accueilEnGrille) private var enGrille

    func body(content: Content) -> some View {
        if enGrille {
            content
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(uiColor: .secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .padding(.top, 8)
        } else {
            content
        }
    }
}

/// Une carte de l'accueil : la vignette (ou, sans image, le titre et les premières lignes du
/// document), son origine, son nom et sa date.
struct CarteDocument<Menu: View>: View {
    let nom: String
    let mention: String
    /// Le document et l'URL dont il faut ouvrir l'accès ; nil pour un rapport distant.
    var resoudre: () async -> (url: URL, portee: URL?)?
    var action: () -> Void
    @ViewBuilder var menu: () -> Menu

    /// 1.6, appareil client : l'identifiant du document du Mac, dont l'aperçu est dans la base.
    var apercuID: String?
    /// 1.6 : pas encore lu (`LecturesCoffre`) — une pastille orange devant le titre.
    var nonLu = false
    /// 1.7, appareil relié : pas encore de copie ici (sans réseau, il ne s'ouvre pas), ou gardé hors
    /// connexion à la demande — une petite marque en haut à droite de la vignette.
    var sansCopie = false
    var garde = false
    /// 1.7, bandeau « Repris récemment » : d'où le document a été ouvert — le coffre, ou hors du
    /// coffre (Fichiers, le web).
    var origine: (symbole: String, texte: String)?

    @State private var apercu: ApercuDocument?
    /// La clé du cadrage de la vignette : le chemin du document.
    @State private var cleCadrage = ""
    @AppStorage(TailleAccueil.cle) private var taille = 1.0

    init(nom: String, mention: String, apercuID: String? = nil, nonLu: Bool = false,
         sansCopie: Bool = false, garde: Bool = false, origine: (symbole: String, texte: String)? = nil,
         resoudre: @escaping () async -> (url: URL, portee: URL?)? = { nil },
         action: @escaping () -> Void, @ViewBuilder menu: @escaping () -> Menu) {
        self.nom = nom
        self.mention = mention
        self.apercuID = apercuID
        self.nonLu = nonLu
        self.sansCopie = sansCopie
        self.garde = garde
        self.origine = origine
        self.resoudre = resoudre
        self.action = action
        self.menu = menu
        // Une carte recréée par la grille retrouve d'emblée son aperçu.
        if let c = ApercusDocuments.partage.connu(carte: nom + "|" + mention) {
            _apercu = State(initialValue: c.apercu)
            _cleCadrage = State(initialValue: c.chemin)
        }
    }
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    /// 1.7 : un fichier resté « Sans titre » (ou « Untitled »…) alors que le document a un titre
    /// (Patrick, 8/12/2026 : « Je vois toujours sans titre alors qu'il y en a un ») : la carte dit
    /// le titre. Le fichier, lui, n'est renommé qu'à la sortie de l'éditeur.
    private var nomAffiche: String {
        guard EditionDocument.estNomParDefaut(nom, defaut: tr("Sans titre")),
              let t = apercu?.titre.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty,
              !EditionDocument.estNomParDefaut(t, defaut: tr("Sans titre")) else { return nom }
        return t
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                vignette
                    .frame(maxWidth: .infinity)
                    .aspectRatio(4 / 3, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.primary.opacity(0.08)))
                    .overlay(alignment: .topLeading) { badge }
                    .overlay(alignment: .topTrailing) { MarqueHorsConnexion(sansCopie: sansCopie, garde: garde).padding(6) }
                    .overlay(alignment: .bottomTrailing) { MarqueAnnotee(cle: apercu?.cleAnnotations, cleAncienne: apercu?.cleAncienne, surVignette: true) }
                    // La provenance, en petite icône de verre en bas à gauche de la vignette (Patrick,
                    // 15/12/2026 : « on conservera uniquement la petite icône en liquid glass »).
                    .overlay(alignment: .bottomLeading) {
                        if let origine {
                            Image(systemName: origine.symbole)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.primary)
                                .frame(width: 26, height: 26)
                                .glassEffect(.regular, in: Circle())
                                .padding(6)
                                .accessibilityLabel(origine.texte)
                                .help(origine.texte)
                        }
                    }
                    // L'ombre d'une forme, pas du contenu : celle de l'image entière se recalculait à
                    // chaque image du défilement, pour chaque carte.
                    .background {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(uiColor: .secondarySystemGroupedBackground))
                            .shadow(color: .black.opacity(0.14), radius: 8, y: 4)
                    }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if nonLu {
                        Circle().fill(orange).frame(width: 8, height: 8)
                            .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                            .accessibilityLabel(tr("Non lu"))
                    }
                    Text(nomAffiche)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Text(mention)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu(menuItems: menu)
        // 1.7 : le document vient d'être enregistré dans l'éditeur — son nouvel aperçu.
        .onReceive(NotificationCenter.default.publisher(for: .okiaApercuRenouvele)) { n in
            guard let cles = n.userInfo?["cles"] as? [String], !cleCadrage.isEmpty, cles.contains(cleCadrage),
                  let a = ApercusDocuments.partage.enMemoire(cleCadrage) else { return }
            apercu = a
        }
        .task {
            if let apercuID {
                guard apercu == nil else { return }
                cleCadrage = "id:" + apercuID
                apercu = await ApercusDocuments.partage.apercu(id: apercuID, nom: nom, carte: nom + "|" + mention)
                return
            }
            guard apercu == nil, let (url, portee) = await resoudre() else { return }
            cleCadrage = url.path
            apercu = await ApercusDocuments.partage.apercu(url, portee: portee, carte: nom + "|" + mention)
        }
    }

    @ViewBuilder private var vignette: some View {
        VignetteContenu(apercu: apercu, nom: nom, cle: cleCadrage, police: PapierDocument.police(carte: taille),
                        lisible: taille >= TailleAccueil.lisible, retraitBadge: apercu?.origine != nil)
    }

    @ViewBuilder private var badge: some View {
        if let o = apercu?.origine {
            // Pas un `Label` : dans une liste, il réserve à l'icône la colonne des lignes, et le
            // mot partait loin de son icône.
            HStack(spacing: 4) {
                Image(systemName: o.symbole)
                Text(o.libelle)
            }
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(8)
        }
    }
}

/// La vignette d'un document, sur une carte ou au début d'une ligne : son image, ou son papier (le
/// titre et le début du texte). `lisible` : une grande vignette, où le texte se lit — sous l'image
/// quand il y en a une.
struct VignetteContenu: View {
    let apercu: ApercuDocument?
    let nom: String
    let cle: String
    /// La taille du texte du papier.
    let police: CGFloat
    var lisible = false
    /// La place du badge d'origine (« Fiche web », « PDF ») en haut à gauche.
    var retraitBadge = false

    var body: some View {
        let extrait = apercu?.extrait ?? ""
        if let image = apercu?.image {
            if lisible, !extrait.isEmpty {
                GeometryReader { g in
                    VStack(spacing: 0) {
                        Color.clear.overlay(ImageRecadree(image: image, cle: cle))
                            .frame(height: g.size.height * 0.42)
                            .clipped()
                        PapierDocument(titre: apercu?.titre ?? nom, extrait: extrait, police: police,
                                       lisible: true, retrait: 0, avecTitre: true)
                    }
                }
            } else {
                Color.clear.overlay(ImageRecadree(image: image, cle: cle))
            }
        } else {
            PapierDocument(titre: apercu?.titre ?? nom, extrait: extrait, police: police,
                           lisible: lisible, retrait: retraitBadge ? 22 : 0, avecTitre: true)
        }
    }
}

/// Le document sur papier : son titre et ses premières lignes, rendus. Grand, le texte remplit la
/// vignette et s'efface en bas, comme une page qui continue.
struct PapierDocument: View {
    let titre: String
    let extrait: String
    let police: CGFloat
    var lisible = false
    var retrait: CGFloat = 0
    var avecTitre = true
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    /// La taille du texte d'une carte au cran `k` : 10,5 points à la taille d'origine, 15 au double.
    static func police(carte k: Double) -> CGFloat { CGFloat(10.5 + (k - 1) * 4.5) }

    /// L'extrait sans sa première ligne quand elle redit le titre déjà affiché au-dessus.
    static func sansTitre(_ extrait: String, titre: String) -> String {
        let lignes = extrait.components(separatedBy: "\n")
        guard let premiere = lignes.first else { return extrait }
        let nu = { (t: String) in t.replacingOccurrences(of: "*", with: "")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .filter { $0.isLetter || $0.isNumber } }
        guard !nu(titre).isEmpty, nu(premiere) == nu(titre) else { return extrait }
        return lignes.dropFirst().joined(separator: "\n")
    }

    var body: some View {
        // Le texte en surimpression du papier : sa hauteur ne pèse pas sur la carte, il est coupé
        // à son bord (en `ZStack`, un texte entier agrandissait sa carte).
        LinearGradient(colors: [orange.opacity(0.16), Color(uiColor: .secondarySystemGroupedBackground)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay { Color.clear.overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: police * 0.55) {
                    if avecTitre {
                        Text(titre)
                            .font(.system(size: police * 1.6, weight: .bold, design: .serif))
                            .foregroundStyle(.primary)
                            .lineLimit(lisible ? 2 : 3)
                            // Un long mot dans une petite vignette : un peu plus petit, plutôt que
                            // coupé en deux (« Comprendr / e », Patrick, 15/12/2026).
                            .minimumScaleFactor(0.7)
                    }
                    let corps = avecTitre ? Self.sansTitre(extrait, titre: titre) : extrait
                    if !corps.isEmpty {
                        Text(ApercuDocument.texteExtrait(corps, police: police))
                            .font(.system(size: police))
                            .lineSpacing(lisible ? police * 0.18 : 0)
                            .foregroundStyle(lisible ? AnyShapeStyle(.primary.opacity(0.78)) : AnyShapeStyle(.secondary))
                            .lineLimit(lisible ? nil : 6)
                    }
                }
                .padding(.horizontal, police * 1.15)
                .padding(.top, police * 1.15 + retrait)
                .fixedSize(horizontal: false, vertical: true)
            }
            .clipped()
            // Grand : le texte va jusqu'en bas et s'efface, la page continue (le papier reste).
            .mask {
                if lisible {
                    LinearGradient(stops: [.init(color: .black, location: 0.8), .init(color: .clear, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                } else {
                    Color.black
                }
            } }
            .clipped()
    }
}

/// La marque « annoté » : le document porte des surlignages, des soulignements ou des notes
/// (Patrick, 30/10/2026 : « on devrait pouvoir savoir si des annotations ont été effectuées sur le
/// fichier »). Sur la vignette d'une carte, dans une pastille ; au bout d'une ligne, seule.
struct MarqueAnnotee: View {
    let cle: String?
    var cleAncienne: String? = nil
    var surVignette = false
    @ObservedObject private var annotes = DocumentsAnnotes.partage
    @ObservedObject private var loc = Localization.shared
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    var body: some View {
        if let cle, annotes.cles.contains(cle) || cleAncienne.map(annotes.cles.contains) == true {
            Image(systemName: "highlighter")
                .font(surVignette ? .caption.weight(.semibold) : .footnote)
                .foregroundStyle(orange)
                .padding(surVignette ? 7 : 0)
                .background { if surVignette { Circle().fill(.ultraThinMaterial) } }
                .padding(surVignette ? 8 : 0)
                .accessibilityLabel(tr("Annoté"))
        }
    }
}

/// La même marque au bout d'une ligne de l'accueil : la ligne ne calcule pas d'aperçu, la marque
/// le demande (il est gardé, la carte le retrouve).
struct MarqueAnnoteeLigne: View {
    var resoudre: () async -> (url: URL, portee: URL?)?
    @State private var cle: String?
    @State private var cleAncienne: String?

    var body: some View {
        MarqueAnnotee(cle: cle, cleAncienne: cleAncienne)
            .task {
                guard cle == nil, let (url, portee) = await resoudre() else { return }
                let a = await ApercusDocuments.partage.apercu(url, portee: portee)
                cle = a.cleAnnotations
                cleAncienne = a.cleAncienne
            }
    }
}

/// 1.7 — La taille des vignettes dans un menu (l'accueil, la liste des fichiers) : la plus petite,
/// un cran de moins, un cran de plus, la plus grande (Patrick, 13/12/2026 : « Pour la taille on
/// ajoute 2 options : min et max »). − et + gardent le menu ouvert : plusieurs crans d'affilée sans
/// le rouvrir ; les extrêmes le ferment.
struct ReglageTailleVignettes: View {
    @Binding var taille: Double
    var crans: [Double] = TailleAccueil.crans

    var body: some View {
        ControlGroup {
            Button { regler(crans.first!) } label: {
                Label(tr("Vignettes les plus petites"), systemImage: "square.grid.3x3")
            }
            .disabled(taille <= crans.first!)
            Button { regler(TailleAccueil.voisin(de: taille, plus: false, crans: crans)) } label: {
                Label(tr("Réduire les vignettes"), systemImage: "minus.magnifyingglass")
            }
            .disabled(taille <= crans.first!)
            .menuActionDismissBehavior(.disabled)
            Button { regler(TailleAccueil.voisin(de: taille, plus: true, crans: crans)) } label: {
                Label(tr("Agrandir les vignettes"), systemImage: "plus.magnifyingglass")
            }
            .disabled(taille >= crans.last!)
            .menuActionDismissBehavior(.disabled)
            Button { regler(crans.last!) } label: {
                Label(tr("Vignettes les plus grandes"), systemImage: "square")
            }
            .disabled(taille >= crans.last!)
        } label: {
            Label(tr("Taille des vignettes"), systemImage: "square.grid.2x2")
        }
        .controlGroupStyle(.compactMenu)
    }

    private func regler(_ t: Double) {
        withAnimation(.snappy) { taille = t }
    }
}


/// 1.7, appareil relié : la marque d'une carte. Une flèche : pas encore de copie ici, le document
/// ne s'ouvre pas sans réseau (Patrick, 15/12/2026 : savoir avant de couper le réseau). Une
/// punaise : gardé hors connexion à la demande. Rien : la copie est là.
struct MarqueHorsConnexion: View {
    let sansCopie: Bool
    let garde: Bool

    var body: some View {
        if sansCopie || garde {
            Image(systemName: sansCopie ? "arrow.down.circle" : "pin.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(sansCopie ? Color.secondary : Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255))
                .padding(5)
                .background(.regularMaterial, in: Circle())
                .accessibilityLabel(sansCopie ? tr("Pas encore lisible sans réseau") : tr("Gardé hors connexion"))
                .help(sansCopie ? tr("Pas encore lisible sans réseau") : tr("Gardé hors connexion"))
        }
    }
}
