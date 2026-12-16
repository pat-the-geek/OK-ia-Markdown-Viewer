import Foundation

/// 1.6 — Les liens entre documents et les rétroliens (TACHES-1.6.md, « Dix fonctions de plus »,
/// point 4 ; conception dans TACHES-1.7.md, point 5 ; pour tous).
///
/// Un document du coffre en cite un autre de deux façons :
/// - **un lien `mdviewer://coffre/<chemin>`** (décidé par Patrick le 13/11/2026), avec au besoin une
///   section (`#chiffres-cles`) ; c'est aussi l'adresse des ressources MCP ;
/// - **un lien d'Obsidian, `[[Titre]]` ou `[[Titre|texte]]`**, résolu par le nom du fichier. La
///   section « Entités » d'un rapport fornews, faite de `[[Nom]]`, n'en est pas : ce sont des noms.
///
/// Les liens de chaque document sont relevés hors du fil principal ; seuls les documents modifiés
/// sont relus. Les relevés sont gardés dans la base locale (table `liens`, 1.6) : au lancement,
/// rien n'est relu qui n'a pas changé, et un document que l'iPhone a libéré dans iCloud garde ses
/// liens sans être rapatrié. Rien ne s'écrit dans le coffre.
@MainActor
final class LiensCoffre: ObservableObject {
    static let partage = LiensCoffre()

    /// Change à chaque relevé qui change les liens.
    @Published private(set) var revision = 0

    /// Ce qu'un document cite : « c:<chemin> » (un lien `mdviewer://coffre/`) ou « n:<nom plié> »
    /// (un `[[ ]]`), avec la date de modification lue.
    private var releves: [String: (modifie: Date, cibles: [String])] = [:]
    /// Résolus une fois par relevé : document → documents qu'il cite, document → ceux qui le citent.
    private var sortants: [String: [String]] = [:]
    private var entrants: [String: [String]] = [:]
    private var tache: Task<Void, Never>?
    /// Les relevés de la base ont été repris (une fois par lancement).
    private var baseLue = false

    // MARK: - Les adresses

    nonisolated static let prefixe = "mdviewer://coffre/"

    /// Le chemin d'un document depuis la racine du coffre.
    nonisolated static func chemin(_ r: VaultReport) -> String {
        r.subfolder.isEmpty ? r.name : r.subfolder + "/" + r.name
    }

    /// Le lien md Viewer d'un document, et d'une de ses sections si l'on veut.
    nonisolated static func lien(_ r: VaultReport, section: String? = nil) -> String {
        RessourcesMCPCoffre.uriDocument(chemin(r)) + (section.map { "#" + $0 } ?? "")
    }

    /// Le document du coffre d'un fichier ouvert, s'il en est un.
    static func rapport(pour url: URL?, vault: VaultStore) -> VaultReport? {
        guard let url, let racine = vault.resolveFolder() else { return nil }
        let r = racine.cheminSansDisque.precomposedStringWithCanonicalMapping
        let p = url.cheminSansDisque.precomposedStringWithCanonicalMapping
        guard p.hasPrefix(r + "/") else { return nil }
        let relatif = String(p.dropFirst(r.count + 1))
        return vault.reports.first { chemin($0).precomposedStringWithCanonicalMapping == relatif }
    }

    // MARK: - Résoudre

    /// Le document d'un chemin du coffre (« 2026/11/rapport.md ») : le chemin d'abord, sinon le seul
    /// document de même nom de fichier — il a pu être rangé ailleurs. Jamais hors du coffre.
    static func resoudre(chemin brut: String, vault: VaultStore) -> VaultReport? {
        let c = brut.trimmingCharacters(in: CharacterSet(charactersIn: "/ ")).precomposedStringWithCanonicalMapping
        guard !c.isEmpty, !c.split(separator: "/").contains(where: { $0 == ".." || $0 == "." }) else { return nil }
        if let r = vault.reports.first(where: { chemin($0).precomposedStringWithCanonicalMapping == c }) { return r }
        let nom = (c as NSString).lastPathComponent
        let memes = vault.reports.filter { $0.name.precomposedStringWithCanonicalMapping == nom }
        return memes.count == 1 ? memes[0] : nil
    }

    /// Le document d'un `[[Titre]]` : par le nom du fichier, sans l'extension, sans casse ni accents ;
    /// un chemin (« 2026/11/rapport ») vaut aussi. Le plus récent si plusieurs portent ce nom.
    static func resoudre(nom brut: String, vault: VaultStore) -> VaultReport? {
        let n = plier(brut)
        guard !n.isEmpty else { return nil }
        if n.contains("/"), let r = vault.reports.first(where: { plier(sansExtension(chemin($0))) == n }) { return r }
        return vault.reports.first { plier(sansExtension($0.name)) == n }
    }

    nonisolated static func plier(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespaces)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .precomposedStringWithCanonicalMapping
    }

    nonisolated static func sansExtension(_ s: String) -> String {
        let e = (s as NSString).pathExtension.lowercased()
        return ["md", "markdown", "txt", "text"].contains(e) ? (s as NSString).deletingPathExtension : s
    }

    private static func resoudre(cible: String, vault: VaultStore) -> VaultReport? {
        if cible.hasPrefix("c:") { return resoudre(chemin: String(cible.dropFirst(2)), vault: vault) }
        if cible.hasPrefix("n:") { return resoudre(nom: String(cible.dropFirst(2)), vault: vault) }
        return nil
    }

    // MARK: - Relever

    /// Les cibles des liens d'un texte, dans l'ordre, sans doublon.
    nonisolated static func extraire(_ brut: String) -> [String] {
        guard brut.contains(prefixe) || brut.contains("[[") else { return [] }
        let texte = sansCommentaires(sansBlocsDeCode(sansSectionEntites(AnnotationsIntegrees.sans(brut))))
        var cibles: [String] = []
        var vues = Set<String>()
        func garder(_ c: String) { if vues.insert(c).inserted { cibles.append(c) } }
        let ns = texte as NSString
        if let re = try? NSRegularExpression(pattern: #"mdviewer://coffre/([^\s)\]>"'#?]+)"#, options: [.caseInsensitive]) {
            for m in re.matches(in: texte, range: NSRange(location: 0, length: ns.length)) {
                let brut = ns.substring(with: m.range(at: 1))
                let c = brut.removingPercentEncoding ?? brut
                garder("c:" + c.precomposedStringWithCanonicalMapping)
            }
        }
        if let re = try? NSRegularExpression(pattern: #"\[\[([^\]\|#\n]+)(?:#[^\]\|\n]*)?(?:\|[^\]\n]*)?\]\]"#) {
            for m in re.matches(in: texte, range: NSRange(location: 0, length: ns.length)) {
                let n = plier(ns.substring(with: m.range(at: 1)))
                if !n.isEmpty { garder("n:" + n) }
            }
        }
        return cibles
    }

    /// Le texte sans ses blocs de code (```…``` et ~~~…~~~) : les marqueurs d'une carte
    /// (`marker: … [[Lieu · rôle]]` dans un bloc ```leaflet```) ne sont pas des liens, et comptaient
    /// comme des liens morts (recette MCP du 2/12/2026 : 17 lieux « introuvables » sur une synthèse).
    nonisolated static func sansBlocsDeCode(_ texte: String) -> String {
        guard texte.contains("```") || texte.contains("~~~") else { return texte }
        var garde: [Substring] = []
        var cloture: String?
        for ligne in texte.split(separator: "\n", omittingEmptySubsequences: false) {
            let t = ligne.drop { $0 == " " }
            if let c = cloture {
                if t.hasPrefix(c) { cloture = nil }
                continue
            }
            if t.hasPrefix("```") { cloture = "```"; continue }
            if t.hasPrefix("~~~") { cloture = "~~~"; continue }
            garde.append(ligne)
        }
        return garde.joined(separator: "\n")
    }

    /// Le texte sans ses commentaires HTML (`<!-- … -->`), que le lecteur ne montre pas : le mode
    /// d'emploi du modèle « Contact » cite `[[Prénom Nom]]`, qui comptait comme un lien mort (essai
    /// du 16/12/2026).
    nonisolated static func sansCommentaires(_ texte: String) -> String {
        guard texte.contains("<!--") else { return texte }
        return texte.replacingOccurrences(of: #"<!--[\s\S]*?-->"#, with: "", options: .regularExpression)
    }

    /// Le texte sans la section « Entités » d'un rapport fornews (jusqu'au titre de niveau 2 suivant).
    nonisolated static func sansSectionEntites(_ texte: String) -> String {
        guard let r = texte.range(of: #"(?m)^##[ \t]+(Entités|Entities|Entitäten|Entidades|Entità)[ \t]*$"#,
                                  options: .regularExpression) else { return texte }
        let reste = texte[r.upperBound...]
        if let suite = reste.range(of: #"(?m)^##[ \t]+\S"#, options: .regularExpression) {
            return String(texte[..<r.lowerBound]) + String(reste[suite.lowerBound...])
        }
        return String(texte[..<r.lowerBound])
    }

    /// La version du relevé : 2 depuis que les blocs de code sont ignorés (2/12/2026).
    private static let versionReleve = 2
    private static let cleVersion = "okia.liens.versionReleve"

    /// Relève les liens des documents nouveaux ou modifiés, oublie ceux qui ont disparu, puis
    /// résout. Un relevé en cours est attendu plutôt que relancé.
    func actualiser(_ vault: VaultStore) async {
        if let tache { await tache.value; return }
        let t = Task { [weak self] in
            guard let self else { return }
            guard let racine = await vault.racineHorsFil() else { return }
            var change = false
            if !baseLue {
                baseLue = true
                // Les relevés d'une version antérieure du relevé se refont (une seule fois) : ils
                // gardaient les marqueurs de carte pris pour des liens.
                if UserDefaults.standard.integer(forKey: Self.cleVersion) == Self.versionReleve {
                    let gardes = await Task.detached(priority: .utility) { BaseCoffre.partage.liens() }.value
                    for (id, g) in gardes where releves[id] == nil { releves[id] = g; change = true }
                } else {
                    UserDefaults.standard.set(Self.versionReleve, forKey: Self.cleVersion)
                }
            }
            // Présents : tout le coffre, même ce qui est resté dans iCloud (ses liens gardés valent).
            let presents = Set(vault.reports.map(\.id))
            var partis: [String] = []
            for id in releves.keys where !presents.contains(id) { releves[id] = nil; partis.append(id); change = true }
            // À lire : ce qui est sur l'appareil, nouveau ou modifié — jamais un fichier à rapatrier.
            let aLire = vault.reports.filter { r in
                r.downloaded && !r.libere && (releves[r.id].map { $0.modifie < r.modified } ?? true)
            }
            #if DEBUG
            print("[liens] relevés gardés :", releves.count, "· à lire :", aLire.count)
            #endif
            if !aLire.isEmpty {
                let lus = await Task.detached(priority: .utility) { () -> [(String, Date, [String])] in
                    let acces = racine.startAccessingSecurityScopedResource()
                    defer { if acces { racine.stopAccessingSecurityScopedResource() } }
                    return aLire.map { r in
                        let url = r.url(dans: racine)
                        let texte = (try? Data(contentsOf: url)).map { String(decoding: $0, as: UTF8.self) } ?? ""
                        return (r.id, r.modified, Self.extraire(texte))
                    }
                }.value
                for (id, modifie, cibles) in lus {
                    if releves[id]?.cibles != cibles { change = true }
                    releves[id] = (modifie, cibles)
                }
                let ecrits = lus.map { (id: $0.0, modifie: $0.1, cibles: $0.2) }
                let retires = partis
                Task.detached(priority: .utility) { BaseCoffre.partage.enregistrerLiens(ecrits, retirer: retires) }
            } else if !partis.isEmpty {
                let retires = partis
                Task.detached(priority: .utility) { BaseCoffre.partage.enregistrerLiens([], retirer: retires) }
            }
            if change || sortants.isEmpty && !releves.isEmpty { resoudreTout(vault) }
        }
        tache = t
        await t.value
        tache = nil
    }

    private func resoudreTout(_ vault: VaultStore) {
        var s: [String: [String]] = [:], e: [String: [String]] = [:]
        var resolues: [String: VaultReport?] = [:]
        for (id, releve) in releves {
            for c in releve.cibles {
                let r: VaultReport?
                if let deja = resolues[c] { r = deja } else { r = Self.resoudre(cible: c, vault: vault); resolues[c] = r }
                guard let r, r.id != id else { continue }
                if !(s[id]?.contains(r.id) ?? false) { s[id, default: []].append(r.id) }
                if !(e[r.id]?.contains(id) ?? false) { e[r.id, default: []].append(id) }
            }
        }
        sortants = s
        entrants = e
        revision += 1
    }

    // MARK: - Lire

    /// Les documents qui citent celui-ci, du plus récent au plus ancien.
    func citePar(_ r: VaultReport, vault: VaultStore) -> [VaultReport] {
        let ids = Set(entrants[r.id] ?? [])
        return vault.reports.filter { ids.contains($0.id) }
    }

    /// Les documents que celui-ci cite (ceux qui existent), dans l'ordre du coffre.
    func cites(_ r: VaultReport, vault: VaultStore) -> [VaultReport] {
        let ids = Set(sortants[r.id] ?? [])
        return vault.reports.filter { ids.contains($0.id) }
    }

    /// Les liens de ce document qui ne mènent à aucun document du coffre (leur cible telle qu'écrite).
    func introuvables(_ r: VaultReport, vault: VaultStore) -> [String] {
        (releves[r.id]?.cibles ?? []).filter { Self.resoudre(cible: $0, vault: vault) == nil }
            .map { String($0.dropFirst(2)) }
    }
}
