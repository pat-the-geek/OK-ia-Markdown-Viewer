import Foundation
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
        return ClientMac.idDuCache(u) == nil
    }

    /// « Nouveau document » : un fichier dans `coffre md viewer/AAAA/MM/` du coffre, avec l'en-tête
    /// que décrit `AGENTS.md` (`titre`, `date`). Hors du fil principal : le coffre peut être sur un
    /// partage. Rend le fichier créé.
    nonisolated static func creerDansCoffre(titre: String) throws -> URL {
        guard let racine = RangementDocuments.racineCoffre() else { throw RangementDocuments.ErreurCoffre.aucun }
        let ouvert = racine.startAccessingSecurityScopedResource()
        defer { if ouvert { racine.stopAccessingSecurityScopedResource() } }
        var dossierExiste: ObjCBool = false
        guard FileManager.default.fileExists(atPath: racine.path, isDirectory: &dossierExiste), dossierExiste.boolValue
        else { throw RangementDocuments.ErreurCoffre.injoignable }
        let dossier = RangementDocuments.dossierDansCoffre(racine)
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        let base = titre.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        var cible = dossier.appendingPathComponent(base + ".md", isDirectory: false)
        var n = 2
        while FileManager.default.fileExists(atPath: cible.path) {
            cible = dossier.appendingPathComponent("\(base) \(n).md", isDirectory: false); n += 1
        }
        let jour = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withFullDate])
        let texte = "---\ntitre: \(titre)\ndate: \(jour)\n---\n\n# \(titre)\n\n"
        var erreurCoordination: NSError?
        var erreurEcriture: Error?
        NSFileCoordinator().coordinate(writingItemAt: cible, options: .forReplacing, error: &erreurCoordination) { u in
            do { try texte.write(to: u, atomically: true, encoding: .utf8) } catch { erreurEcriture = error }
        }
        if let e = erreurCoordination ?? erreurEcriture { throw e }
        return cible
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
    private static let adresseData = try! NSRegularExpression(pattern: #"data:[^\s)"'<>\]]{200,}"#)

    init(_ texte: String) {
        var reste = texte
        entete = nil
        if let e = Self.enteteYAML(texte) {
            entete = e
            reste = String(texte.dropFirst(e.count))
        }
        images = [:]
        // Un texte qui contient déjà des marques ne se replie pas : on ne saurait plus lesquelles
        // remettre.
        guard reste.count > Self.seuil, reste.contains("data:"), !reste.contains("⟦image ") else {
            corps = reste; return
        }
        let ns = reste as NSString
        var sortie = ""
        sortie.reserveCapacity(min(ns.length, 200_000))
        var depuis = 0, n = 0
        for m in Self.adresseData.matches(in: reste, range: NSRange(location: 0, length: ns.length)) {
            n += 1
            let marque = "⟦image \(n)⟧"
            sortie += ns.substring(with: NSRange(location: depuis, length: m.range.location - depuis))
            sortie += marque
            images[marque] = ns.substring(with: m.range)
            depuis = m.range.location + m.range.length
        }
        sortie += ns.substring(from: depuis)
        corps = sortie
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
    private var minuterie: Task<Void, Never>?
    private var minuterieApercu: Task<Void, Never>?
    private var enCours: Task<Void, Never>?

    /// Quelques secondes après la dernière frappe.
    static let delaiEnregistrement: Duration = .seconds(2)

    init(document d: MarkdownDocument) {
        url = d.sourceURL!
        nom = d.filename
        let t = TexteEditable(d.text)
        corps = t.corps
        images = t.images
        entete = t.entete
        dernierConnu = d.text
        cleAnnotations = IdentiteDocument(d).cle
        apercu = d
    }

    /// Le texte tel qu'il s'écrit.
    var complet: String { (entete ?? "") + TexteEditable.deplier(corps, images) }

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

    /// Enregistre maintenant, si quelque chose a changé. Attend un enregistrement déjà en route.
    func enregistrer() async {
        minuterie?.cancel()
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
        let u = url
        let racine = VaultStore.partage.resolveFolder()
        let resultat: Result<String?, Error> = await Task.detached(priority: .userInitiated) {
            Self.ecrireSurDisque(texte, dans: u, racine: racine, attendu: attendu)
        }.value
        switch resultat {
        case .failure(let e):
            etat = .erreur(e.localizedDescription)
        case .success(let autreVersion?):
            autre = autreVersion
            etat = .conflit
        case .success(nil):
            dernierConnu = texte
            NotesOrateur.retenir(texte, pour: u)
            // Les annotations suivent la nouvelle version : leur clé est l'empreinte du texte.
            let document = MarkdownDocument(filename: nom, text: texte, sourceURL: u)
            let nouvelle = IdentiteDocument(document).cle
            if nouvelle != cleAnnotations {
                AnnotationsStore.relier(cle: cleAnnotations, a: document)
                cleAnnotations = nouvelle
            }
            // Une frappe pendant l'écriture : elle s'enregistrera à son tour.
            etat = complet == texte ? .aJour : .modifie
            if etat == .modifie { modifie() }
        }
    }

    /// Écrit `texte` à la place du fichier, son bloc d'annotations gardé — sauf si le fichier ne
    /// contient plus `attendu` : rend alors le texte qu'il contient (le conflit). nil : écrit.
    nonisolated private static func ecrireSurDisque(_ texte: String, dans u: URL, racine: URL?, attendu: String?) -> Result<String?, Error> {
        let fichier = u.startAccessingSecurityScopedResource()
        let coffre = racine.flatMap { r in
            u.standardizedFileURL.path.hasPrefix(r.standardizedFileURL.path + "/") && r.startAccessingSecurityScopedResource() ? r : nil
        }
        defer {
            if fichier { u.stopAccessingSecurityScopedResource() }
            coffre?.stopAccessingSecurityScopedResource()
        }
        var erreur: NSError?
        var resultat: Result<String?, Error> = .success(nil)
        NSFileCoordinator().coordinate(writingItemAt: u, options: .forReplacing, error: &erreur) { cible in
            if let attendu, let octets = try? Data(contentsOf: cible) {
                let surDisque = AnnotationsIntegrees.sans(MarkdownLoader.decode(octets))
                if surDisque != attendu, surDisque != texte {
                    resultat = .success(surDisque)
                    return
                }
            }
            let avecBloc = AnnotationsIntegrees.reporter(texte, depuis: cible)
            do { try avecBloc.write(to: cible, atomically: true, encoding: .utf8) } catch { resultat = .failure(error) }
        }
        if let erreur { return .failure(erreur) }
        return resultat
    }

    // MARK: Le conflit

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
        let erreur: Error? = await Task.detached(priority: .userInitiated) {
            Self.ecrireCopie(mienne, aCoteDe: u, racine: racine, suffixe: suffixe)
        }.value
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
