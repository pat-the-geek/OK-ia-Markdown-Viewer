import Foundation
import OSLog
import SwiftUI

// 1.7 — L'éditeur de documents (TACHES-1.7.md, point 1 ; Patrick, 8/12/2026 : « Oui l'éditeur »).
//
// Le Markdown visible, avec l'aperçu à côté — pas un traitement de texte : un éditeur « tel quel »
// referait l'aller-retour Markdown → HTML → Markdown à chaque frappe et perdrait des tableaux, des
// blocs Mermaid, des cartes, des commentaires, des images `data:`. Le fichier reste celui qu'on a
// écrit.
//
// Ce qui ne s'édite pas en clair :
// - le bloc des annotations en fin de fichier : `MarkdownLoader` le retire déjà du texte, et
//   l'écriture le reporte (`AnnotationsIntegrees.reporter`) ;
// - l'en-tête YAML : mis de côté, il passe par la feuille « Propriétés » ;
// - les longues images `data:` des documents importés (des lignes de centaines de milliers de
//   caractères) : repliées en une marque « ⟦image 3⟧ », jamais affichées, jamais coupées par une
//   frappe, remises à leur place à l'enregistrement et dans l'aperçu.
//
// Pour tous (Patrick, 13/11/2026) : écrire un document ne demande pas l'option.

enum EditionDocument {
    /// Le document s'ouvre-t-il dans l'éditeur ? Un fichier Markdown hors de l'app (comme les notes
    /// de l'orateur), et pas la copie d'un document du Mac relié : écrite ici, elle n'irait pas au Mac.
    @MainActor
    static func modifiable(_ d: MarkdownDocument) -> Bool {
        guard NotesOrateur.modifiable(d), let u = d.sourceURL else { return false }
        // Un document du coffre du Mac, sur un appareil relié : sa copie s'écrit ici et part au Mac
        // (1.7). Pas un document analysé : il n'est pas dans le coffre.
        guard let id = ClientMac.idDuCache(u) else { return true }
        return id.hasPrefix("coffre:") && ModeCoffre.courant == .client
    }

    /// « Nouveau document » : un fichier dans `coffre md viewer/AAAA/MM/` du coffre, avec l'en-tête
    /// que décrit `AGENTS.md` (`titre`, `date`). Hors du fil principal : le coffre peut être sur un
    /// partage. Rend le fichier créé.
    /// `texte` : celui d'un modèle (1.7) ; sans lui, l'en-tête et le titre seuls.
    nonisolated static func creerDansCoffre(titre: String, texte: String? = nil) throws -> URL {
        guard let racine = RangementDocuments.racineCoffre() else { throw RangementDocuments.ErreurCoffre.aucun }
        let ouvert = racine.startAccessingSecurityScopedResource()
        defer { if ouvert { racine.stopAccessingSecurityScopedResource() } }
        var dossierExiste: ObjCBool = false
        guard FileManager.default.fileExists(atPath: racine.path, isDirectory: &dossierExiste), dossierExiste.boolValue
        else { throw RangementDocuments.ErreurCoffre.injoignable }
        let dossier = RangementDocuments.dossierDansCoffre(racine)
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        return try ecrireNouveau(texte ?? contenuNeuf(titre), dans: dossier, base: titre)
    }

    /// « Nouveau document » ailleurs (Patrick, 8/12/2026 : « on doit pouvoir indiquer où on le
    /// stocke ») : dans un dossier choisi dans Fichiers — iCloud Drive, Sur l'iPad, un partage, un
    /// fournisseur. Rend le fichier par son signet résolu : l'accès du dossier s'arrête ici, et
    /// l'éditeur doit pouvoir écrire le fichier ensuite.
    nonisolated static func creerDans(dossier: URL, titre: String, texte: String? = nil) throws -> URL {
        let ouvert = dossier.startAccessingSecurityScopedResource()
        defer { if ouvert { dossier.stopAccessingSecurityScopedResource() } }
        let u = try ecrireNouveau(texte ?? contenuNeuf(titre), dans: dossier, base: titre)
        var perime = false
        guard let signet = try? u.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil),
              let resolu = try? URL(resolvingBookmarkData: signet, options: [], relativeTo: nil, bookmarkDataIsStale: &perime)
        else { return u }
        return resolu
    }

    /// L'en-tête que décrit `AGENTS.md` (`titre`, `date`), puis le titre.
    nonisolated private static func contenuNeuf(_ titre: String) -> String {
        let jour = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withFullDate])
        return "---\ntitre: \(titre)\ndate: \(jour)\n---\n\n# \(titre)\n\n"
    }

    /// 1.7 : « Enregistrer comme modèle » (TACHES-1.7.md point 2) — le texte, sans annotations, dans
    /// `coffre md viewer/<Modèles>/` : il apparaît ensuite dans « Nouveau document », sous « Mes
    /// modèles ». Un modèle du même nom n'est pas écrasé (« nom 2.md »).
    nonisolated static func enregistrerCommeModele(texte: String, nom: String, dossierModeles: String) throws -> URL {
        guard let racine = RangementDocuments.racineCoffre() else { throw RangementDocuments.ErreurCoffre.aucun }
        let ouvert = racine.startAccessingSecurityScopedResource()
        defer { if ouvert { racine.stopAccessingSecurityScopedResource() } }
        var dossierExiste: ObjCBool = false
        guard FileManager.default.fileExists(atPath: racine.path, isDirectory: &dossierExiste), dossierExiste.boolValue
        else { throw RangementDocuments.ErreurCoffre.injoignable }
        let dossier = racine.appendingPathComponent(RangementDocuments.dossierDuCoffre, isDirectory: true)
            .appendingPathComponent(dossierModeles, isDirectory: true)
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        return try ecrireNouveau(AnnotationsIntegrees.sans(texte), dans: dossier, base: nom)
    }

    /// 1.7 : un « Sans titre » prend le nom de son titre (Patrick, 8/12/2026, capture du vrai Duo :
    /// la carte disait « It’s a mini mac », le nom dessous « Sans titre » — « Attention il y a un
    /// titre »). À la fermeture de l'éditeur, un fichier qui porte encore le nom donné par « Nouveau
    /// document » (« Sans titre », « Sans titre 2 », ou « Untitled ») est renommé d'après son en-tête
    /// `titre`, sinon son premier titre `#`. Un nom choisi par l'utilisateur n'est jamais touché ; un
    /// fichier du même nom n'est pas écrasé (« titre 2.md »). L'historique des versions suit le
    /// fichier. Rend la nouvelle adresse, ou nil si rien n'a changé.
    nonisolated static func renommerSelonTitre(_ u: URL, texte: String, defaut: String) -> URL? {
        let base = u.deletingPathExtension().lastPathComponent
        guard let titre = nomSelonTitre(base: base, texte: texte, defaut: defaut) else { return nil }
        let estDefaut: (String) -> Bool = { estNomParDefaut($0, defaut: defaut) }
        let parLesChamps = NomDepuisChamps.nomPourFichier(base: base, texte: texte, estDefaut: estDefaut) != nil

        // Renommer, c'est écrire dans le DOSSIER : l'accès au seul fichier (celui d'un récent) ne suffit
        // pas, contrairement à l'enregistrement. L'accès au coffre est donc ouvert dès que le fichier
        // y est, chemins comparés liens résolus (« /private/var » et « /var » sur iOS).
        let racine = RangementDocuments.racineCoffre()
        let coffre = racine.flatMap { r in
            Self.estDans(u, r) && r.startAccessingSecurityScopedResource() ? r : nil
        }
        defer { coffre?.stopAccessingSecurityScopedResource() }
        let propre = u.startAccessingSecurityScopedResource()
        defer { if propre { u.stopAccessingSecurityScopedResource() } }

        // 1.7 : nommé par ses champs, le document prend aussi ce nom pour titre (en-tête et premier
        // `#`). Relu du disque : les blocs de fin (annotations) restent tels quels.
        if parLesChamps, let lu = try? Data(contentsOf: u),
           let repris = NomDepuisChamps.titresRepris(MarkdownLoader.decode(lu), nom: titre, base: base, estDefaut: estDefaut) {
            var erreur: NSError?
            NSFileCoordinator().coordinate(writingItemAt: u, options: .forReplacing, error: &erreur) { v in
                try? Data(repris.utf8).write(to: v, options: .atomic)
            }
        }
        let dossier = u.deletingLastPathComponent()
        let ext = u.pathExtension.isEmpty ? "md" : u.pathExtension
        var cible = dossier.appendingPathComponent(titre + "." + ext, isDirectory: false)
        var n = 2
        while FileManager.default.fileExists(atPath: cible.path) {
            cible = dossier.appendingPathComponent("\(titre) \(n).\(ext)", isDirectory: false); n += 1
        }
        var erreurCoordination: NSError?
        var erreurDeplacement: Error?
        var deplace = false
        let coordination = NSFileCoordinator()
        coordination.coordinate(writingItemAt: u, options: .forMoving, writingItemAt: cible, options: .forReplacing,
                                error: &erreurCoordination) { a, b in
            do {
                try FileManager.default.moveItem(at: a, to: b)
                coordination.item(at: a, didMoveTo: b)
                deplace = true
            } catch { erreurDeplacement = error }
        }
        guard deplace, erreurCoordination == nil else {
            // Silencieux pour l'utilisateur (le document est enregistré), mais dit dans le journal.
            Logger(subsystem: "ch.ok-ia.markdownviewer", category: "renommage").error(
                "Renommage selon le titre impossible (coffre ouvert : \(coffre != nil, privacy: .public)) : \(String(describing: erreurCoordination ?? erreurDeplacement as NSError?), privacy: .public)")
            return nil
        }
        // L'historique des versions est rangé sous l'empreinte du chemin : il suit le fichier.
        let ancien = HistoriqueEdition.dossier(u), nouveau = HistoriqueEdition.dossier(cible)
        if FileManager.default.fileExists(atPath: ancien.path), !FileManager.default.fileExists(atPath: nouveau.path) {
            try? FileManager.default.moveItem(at: ancien, to: nouveau)
        }
        // 1.7 : la version lue suit le fichier (le bandeau « Depuis votre lecture… »).
        VersionsLues.suivre(de: u, vers: cible)
        // 1.7 : les appareils reliés au Mac suivent le nouveau nom (`RenommagesCoffre`).
        RenommagesCoffre.noter(de: u, vers: cible, racine: racine)
        return cible
    }

    /// `u` est dans le dossier `r` (ou plus bas), liens symboliques résolus des deux côtés.
    nonisolated static func estDans(_ u: URL, _ r: URL) -> Bool {
        let f = u.standardizedFileURL.resolvingSymlinksInPath().path
        let d = r.standardizedFileURL.resolvingSymlinksInPath().path
        return f.hasPrefix(d.hasSuffix("/") ? d : d + "/")
    }

    /// Le nom que prendrait un fichier nommé `base` (sans extension) d'après son titre : nil si son
    /// nom n'est pas celui de « Nouveau document », ou si le texte n'a pas d'autre titre.
    nonisolated static func nomSelonTitre(base: String, texte: String, defaut: String) -> String? {
        // 1.7 : un modèle qui dit `filename_from` (« {{Prénom}} {{Nom de famille}} ») nomme le
        // fichier d'après ses champs (`NomDepuisChamps`).
        if let n = NomDepuisChamps.nomPourFichier(base: base, texte: texte, estDefaut: { estNomParDefaut($0, defaut: defaut) }) {
            return n
        }
        guard estNomParDefaut(base, defaut: defaut) else { return nil }
        var f = CoffreExplique.Fiche(chemin: "", titre: "", date: nil, source: nil, etiquettes: [], modifie: 0)
        CoffreExplique.lireEntete(texte, dans: &f)
        var titre = nomDeFichier(f.titre)
        // L'en-tête dit encore « Sans titre » : le premier titre `#` du texte.
        if titre.isEmpty || estNomParDefaut(titre, defaut: defaut) { titre = nomDeFichier(premierTitre(texte) ?? "") }
        guard !titre.isEmpty, !estNomParDefaut(titre, defaut: defaut) else { return nil }
        return titre
    }

    /// Le premier titre `#` d'un texte, hors de l'en-tête YAML et des blocs de code.
    nonisolated static func premierTitre(_ texte: String) -> String? {
        var lignes = texte.components(separatedBy: "\n")[...]
        if lignes.first?.trimmingCharacters(in: .whitespaces) == "---",
           let fin = lignes.dropFirst().firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" }) {
            lignes = lignes[(fin + 1)...]
        }
        var dansCode = false
        for l in lignes {
            let t = l.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("```") || t.hasPrefix("~~~") { dansCode.toggle(); continue }
            if !dansCode, t.hasPrefix("# ") {
                let titre = t.dropFirst(2).trimmingCharacters(in: .whitespaces)
                if !titre.isEmpty { return titre }
            }
        }
        return nil
    }

    /// 1.7 : l'en-tête d'un nouveau document dit `titre: Sans titre` ; si le texte a reçu un autre
    /// premier titre `#`, l'en-tête le prend (la carte de l'accueil et le nom du fichier suivent).
    /// Nil si rien ne change : pas de champ titre, un titre déjà choisi, ou pas d'autre titre `#`.
    nonisolated static func enteteAvecTitre(_ entete: String, corps: String, defaut: String) -> String? {
        var lignes = entete.components(separatedBy: "\n")
        guard let k = lignes.firstIndex(where: { $0.hasPrefix("titre:") || $0.hasPrefix("title:") }) else { return nil }
        let cle = String(lignes[k].prefix(while: { $0 != ":" }))
        let valeur = lignes[k].dropFirst(cle.count + 1).trimmingCharacters(in: .whitespaces)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
        guard estNomParDefaut(valeur, defaut: defaut),
              let titre = premierTitre(corps), !estNomParDefaut(titre, defaut: defaut) else { return nil }
        // Entre guillemets s'il le faut pour le YAML (« : », « # », guillemet au début…).
        let aCiter = titre.contains(": ") || titre.contains(" #") || titre.first.map { "\"'[{&*!|>%@`-?".contains($0) } == true
        lignes[k] = cle + ": " + (aCiter ? "\"" + titre.replacingOccurrences(of: "\"", with: "\\\"") + "\"" : titre)
        return lignes.joined(separator: "\n")
    }

    /// « Sans titre », « Sans titre 2 »… dans la langue de l'app, en français ou en anglais.
    nonisolated static func estNomParDefaut(_ base: String, defaut: String) -> Bool {
        var b = base.trimmingCharacters(in: .whitespaces)
        if let espace = b.lastIndex(of: " "), Int(b[b.index(after: espace)...]) != nil {
            b = String(b[..<espace])
        }
        // Le nom de « Nouveau document » dans les 15 langues de l'app : un document créé dans une
        // langue, l'app passée ensuite dans une autre.
        return ([defaut] + ["Sans titre", "Untitled", "Ohne Titel", "Sin título", "Senza titolo", "Sem título", "Naamloos", "Без названия", "Без назви", "Adsız", "Không tên", "शीर्षकहीन", "名称未設定", "未命名", "제목 없음"])
            .contains { b.compare($0, options: [.caseInsensitive]) == .orderedSame }
    }

    /// Un titre devenu nom de fichier : sans « / », « : » ni caractère de contrôle, sans point au
    /// début (un fichier caché), 80 caractères au plus.
    nonisolated static func nomDeFichier(_ titre: String) -> String { NomDepuisChamps.nomDeFichier(titre) }

    /// « Modifier une copie » : un document qu'on ne peut pas écrire (un exemple, une pièce jointe,
    /// un document converti, la copie d'un document du Mac relié) recopié dans le coffre, au mois en
    /// cours, sous son nom en `.md`.
    nonisolated static func copierDansCoffre(texte: String, nom: String) throws -> URL {
        guard let racine = RangementDocuments.racineCoffre() else { throw RangementDocuments.ErreurCoffre.aucun }
        let ouvert = racine.startAccessingSecurityScopedResource()
        defer { if ouvert { racine.stopAccessingSecurityScopedResource() } }
        let dossier = RangementDocuments.dossierDansCoffre(racine)
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        let base = (nom as NSString).deletingPathExtension
        return try ecrireNouveau(texte, dans: dossier, base: base.isEmpty ? "document" : base)
    }

    /// 1.7 : « Enregistrer dans le coffre » (Patrick, 10/12/2026 : « il manque une option :
    /// enregistrer dans le coffre, pour un document ouvert depuis une autre source ») — un document
    /// ouvert depuis Fichiers, une pièce jointe, un lien : une copie va dans le coffre, au mois en
    /// cours ; l'original ne bouge pas. Pas un document déjà dans le coffre, ni la copie d'un
    /// document du Mac relié, ni un document analysé (il a « Mettre dans le coffre », qui le déplace).
    @MainActor
    static func enregistrableDansCoffre(_ d: MarkdownDocument) -> Bool {
        guard let u = d.sourceURL, !d.text.isEmpty, ClientMac.idDuCache(u) == nil else { return false }
        if RangementDocuments.nomsDuDossier.values.contains(where: { u.pathComponents.contains($0) }) { return false }
        if ModeCoffre.courant == .client { return true }
        guard VaultStore.partage.hasFolder, let r = VaultStore.partage.resolveFolder() else { return false }
        // Sans toucher au disque : calculé à chaque affichage du lecteur, et `standardizedFileURL`
        // ou `resolvingSymlinksInPath` sur un coffre en réseau bloquaient l'ouverture d'un document
        // (Patrick, 10/12/2026, build 277 ; même piège qu'au build 209).
        return !u.cheminSansDisque.hasPrefix(r.cheminSansDisque + "/")
    }

    /// Le texte à enregistrer : le fichier tel quel, son bloc d'annotations compris (les surlignages
    /// suivent la copie) ; illisible, le texte affiché.
    nonisolated static func texteDuFichier(_ u: URL, repli: String) -> String {
        let acces = u.startAccessingSecurityScopedResource()
        defer { if acces { u.stopAccessingSecurityScopedResource() } }
        var lu: Data?
        var erreur: NSError?
        NSFileCoordinator().coordinate(readingItemAt: u, options: [], error: &erreur) { c in lu = try? Data(contentsOf: c) }
        guard let lu, !lu.isEmpty else { return repli }
        return MarkdownLoader.decode(lu)
    }

    /// « Dupliquer pour modifier » : « nom copie.md » à côté de l'original, tel quel (son bloc
    /// d'annotations compris : la copie garde les surlignages).
    nonisolated static func dupliquer(_ u: URL, racine: URL?, suffixe: String) throws -> URL {
        let coffre = racine.flatMap { r in
            u.standardizedFileURL.path.hasPrefix(r.standardizedFileURL.path + "/") && r.startAccessingSecurityScopedResource() ? r : nil
        }
        defer { coffre?.stopAccessingSecurityScopedResource() }
        var lu: Data?
        var erreur: NSError?
        NSFileCoordinator().coordinate(readingItemAt: u, options: [], error: &erreur) { c in lu = try? Data(contentsOf: c) }
        if let erreur { throw erreur }
        guard let lu else { throw CocoaError(.fileReadUnknown) }
        let base = u.deletingPathExtension().lastPathComponent + " " + suffixe
        return try ecrireNouveau(MarkdownLoader.decode(lu), dans: u.deletingLastPathComponent(), base: base,
                                 ext: u.pathExtension.isEmpty ? "md" : u.pathExtension)
    }

    /// Un fichier neuf, numéroté s'il en existe déjà un de ce nom (« nom 2.md »). L'appelant tient
    /// l'accès au dossier.
    nonisolated private static func ecrireNouveau(_ texte: String, dans dossier: URL, base: String, ext: String = "md") throws -> URL {
        let propre = base.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        var cible = dossier.appendingPathComponent(propre + "." + ext, isDirectory: false)
        var n = 2
        while FileManager.default.fileExists(atPath: cible.path) {
            cible = dossier.appendingPathComponent("\(propre) \(n).\(ext)", isDirectory: false); n += 1
        }
        var erreurCoordination: NSError?
        var erreurEcriture: Error?
        NSFileCoordinator().coordinate(writingItemAt: cible, options: .forReplacing, error: &erreurCoordination) { u in
            do { try texte.write(to: u, atomically: true, encoding: .utf8) } catch { erreurEcriture = error }
        }
        if let e = erreurCoordination ?? erreurEcriture { throw e }
        return cible
    }

    /// « Modifier une copie » se propose : un document qu'on ne peut pas écrire, avec un coffre où
    /// le recopier (pas sur un appareil client, dont le coffre est celui du Mac).
    @MainActor
    static func copiable(_ d: MarkdownDocument) -> Bool {
        !modifiable(d) && !d.text.isEmpty && VaultStore.partage.hasFolder && ModeCoffre.courant != .client
    }
}

/// Ce que l'éditeur montre d'un fichier, et ce qu'il garde de côté.
struct TexteEditable: Sendable {
    /// L'en-tête YAML, avec ses deux lignes `---` et le saut de ligne qui le suit ; nil sans en-tête.
    var entete: String?
    /// Le reste du texte, les longues images repliées.
    var corps: String
    /// Chaque marque repliée et l'adresse `data:` qu'elle remplace.
    var images: [String: String]

    /// Une adresse `data:` plus longue que ça est repliée.
    static let seuil = 200
    private static let marqueImage = try! NSRegularExpression(pattern: #"⟦image (\d+)⟧"#)
    init(_ texte: String) {
        var reste = texte
        entete = nil
        if let e = Self.enteteYAML(texte) {
            entete = e
            reste = String(texte.dropFirst(e.count))
        }
        // Un texte qui contient déjà des marques ne se replie pas : on ne saurait plus lesquelles
        // remettre.
        guard reste.count > Self.seuil, reste.contains("data:"), !reste.contains("⟦image ") else {
            corps = reste; images = [:]; return
        }
        (corps, images) = Self.replier(reste)
    }

    /// Les adresses `data:` de plus de `seuil` caractères remplacées par « ⟦image N⟧ ». Un parcours
    /// du texte, pas une expression régulière : celle d'ICU renonçait sans rien dire sur une image
    /// de deux millions de caractères (une photo intégrée), qui restait alors en clair dans
    /// l'éditeur — dix secondes à l'ouverture, et un texte qui semblait s'arrêter là.
    nonisolated static func replier(_ texte: String) -> (corps: String, images: [String: String]) {
        let ns = texte as NSString
        let longueur = ns.length
        // Ce qui termine une adresse : espace, fin de ligne, ) " ' < > ]. Cherché par le système
        // (`rangeOfCharacter`), pas caractère par caractère : sur une photo de deux millions de
        // caractères, la boucle coûtait un dixième de seconde à chaque rendu de l'aperçu.
        let fins = CharacterSet(charactersIn: " \t\n\r)\"'<>]")
        var images: [String: String] = [:]
        var sortie = ""
        var depuis = 0, n = 0
        var cherche = NSRange(location: 0, length: longueur)
        while cherche.length > 0 {
            let r = ns.range(of: "data:", options: .literal, range: cherche)
            guard r.location != NSNotFound else { break }
            let debut = r.location + r.length
            let fin = ns.rangeOfCharacter(from: fins, options: .literal,
                                          range: NSRange(location: debut, length: longueur - debut))
            let i = fin.location == NSNotFound ? longueur : fin.location
            if i - (r.location + r.length) >= seuil {
                n += 1
                let marque = "⟦image \(n)⟧"
                sortie += ns.substring(with: NSRange(location: depuis, length: r.location - depuis))
                sortie += marque
                images[marque] = ns.substring(with: NSRange(location: r.location, length: i - r.location))
                depuis = i
            }
            cherche = NSRange(location: i, length: longueur - i)
        }
        guard n > 0 else { return (texte, [:]) }
        sortie += ns.substring(from: depuis)
        return (sortie, images)
    }

    /// `corps` avec ses images remises, précédé de l'en-tête : le fichier tel qu'il s'écrit.
    func complet(_ corps: String, entete: String?) -> String {
        (entete ?? "") + Self.deplier(corps, images)
    }

    static func deplier(_ corps: String, _ images: [String: String]) -> String {
        guard !images.isEmpty, corps.contains("⟦image ") else { return corps }
        let ns = corps as NSString
        var sortie = ""
        var depuis = 0
        for m in marqueImage.matches(in: corps, range: NSRange(location: 0, length: ns.length)) {
            let marque = ns.substring(with: m.range)
            guard let adresse = images[marque] else { continue }
            sortie += ns.substring(with: NSRange(location: depuis, length: m.range.location - depuis))
            sortie += adresse
            depuis = m.range.location + m.range.length
        }
        sortie += ns.substring(from: depuis)
        return sortie
    }

    /// L'en-tête YAML du début du texte : `---`, des lignes, puis `---` ou `...`.
    static func enteteYAML(_ texte: String) -> String? {
        guard texte.hasPrefix("---\n") || texte.hasPrefix("---\r\n") else { return nil }
        var position = texte.index(texte.startIndex, offsetBy: 4)
        if texte.hasPrefix("---\r\n") { position = texte.index(after: position) }
        while position < texte.endIndex {
            let fin = texte[position...].firstIndex(of: "\n") ?? texte.endIndex
            let ligne = texte[position..<fin].trimmingCharacters(in: CharacterSet(charactersIn: " \t\r"))
            if ligne == "---" || ligne == "..." {
                let apres = fin < texte.endIndex ? texte.index(after: fin) : fin
                return String(texte[..<apres])
            }
            position = fin < texte.endIndex ? texte.index(after: fin) : fin
        }
        return nil
    }
}

/// Un document ouvert dans l'éditeur : son texte, son enregistrement, ses conflits.
@MainActor
final class SessionEdition: ObservableObject {
    enum Etat: Equatable {
        case aJour, modifie, enregistrement
        /// Le fichier a changé ailleurs (iCloud, un autre appareil, un autre éditeur) depuis la
        /// dernière lecture : rien n'est écrit tant qu'on n'a pas choisi.
        case conflit
        case erreur(String)
    }

    let url: URL
    let nom: String
    @Published private(set) var etat: Etat = .aJour
    /// L'en-tête YAML, modifiable dans « Propriétés ».
    @Published var entete: String? { didSet { if entete != oldValue { modifie() } } }
    /// Change quand le texte vient d'ailleurs que la frappe (« Prendre l'autre ») : la vue le relit.
    @Published private(set) var revision = 0
    /// Le texte de l'éditeur, images repliées. Tenu à jour par la vue de texte.
    private(set) var corps: String
    /// Ce que l'aperçu rend : le texte complet, à jour quelques instants après la frappe.
    @Published private(set) var apercu: MarkdownDocument

    /// Le texte de l'autre version, pendant un conflit.
    private(set) var autre: String?

    private var images: [String: String]
    /// Le texte du fichier (sans le bloc des annotations) tel qu'on l'a lu ou écrit en dernier :
    /// s'il a changé sur le disque, c'est quelqu'un d'autre.
    private var dernierConnu: String
    /// La clé des annotations de la version enregistrée.
    private var cleAnnotations: String
    /// 1.7 : le texte du fichier à l'ouverture de l'éditeur — « Annuler les modifications depuis
    /// l'ouverture » y revient.
    let texteOuverture: String
    /// 1.7 : la séance d'écriture — une seule révision du document, qui s'allonge à chaque
    /// enregistrement (`RevisionsDocument`). Une écriture d'Apple Intelligence la clôt : la frappe
    /// qui suit en ouvre une autre, comptée depuis le texte qu'elle a laissé (`baseSeance`).
    private var seance = SessionEdition.nouvelleSeance()
    private var baseSeance: String
    /// La prochaine écriture vient d'Apple Intelligence : notée à part (`ecritureIA`).
    private var ecritureIAEnAttente: RevisionsDocument.Nouvelle?

    private static func nouvelleSeance() -> String {
        String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(10)).lowercased()
    }
    /// Quand une version a été gardée pour la dernière fois dans l'historique (`HistoriqueEdition`).
    private var derniereVersion = Date()
    private var minuterie: Task<Void, Never>?
    private var minuterieApercu: Task<Void, Never>?
    private var enCours: Task<Void, Never>?

    /// Quelques secondes après la dernière frappe.
    static let delaiEnregistrement: Duration = .seconds(2)
    /// Au plus ce temps entre deux enregistrements, même sans pause dans la frappe (Patrick,
    /// 14/12/2026 : « durant l'édition d'un document par un humain, il faut autosauver le document
    /// régulièrement », puis « 20 secondes c'est bien ») : chaque frappe repoussait l'enregistrement,
    /// et une longue frappe continue n'était écrite qu'à sa première pause.
    static let delaiMaximum: Duration = .seconds(20)
    private var minuterieMaximum: Task<Void, Never>?

    // MARK: L'Atelier (1.7, 1 sexies)

    /// Une écriture de l'assistant reprise dans l'éditeur : qui, quand, et le passage touché dans
    /// `corps` (unités UTF-16, images repliées), pour le montrer.
    struct EcritureAssistant: Equatable {
        let auteur: String?
        let plage: NSRange
        let revision: Int
        let date: Date
    }
    @Published private(set) var ecritureAssistant: EcritureAssistant?
    /// 1.7 (1 sexies) — Le diaporama demandé par un assistant (`mdviewer_present`) : la place, dans
    /// le fichier, de la diapositive de départ. L'éditeur le lance et remet nil.
    @Published var diaporamaDemande: Int?

    /// 1.7 (1 sexies) — « Montrer, puis appliquer » : une écriture d'assistant proposée, que
    /// l'utilisateur accepte ou refuse dans l'éditeur avant que rien ne s'écrive.
    struct PropositionAssistant: Identifiable, Equatable {
        let id = UUID()
        let auteur: String?
        let raison: String?
        /// Le passage d'avant et celui d'après (lignes entières), pour le montrer.
        let retire: String
        let ajoute: String
        static func == (a: Self, b: Self) -> Bool { a.id == b.id }
    }
    enum DecisionProposition { case acceptee, refusee, enAttente }
    @Published private(set) var proposition: PropositionAssistant?
    /// Ce que l'utilisateur a décidé de la dernière proposition (pour `mdviewer_editor_state`).
    private(set) var derniereDecision: String?
    private var attente: CheckedContinuation<DecisionProposition, Never>?
    /// Une proposition restée affichée après le temps d'attente de l'assistant : l'accepter
    /// l'écrit quand même.
    private var appliquerPlusTard: (() async -> Bool)?

    /// Montre la proposition et attend la décision de l'utilisateur, `delai` au plus ; au-delà,
    /// elle reste affichée (`enAttente`) et `appliquer` l'écrira si elle est acceptée.
    func proposer(_ p: PropositionAssistant, delai: Duration, appliquer: @escaping () async -> Bool) async -> DecisionProposition {
        proposition = p
        derniereDecision = "pending"
        // Tenue fermement : même si l'éditeur se ferme, l'assistant reçoit une réponse.
        let minuterie = Task {
            try? await Task.sleep(for: delai)
            guard !Task.isCancelled, self.proposition?.id == p.id, let a = self.attente else { return }
            self.attente = nil
            self.appliquerPlusTard = appliquer
            a.resume(returning: .enAttente)
        }
        #if DEBUG
        // Les tests automatiques (Tests/MCP) : OKIA_ESSAI_PROPOSITION=accepter ou refuser décide seul,
        // un instant après l'affichage. Jamais dans une version publiée.
        // « plus-tard » : acceptée après le temps d'attente de l'assistant (il a déjà reçu « Pas
        // encore écrit ») — la proposition restée affichée s'écrit quand même.
        if let choix = ProcessInfo.processInfo.environment["OKIA_ESSAI_PROPOSITION"], choix != "attendre" {
            Task { [weak self] in
                if choix == "plus-tard" {
                    // Pas une durée fixe : la décision attend que l'assistant ait reçu sa réponse.
                    while let s = self, s.proposition?.id == p.id, s.appliquerPlusTard == nil {
                        try? await Task.sleep(for: .milliseconds(500))
                    }
                    try? await Task.sleep(for: .seconds(1))
                } else {
                    try? await Task.sleep(for: .milliseconds(400))
                }
                self?.decider(choix != "refuser")
            }
        }
        #endif
        let d = await withCheckedContinuation { attente = $0 }
        minuterie.cancel()
        return d
    }

    /// L'utilisateur a choisi, dans l'éditeur.
    func decider(_ accepte: Bool) {
        guard proposition != nil else { return }
        proposition = nil
        derniereDecision = accepte ? "accepted" : "refused"
        if let a = attente {
            attente = nil
            a.resume(returning: accepte ? .acceptee : .refusee)
        } else if let appliquer = appliquerPlusTard {
            appliquerPlusTard = nil
            if accepte {
                Task { [weak self] in
                    if await !appliquer() { self?.derniereDecision = "accepted_but_failed" }
                }
            }
        }
    }
    /// Le numéro (`OrdreEcritures`) de la dernière écriture d'assistant vue par cet éditeur.
    private var dernierNumeroAssistant = 0

    /// Les éditeurs ouverts : une écriture de l'assistant par MCP trouve le sien.
    private static let ouvertes = NSHashTable<SessionEdition>.weakObjects()

    /// Tous les éditeurs ouverts (une fenêtre chacun sur Mac).
    static var toutes: [SessionEdition] { ouvertes.allObjects }

    /// La vue de texte de l'éditeur : la sélection et le curseur, pour `mdviewer_editor_state`.
    weak var vueTexte: UITextView?

    /// 1.7 : l'éditeur quitte la liste des éditeurs ouverts quand sa vue disparaît, et y revient
    /// quand elle reparaît (un diaporama lancé depuis l'éditeur, puis refermé). La liste ne compte
    /// plus sur la libération de la session : le système du clavier garde parfois la dernière vue de
    /// texte, et avec elle la session — l'éditeur fermé restait « ouvert » pour MCP, qui refusait
    /// de renommer le document (essai du 16/12/2026, jusqu'au relancement de l'app).
    func quitterLaListe() { Self.ouvertes.remove(self) }
    func revenirDansLaListe() { if !Self.ouvertes.contains(self) { Self.ouvertes.add(self) } }

    static func ouverte(pour u: URL) -> SessionEdition? {
        let p = u.cheminSansDisque
        return ouvertes.allObjects.first { $0.url.cheminSansDisque == p }
    }

    /// L'assistant vient d'écrire ce fichier (`texte`, sans le bloc des annotations ; `numero`, son
    /// rang parmi les écritures). L'éditeur le reprend s'il n'a rien de neuf et si aucune écriture
    /// plus récente n'est déjà passée ; sinon (une frappe pendant l'écriture), l'enregistrement
    /// suivant tombera sur le conflit habituel, où l'on choisit.
    func reprendreEcritureAssistant(_ texte: String, numero: Int, auteur: String?) {
        // Une écriture plus récente est déjà passée (ou a été vue pendant une frappe) : celle-ci est
        // dépassée, la reprendre ramènerait l'éditeur en arrière.
        guard numero > dernierNumeroAssistant else { return }
        dernierNumeroAssistant = numero
        guard etat == .aJour, texte != dernierConnu else { return }
        let avant = corps
        recharger(texte)
        ecritureAssistant = EcritureAssistant(auteur: auteur, plage: Self.ecart(avant, corps), revision: revision, date: Date())
    }

    /// Le nom de l'assistant pour le bandeau : sans la version que le journal garde
    /// (« claude-code 2.1 » → « Claude Code », « codex-mcp-client 0.5 » → « Codex »).
    nonisolated static func nomCourt(_ auteur: String) -> String {
        var mots = auteur.split(separator: " ").map(String.init)
        if mots.count > 1, let d = mots.last?.first, d.isNumber || d == "v" && mots.last!.dropFirst().first?.isNumber == true {
            mots.removeLast()
        }
        let nom = mots.joined(separator: " ")
        let p = nom.lowercased().replacingOccurrences(of: "-", with: " ")
        if p.contains("codex") { return "Codex" }
        if p.range(of: #"(^|\s)dot(\s|$)"#, options: .regularExpression) != nil { return "dot" }
        if p.contains("claude code") { return "Claude Code" }
        if p.hasPrefix("claude") { return "Claude" }
        if p.contains("visual studio code") || p == "vscode" { return "VS Code" }
        if p.contains("copilot") { return "GitHub Copilot" }
        return nom
    }

    /// Le passage de `apres` qui diffère de `avant` : entre le début commun et la fin commune.
    nonisolated static func ecart(_ avant: String, _ apres: String) -> NSRange {
        let a = Array(avant.utf16), b = Array(apres.utf16)
        var debut = 0
        while debut < a.count, debut < b.count, a[debut] == b[debut] { debut += 1 }
        var fin = 0
        while fin < a.count - debut, fin < b.count - debut, a[a.count - 1 - fin] == b[b.count - 1 - fin] { fin += 1 }
        return NSRange(location: debut, length: max(0, b.count - debut - fin))
    }

    init(document d: MarkdownDocument) {
        url = d.sourceURL!
        nom = d.filename
        let t = TexteEditable(d.text)
        corps = t.corps
        images = t.images
        entete = t.entete
        dernierConnu = d.text
        texteOuverture = d.text
        baseSeance = d.text
        cleAnnotations = IdentiteDocument(d).cle
        apercu = d
        Self.ouvertes.add(self)
        // L'historique garde le texte tel qu'il était à l'ouverture.
        let u = url, texte = d.text
        Task.detached(priority: .utility) { HistoriqueEdition.garder(texte, pour: u, sorte: .ouverture) }
    }

    /// Le texte a-t-il changé depuis l'ouverture de l'éditeur ?
    var modifieDepuisOuverture: Bool { complet != texteOuverture }

    /// 1.7 : revenir à une version de l'historique (ou au texte de l'ouverture). Le texte actuel est
    /// gardé dans l'historique d'abord ; l'en-tête et les images de la version sont repris ici, et
    /// le corps à mettre dans la vue est rendu — la vue le pose comme une frappe, que « Annuler »
    /// défait. Ses images reçoivent des marques neuves, pour ne pas prendre celles du texte actuel.
    func preparerRetour(_ texte: String) -> String {
        let actuel = complet, u = url
        Task.detached(priority: .utility) { HistoriqueEdition.garder(actuel, pour: u, sorte: .avantRetour) }
        let t = TexteEditable(texte)
        var corpsVersion = t.corps
        if !t.images.isEmpty {
            let decalage = images.keys.compactMap { Int($0.filter(\.isNumber)) }.max() ?? 0
            let re = try! NSRegularExpression(pattern: #"⟦image (\d+)⟧"#)
            let ns = corpsVersion as NSString
            var sortie = corpsVersion
            for m in re.matches(in: corpsVersion, range: NSRange(location: 0, length: ns.length)).reversed() {
                let ancienne = ns.substring(with: m.range)
                guard let n = Int(ns.substring(with: m.range(at: 1))), let adresse = t.images[ancienne],
                      let r = Range(m.range, in: sortie) else { continue }
                let nouvelle = "⟦image \(n + decalage)⟧"
                sortie.replaceSubrange(r, with: nouvelle)
                images[nouvelle] = adresse
            }
            corpsVersion = sortie
        }
        if entete != t.entete { entete = t.entete }
        return corpsVersion
    }

    /// Le texte tel qu'il s'écrit.
    var complet: String { (entete ?? "") + TexteEditable.deplier(corps, images) }

    /// 1.7 (1 bis) — Un passage du texte de l'éditeur, ses images dépliées (l'aperçu d'une
    /// diapositive).
    func deplier(_ passage: String) -> String { TexteEditable.deplier(passage, images) }

    /// 1.7 (1 bis) — Une place du texte de l'éditeur (`corps`, images repliées) dans le fichier
    /// entier, en unités UTF-16 : ce que lit `presentation.js` (`rangDe`).
    func positionDansFichier(_ dansCorps: Int) -> Int {
        let ns = corps as NSString
        let avant = ns.substring(to: min(max(0, dansCorps), ns.length))
        return ((entete ?? "") + TexteEditable.deplier(avant, images)).utf16.count
    }

    /// 1.7 (1 bis) — Au retour du diaporama ouvert depuis l'éditeur : il a pu écrire dans le
    /// fichier (une note de l'orateur, le plan des diapositives). Rien n'ayant été tapé entre-temps
    /// (on enregistre avant de présenter), l'éditeur reprend ce texte-là.
    func reprendreApresDiaporama() {
        guard etat == .aJour else { return }
        let lu = NotesOrateur.aJour(MarkdownDocument(filename: nom, text: dernierConnu, sourceURL: url)).text
        if lu != dernierConnu { recharger(lu) }
    }

    // MARK: Les images

    /// Une image intégrée : son adresse `data:` est gardée de côté, le texte reçoit sa marque
    /// « ⟦image N⟧ », comme les images des imports.
    func ajouterImage(_ adresse: String) -> String {
        let n = (images.keys.compactMap { Int($0.filter(\.isNumber)) }.max() ?? 0) + 1
        let marque = "⟦image \(n)⟧"
        images[marque] = adresse
        return marque
    }

    /// L'adresse `data:` d'une image repliée en « ⟦image N⟧ ».
    func adresseImage(_ marque: String) -> String? { images[marque] }

    /// Le document est-il dans le coffre ? Là seulement l'app peut écrire à côté de lui (un fichier
    /// ouvert seul ne donne accès qu'à lui-même) : une image peut y être copiée et liée.
    var dansLeCoffre: Bool {
        guard let r = VaultStore.partage.resolveFolder() else { return false }
        return url.cheminSansDisque.hasPrefix(r.cheminSansDisque + "/")
    }

    /// Un fichier du coffre, à lier tel quel plutôt que copié.
    func dansLeCoffre(_ fichier: URL) -> Bool {
        guard let r = VaultStore.partage.resolveFolder() else { return false }
        return fichier.cheminSansDisque.hasPrefix(r.cheminSansDisque + "/")
    }

    /// Le texte de la vue a changé.
    func texteChange(_ nouveau: String) {
        guard nouveau != corps else { return }
        corps = nouveau
        modifie()
    }

    private func modifie() {
        if etat != .conflit { etat = .modifie }
        minuterie?.cancel()
        minuterie = Task { [weak self] in
            try? await Task.sleep(for: Self.delaiEnregistrement)
            guard !Task.isCancelled else { return }
            await self?.enregistrer()
        }
        if minuterieMaximum == nil {
            minuterieMaximum = Task { [weak self] in
                try? await Task.sleep(for: Self.delaiMaximum)
                guard !Task.isCancelled, let self else { return }
                self.minuterieMaximum = nil
                await self.enregistrer()
            }
        }
        minuterieApercu?.cancel()
        minuterieApercu = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled, let self else { return }
            self.rafraichirApercu()
        }
    }

    func rafraichirApercu() {
        apercu = MarkdownDocument(filename: nom, text: complet, sourceURL: url)
    }

    /// 1.7 — Une écriture d'Apple Intelligence (« Écrire avec Apple Intelligence », « Retoucher la
    /// sélection », « Décrire l'image », Siri) : la frappe d'avant est enregistrée dans sa séance,
    /// puis le texte de l'IA, appliqué par `appliquer`, l'est sous son nom, dans une révision à part
    /// qui garde ses passages (« Annuler ce changement »). Patrick, 12/12/2026 : savoir quelle IA a
    /// fait une révision.
    func ecritureIA(pcc: Bool, geste: RevisionsDocument.Geste, _ appliquer: () -> Void) async {
        await enregistrer()
        let avant = complet
        appliquer()
        guard complet != avant else { return }
        ecritureIAEnAttente = RevisionsDocument.parAppleIntelligence(geste, pcc: pcc)
        await enregistrer()
        // Un conflit ou une erreur : l'écriture partira avec la frappe suivante, sous « vous ».
        ecritureIAEnAttente = nil
    }

    /// Enregistre maintenant, si quelque chose a changé. Attend un enregistrement déjà en route.
    func enregistrer() async {
        minuterie?.cancel()
        minuterieMaximum?.cancel()
        minuterieMaximum = nil
        if let enCours { await enCours.value }
        guard etat != .conflit else { return }
        let texte = complet
        guard texte != dernierConnu else {
            if case .erreur = etat {} else { etat = .aJour }
            return
        }
        etat = .enregistrement
        let tache = Task { await self.ecrire(texte, attendu: dernierConnu) }
        enCours = tache
        await tache.value
        enCours = nil
    }

    private func ecrire(_ texte: String, attendu: String?) async {
        let avantEcriture = texte
        let u = url
        let racine = VaultStore.partage.resolveFolder()
        // 1.7 : la séance, dans les révisions du document — sauf la copie d'un document du Mac : le
        // Mac l'inscrit lui-même, au nom de cet appareil.
        var revision: RevisionsDocument.Nouvelle?
        let parIA = ecritureIAEnAttente
        ecritureIAEnAttente = nil
        if ClientMac.idDuCache(u) == nil {
            if let parIA {
                revision = parIA
            } else {
                let e = RevisionsDocument.ecart(baseSeance, texte)
                revision = RevisionsDocument.Nouvelle(qui: .vous, nom: Self.typeAppareil, geste: .ecriture, seance: seance,
                                                      ajouteesSeance: e?.ajoutees ?? 0, retireesSeance: e?.retirees ?? 0)
            }
        }
        let resultat: Result<Ecrit, Error> = await Task.detached(priority: .userInitiated) {
            Self.ecrireSurDisque(texte, dans: u, racine: racine, attendu: attendu, revision: revision)
        }.value
        // Le texte maintenant sur le disque : le mien, ou le mien fusionné avec celui d'un autre appareil.
        let ecrit: String
        var fusion = false
        switch resultat {
        case .failure(let e):
            etat = .erreur(e.localizedDescription)
            return
        case .success(.conflit(let autreVersion)):
            autre = autreVersion
            etat = .conflit
            return
        case .success(.fait):
            ecrit = texte
            // 1.7 : la copie d'un document du Mac, sur un appareil relié — le texte part au Mac.
            if let attendu, ClientMac.idDuCache(u) != nil {
                ClientMac.partage.envoyerTexte(fichier: u, avant: attendu, texte: texte)
            }
        case .success(.fusionne(let f, let autreVersion)):
            ecrit = f
            fusion = true
            if ClientMac.idDuCache(u) != nil {
                ClientMac.partage.envoyerTexte(fichier: u, avant: autreVersion, texte: f)
            }
        }
        do {
            let texte = ecrit
            dernierConnu = texte
            if parIA != nil {
                seance = Self.nouvelleSeance()
                baseSeance = texte
            }
            // L'historique : une version toutes les quelques minutes d'écriture.
            if Date().timeIntervalSince(derniereVersion) > HistoriqueEdition.intervalle {
                derniereVersion = Date()
                Task.detached(priority: .utility) { HistoriqueEdition.garder(texte, pour: u, sorte: .auto) }
            }
            NotesOrateur.retenir(texte, pour: u)
            // La carte du document, à l'accueil : son titre, ses premières lignes, sa vignette.
            ApercusDocuments.partage.renouveler(u, racine: racine)
            // Les annotations suivent la nouvelle version : leur clé est l'empreinte du texte.
            let document = MarkdownDocument(filename: nom, text: texte, sourceURL: u)
            let nouvelle = IdentiteDocument(document).cle
            if nouvelle != cleAnnotations {
                AnnotationsStore.relier(cle: cleAnnotations, a: document)
                cleAnnotations = nouvelle
            }
            if fusion {
                if complet == avantEcriture {
                    // Rien de tapé pendant l'écriture : l'éditeur montre le texte fusionné.
                    recharger(texte)
                } else {
                    // Une frappe pendant l'écriture : le prochain enregistrement fusionne à son tour
                    // (la base : mon texte écrit ; l'autre : le texte fusionné, sur le disque).
                    dernierConnu = avantEcriture
                    etat = .modifie
                    modifie()
                }
                return
            }
            // Une frappe pendant l'écriture : elle s'enregistrera à son tour.
            etat = complet == texte ? .aJour : .modifie
            if etat == .modifie { modifie() }
        }
    }

    /// L'issue d'une écriture sur le disque.
    enum Ecrit {
        /// Mon texte est écrit.
        case fait
        /// Le fichier a changé ailleurs, sur les mêmes passages : rien n'est écrit, l'utilisateur choisit.
        case conflit(String)
        /// Le fichier a changé ailleurs, sur d'autres passages : les deux versions, fusionnées, sont
        /// écrites (`FusionTextes`) ; `autre`, le texte trouvé sur le disque.
        case fusionne(String, autre: String)
    }

    /// Écrit `texte` à la place du fichier, son bloc d'annotations gardé — sauf si le fichier ne
    /// contient plus `attendu` : rend alors le texte qu'il contient (le conflit). nil : écrit.
    /// 1.7 : « vous », dans les révisions — le type d'appareil, jamais son nom.
    static var typeAppareil: String {
        #if targetEnvironment(macCatalyst)
        "Mac"
        #else
        UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
        #endif
    }

    /// Deux textes pareils aux blancs de la fin près.
    nonisolated static func memeTexte(_ a: String, _ b: String) -> Bool {
        a == b || finSansBlancs(a) == finSansBlancs(b)
    }

    nonisolated private static func finSansBlancs(_ t: String) -> Substring {
        var fin = t.endIndex
        while fin > t.startIndex, let c = t[t.index(before: fin)].unicodeScalars.first,
              CharacterSet.whitespacesAndNewlines.contains(c) { fin = t.index(before: fin) }
        return t[..<fin]
    }

    nonisolated private static func ecrireSurDisque(_ texte: String, dans u: URL, racine: URL?, attendu: String?,
                                                    revision: RevisionsDocument.Nouvelle? = nil) -> Result<Ecrit, Error> {
        let fichier = u.startAccessingSecurityScopedResource()
        let coffre = racine.flatMap { r in
            u.standardizedFileURL.path.hasPrefix(r.standardizedFileURL.path + "/") && r.startAccessingSecurityScopedResource() ? r : nil
        }
        defer {
            if fichier { u.stopAccessingSecurityScopedResource() }
            coffre?.stopAccessingSecurityScopedResource()
        }
        var erreur: NSError?
        var resultat: Result<Ecrit, Error> = .success(.fait)
        NSFileCoordinator().coordinate(writingItemAt: u, options: .forReplacing, error: &erreur) { cible in
            if let attendu, let octets = try? Data(contentsOf: cible) {
                let surDisque = AnnotationsIntegrees.sans(MarkdownLoader.decode(octets))
                // Les blancs de la fin ne comptent pas : le bloc caché des révisions, retiré à la
                // relecture avec les blancs qui le précèdent, les change (un texte qui finit sans
                // retour à la ligne en gagnait un, un autre qui finit par une ligne vide la perdait),
                // et chaque frappe à la fin du document tombait sur « Ce document a changé ailleurs ».
                if !Self.memeTexte(surDisque, attendu), !Self.memeTexte(surDisque, texte) {
                    // 1.7 — Un autre appareil a écrit ce document depuis ma lecture (Patrick,
                    // 14/12/2026 : le même document modifié depuis le Mac, l'iPhone et l'iPad). S'il a
                    // touché d'autres paragraphes que moi, les deux s'écrivent ; sinon, on demande.
                    guard let f = FusionTextes.fusionner(base: attendu, mien: texte, autre: surDisque) else {
                        resultat = .success(.conflit(surDisque))
                        return
                    }
                    let avecBloc = AnnotationsIntegrees.reporter(f, depuis: cible, revision: revision)
                    do { try avecBloc.write(to: cible, atomically: true, encoding: .utf8) } catch { resultat = .failure(error); return }
                    resultat = .success(.fusionne(f, autre: surDisque))
                    return
                }
            }
            let avecBloc = AnnotationsIntegrees.reporter(texte, depuis: cible, revision: revision)
            do { try avecBloc.write(to: cible, atomically: true, encoding: .utf8) } catch { resultat = .failure(error) }
        }
        if let erreur { return .failure(erreur) }
        return resultat
    }

    // MARK: Un autre appareil écrit (1.7)

    /// Quand l'éditeur a repris pour la dernière fois un texte écrit sur un autre appareil.
    @Published private(set) var repriseAilleurs: Date?
    private var rythme = RythmeSuivi(repos: 3)

    /// 1.7 — L'éditeur suit le fichier pendant qu'il est ouvert (Patrick, 14/12/2026 : « Le
    /// document doit se mettre à jour si des modifs sont effectuées sur un autre appareil »).
    /// Rien de tapé en attente : le texte d'ailleurs s'affiche, le curseur gardé dans son
    /// paragraphe. Une frappe en cours : rien ne bouge, son enregistrement fusionne avec l'autre
    /// version (`FusionTextes`), ou demande s'ils ont touché les mêmes passages. La relève
    /// s'intensifie quand l'autre appareil écrit et ralentit quand il s'arrête (`RythmeSuivi`).
    /// Appareil relié : c'est la copie du Mac que l'on suit, renouvelée par `ClientMac`.
    func suivreLeFichier() async {
        let racine = RangementDocuments.racineCoffre()
        if ModeCoffre.courant == .client, let id = ClientMac.idDuCache(url) { ClientMac.partage.documentLu = id }
        rythme.reprendre()
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(Int(rythme.intervalle * 1000)))
            guard !Task.isCancelled else { return }
            guard etat == .aJour, UIApplication.shared.applicationState != .background else { continue }
            let u = url
            // Une frappe enregistrée pendant la lecture rend ce texte dépassé : il ne revient pas
            // (Patrick, 14/12/2026 : l'ancienne version du paragraphe reparaissait à la pause).
            let connu = dernierConnu
            let lu = await Task.detached(priority: .utility) { Self.lireSurDisque(u, racine: racine) }.value
            guard !Task.isCancelled, etat == .aJour, dernierConnu == connu, let lu else { continue }
            if Self.memeTexte(lu, dernierConnu) { rythme.rienDeNeuf(); continue }
            rythme.changement()
            recharger(lu)
            repriseAilleurs = Date()
        }
    }

    /// Le texte du fichier, sans son bloc d'annotations ; un fichier iCloud est demandé s'il n'est
    /// pas à jour sur cet appareil.
    nonisolated private static func lireSurDisque(_ u: URL, racine: URL?) -> String? {
        let fichier = u.startAccessingSecurityScopedResource()
        let coffre = racine.flatMap { r in
            u.standardizedFileURL.path.hasPrefix(r.standardizedFileURL.path + "/") && r.startAccessingSecurityScopedResource() ? r : nil
        }
        defer {
            if fichier { u.stopAccessingSecurityScopedResource() }
            coffre?.stopAccessingSecurityScopedResource()
        }
        var v = u
        v.removeAllCachedResourceValues()
        if let r = try? v.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]),
           r.isUbiquitousItem == true, r.ubiquitousItemDownloadingStatus != .current {
            try? FileManager.default.startDownloadingUbiquitousItem(at: v)
        }
        var texte: String?
        var erreur: NSError?
        NSFileCoordinator().coordinate(readingItemAt: u, options: [], error: &erreur) { cible in
            guard let d = try? Data(contentsOf: cible) else { return }
            texte = AnnotationsIntegrees.sans(MarkdownLoader.decode(d))
        }
        return texte
    }

    // MARK: Le conflit

    /// 1.7, build 313 — Appareil relié : le texte du Mac, fusionné avec celui envoyé d'ici, est dans
    /// la copie. Rien de tapé depuis : l'éditeur le montre. Une frappe en cours : son enregistrement
    /// trouvera la copie changée et fusionnera à son tour.
    func reprendreDuMac(_ fusionne: String, envoye: String) {
        guard etat == .aJour, Self.memeTexte(dernierConnu, envoye) else { return }
        recharger(fusionne)
    }

    /// 1.7, build 313 — Appareil relié : le Mac a changé les mêmes passages que cet appareil. Sa
    /// version est dans la copie ; l'utilisateur choisit, comme pour un fichier changé ailleurs.
    func conflitAvecLeMac(_ texteDuMac: String) {
        guard etat != .conflit else { return }
        minuterie?.cancel()
        minuterieMaximum?.cancel()
        minuterieMaximum = nil
        autre = texteDuMac
        etat = .conflit
    }

    /// Écrit ma version par-dessus l'autre.
    func garderLaMienne() async {
        guard etat == .conflit, let autre else { return }
        dernierConnu = autre
        self.autre = nil
        etat = .modifie
        await enregistrer()
    }

    /// Reprend l'autre version dans l'éditeur ; la mienne est perdue.
    func prendreLAutre() {
        guard etat == .conflit, let autre else { return }
        recharger(autre)
    }

    /// Garde ma version dans une copie à côté (« nom (ma version).md »), puis reprend l'autre.
    func garderLesDeux() async {
        guard etat == .conflit, let autre else { return }
        let mienne = complet
        let u = url
        let racine = VaultStore.partage.resolveFolder()
        let suffixe = tr("ma version")
        let erreur: Error?
        if ClientMac.idDuCache(u) != nil {
            // Appareil relié : la copie va dans le coffre du Mac, pas dans les caches d'ici.
            erreur = await ClientMac.partage.creerCopie(titre: u.deletingPathExtension().lastPathComponent + " (" + suffixe + ")",
                                                        texte: mienne)
        } else {
            erreur = await Task.detached(priority: .userInitiated) {
                Self.ecrireCopie(mienne, aCoteDe: u, racine: racine, suffixe: suffixe)
            }.value
        }
        if let erreur { etat = .erreur(erreur.localizedDescription); return }
        recharger(autre)
    }

    private func recharger(_ texte: String) {
        let t = TexteEditable(texte)
        corps = t.corps
        images = t.images
        entete = t.entete
        dernierConnu = texte
        autre = nil
        etat = .aJour
        revision += 1
        let document = MarkdownDocument(filename: nom, text: texte, sourceURL: url)
        let nouvelle = IdentiteDocument(document).cle
        if nouvelle != cleAnnotations {
            AnnotationsStore.relier(cle: cleAnnotations, a: document)
            cleAnnotations = nouvelle
        }
        NotesOrateur.retenir(texte, pour: url)
        rafraichirApercu()
    }

    nonisolated private static func ecrireCopie(_ texte: String, aCoteDe u: URL, racine: URL?, suffixe: String) -> Error? {
        let coffre = racine.flatMap { r in
            u.standardizedFileURL.path.hasPrefix(r.standardizedFileURL.path + "/") && r.startAccessingSecurityScopedResource() ? r : nil
        }
        defer { coffre?.stopAccessingSecurityScopedResource() }
        let dossier = u.deletingLastPathComponent()
        let base = u.deletingPathExtension().lastPathComponent + " (" + suffixe + ")"
        var cible = dossier.appendingPathComponent(base + ".md", isDirectory: false)
        var n = 2
        while FileManager.default.fileExists(atPath: cible.path) {
            cible = dossier.appendingPathComponent("\(base) \(n).md", isDirectory: false); n += 1
        }
        var erreur: NSError?
        var ecriture: Error?
        NSFileCoordinator().coordinate(writingItemAt: cible, options: .forReplacing, error: &erreur) { c in
            do { try texte.write(to: c, atomically: true, encoding: .utf8) } catch { ecriture = error }
        }
        return erreur ?? ecriture
    }
}
