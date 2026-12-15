import Foundation

/// A previously opened document. Either a local file (security-scoped bookmark) or a
/// remote report opened via mdviewer://open?url= (stored as its HTTPS URL).
struct RecentFile: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var bookmark: Data?            // local files
    var remoteURLString: String?   // remote reports (mdviewer://open?url=)
    let openedAt: Date

    var isRemote: Bool { remoteURLString != nil }
}

/// Persists the list of recently opened Markdown documents (most-recent first).
/// On iOS, bookmarks created from document-picker / open-in URLs are security-scoped by default.
@MainActor
final class RecentFilesStore: ObservableObject {
    /// Les mêmes récents dans toutes les fenêtres (1.4).
    static let partage = RecentFilesStore()

    @Published private(set) var items: [RecentFile] = []

    /// Les signets déjà résolus, et leurs chemins. Résoudre un signet touche au disque : pour un
    /// document d'un partage réseau (l'iMac à travers Tailscale), c'est un aller-retour, parfois
    /// une attente de plusieurs secondes si le partage dort. L'accueil le faisait pour chaque carte,
    /// sur le fil principal, à chaque affichage — il se figeait (Patrick, 12/11/2026).
    private var resolus: [UUID: URL] = [:]
    private var chemins: [UUID: String] = [:]

    private let key = "okia.recentFiles"
    private let maxItems = 12

    init() { load() }

    /// Remember a local file (security-scoped bookmark).
    func add(url: URL) {
        guard let data = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        else { return }
        add(url: url, signet: data)
    }

    /// Le même, avec un signet fait hors du fil principal (`DocumentStore.ouvrirHorsFil`) : sur un
    /// partage réseau, le faire ici figeait l'écran.
    func add(url: URL, signet data: Data) {
        // Une pensée a son mur : elle n'entre pas dans les récents du coffre (Patrick, 15/12/2026 :
        // « Attention une idée est arrivée dans le coffre »).
        if FichiersPensees.estFichierPensee(url.path) { return }
        let chemin = Self.cle(Self.chemin(url))
        insert(RecentFile(name: url.lastPathComponent, bookmark: data, remoteURLString: nil, openedAt: Date())) { item in
            guard item.bookmark != nil else { return false }
            // Un signet qui ne se résout plus (fichier supprimé, déplacé hors d'atteinte) ne désigne
            // plus rien : du même nom, il cède la place.
            guard let u = self.cheminSansEffet(item) else { return item.name == url.lastPathComponent }
            return u == chemin
        }
    }

    /// Remember a remote report (re-downloaded on reopen).
    func addRemote(url: URL, name: String) {
        insert(RecentFile(name: name, bookmark: nil, remoteURLString: url.absoluteString, openedAt: Date())) {
            $0.remoteURLString == url.absoluteString
        }
    }

    /// Un récent par DOCUMENT, pas par nom : deux « Rapport.md » de dossiers différents restent l'un
    /// et l'autre ; le dédoublonnage par nom chassait le premier dès qu'on ouvrait le second
    /// (Patrick, 31/10/2026). `memeDocument` dit quelles entrées désignent le document ajouté.
    private func insert(_ file: RecentFile, memeDocument: (RecentFile) -> Bool) {
        var next = items.filter { !memeDocument($0) }
        next.insert(file, at: 0)
        if next.count > maxItems { next = Array(next.prefix(maxItems)) }
        items = next
        save()
    }

    /// Resolves a local recent entry back to a usable URL. Remote entries return nil
    /// (the caller reopens them via their `remoteURLString`).
    func resolve(_ item: RecentFile) -> URL? {
        if let u = resolus[item.id] { return u }
        guard let bookmark = item.bookmark else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: [],
                                 relativeTo: nil, bookmarkDataIsStale: &stale)
        else { return nil }
        if stale, url.startAccessingSecurityScopedResource() {
            defer { url.stopAccessingSecurityScopedResource() }
            if let fresh = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil),
               let idx = items.firstIndex(of: item) {
                items[idx] = RecentFile(id: item.id, name: item.name, bookmark: fresh,
                                        remoteURLString: nil, openedAt: item.openedAt)
                save()
            }
        }
        resolus[item.id] = url
        suivreLeNom(item, url)
        return url
    }

    /// Pour l'accueil : la résolution se fait hors du fil principal, sans jamais monter de volume (un
    /// partage absent ne fait pas attendre une carte), et elle est gardée.
    func resoudreHorsFil(_ item: RecentFile) async -> URL? {
        if let u = resolus[item.id] { return u }
        guard let b = item.bookmark else { return nil }
        let u = await Task.detached(priority: .utility) { () -> URL? in
            var perime = false
            return try? URL(resolvingBookmarkData: b, options: [.withoutMounting], relativeTo: nil,
                            bookmarkDataIsStale: &perime)
        }.value
        if let u { resolus[item.id] = u; suivreLeNom(item, u) }
        return u
    }

    /// Pour la vignette d'une carte : le fichier résolu, sinon le chemin noté dans son signet (un
    /// partage déconnecté) — assez pour retrouver la vignette gardée.
    func cheminPourVignette(_ item: RecentFile) async -> URL? {
        if let u = await resoudreHorsFil(item) { return u }
        return item.bookmark.flatMap { URL.resourceValues(forKeys: [.pathKey], fromBookmarkData: $0)?.path }
            .map { URL(fileURLWithPath: $0) }
    }

    /// Pour ouvrir un récent : la résolution se fait hors du fil principal, et peut monter le volume
    /// (au contraire de `resoudreHorsFil`) — on attend ce document-là, le bandeau d'ouverture le dit.
    func resoudrePourOuvrir(_ item: RecentFile) async -> URL? {
        if let u = resolus[item.id] { return u }
        guard let b = item.bookmark else { return nil }
        let u = await Task.detached(priority: .userInitiated) { () -> URL? in
            var perime = false
            return try? URL(resolvingBookmarkData: b, options: [], relativeTo: nil, bookmarkDataIsStale: &perime)
        }.value
        if let u { resolus[item.id] = u }
        return u
    }

    /// Ce fichier est-il parmi les récents ? (1.7 : un document renommé d'après son titre.)
    func contient(url: URL) -> Bool {
        let chemin = Self.cle(Self.chemin(url))
        return items.contains { item in
            item.bookmark != nil && cheminSansEffet(item) == chemin
        }
    }

    /// 1.7 : un récent dont le signet a noté ce chemin (sans résoudre le signet : le fichier a pu
    /// partir sous un autre nom).
    func contientNote(url: URL) -> Bool {
        let chemin = Self.cle(Self.chemin(url))
        return items.contains { cheminNote($0).map(Self.cle) == chemin }
    }

    /// 1.7 — Un document renommé ailleurs (sur le Mac du coffre, par un autre appareil) : son récent
    /// garde sa place et sa date, avec le nouveau nom et un signet sur le nouveau fichier.
    func remplacer(_ avant: URL, par apres: URL) {
        let ancien = Self.cle(Self.chemin(avant)), nouveau = Self.cle(Self.chemin(apres))
        guard let i = items.firstIndex(where: { item in
            guard item.bookmark != nil else { return false }
            if cheminNote(item).map(Self.cle) == ancien { return true }
            return resolus[item.id].map(Self.cle) == nouveau || resolus[item.id].map(Self.cle) == ancien
        }), let signet = try? apres.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        else { return }
        let item = items[i]
        resolus[item.id] = nil
        chemins[item.id] = nil
        items[i] = RecentFile(id: item.id, name: apres.lastPathComponent, bookmark: signet, remoteURLString: nil,
                              openedAt: item.openedAt)
        // Un autre récent du nouveau fichier : un seul reste.
        items.removeAll { $0.id != item.id && $0.bookmark != nil && cheminNote($0).map(Self.cle) == nouveau }
        save()
    }

    /// Un signet qui a suivi son fichier renommé (iCloud, un dossier local) : le récent prend le nom
    /// du fichier, au lieu de garder celui de sa première ouverture (« Sans titre »).
    private func suivreLeNom(_ item: RecentFile, _ url: URL) {
        let nom = url.lastPathComponent
        guard !nom.isEmpty, nom != item.name, let i = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[i].name = nom
        save()
    }

    /// Retire des récents le fichier qu'on va supprimer : son signet le suivrait jusqu'à la corbeille.
    func retirer(url: URL) {
        let chemin = Self.cle(Self.chemin(url))
        let avant = items.count
        items.removeAll { item in
            item.bookmark != nil && cheminSansEffet(item) == chemin
        }
        if items.count != avant { save() }
    }

    /// Le dossier d'un récent local, pour distinguer deux récents du même nom ; nil pour un rapport
    /// distant ou un signet qui ne se résout plus. Sans effet : appelé pendant l'affichage.
    func dossier(_ item: RecentFile) -> String? {
        cheminSansEffet(item).map { (($0 as NSString).deletingLastPathComponent as NSString).lastPathComponent }
    }

    private static func chemin(_ url: URL) -> String {
        url.standardizedFileURL.resolvingSymlinksInPath().path
    }

    /// Un chemin comparable sans toucher au disque : `.` et `..` retirés, et `/private/var` lu comme
    /// `/var` (les deux désignent le même dossier sur iOS ; `chemin` le savait en suivant le lien
    /// sur le disque, ce qu'un volume hors d'atteinte fait attendre).
    nonisolated static func cle(_ url: URL) -> String { cle(url.path) }
    nonisolated static func cle(_ chemin: String) -> String {
        var c = URL(fileURLWithPath: chemin).standardized.path
        for prefixe in ["/private/var/", "/private/tmp/"] where c.hasPrefix(prefixe) {
            c = String(c.dropFirst("/private".count))
        }
        return c
    }

    /// Le chemin d'un récent local tel que son signet l'a noté, sans le résoudre ni toucher au disque.
    func cheminNote(_ item: RecentFile) -> URL? {
        if let c = chemins[item.id] { return URL(fileURLWithPath: c) }
        return item.bookmark.flatMap { URL.resourceValues(forKeys: [.pathKey], fromBookmarkData: $0)?.path }
            .map { URL(fileURLWithPath: $0) }
    }

    /// La clé du chemin d'un récent local (`cle`), sans toucher au disque : le signet déjà résolu, sinon
    /// le chemin noté dans le signet. Il le résolvait : sur le fil principal, à chaque document ouvert
    /// et pour chaque récent. Un récent d'un volume hors d'atteinte (un partage réseau, en mode Avion)
    /// faisait parcourir au système ses volumes montés ; l'écran se figeait, et iOS tuait l'app au bout
    /// de dix secondes (Patrick, 15/12/2026, build 324 sur le Duo : « J'ai mis le mode avion et tout
    /// s'est bloqué » — `RecentFilesStore.add` → `URL(resolvingBookmarkData:)` → `getattrlist`).
    private func cheminSansEffet(_ item: RecentFile) -> String? {
        if let c = chemins[item.id] { return c }
        if let u = resolus[item.id] {
            let c = Self.cle(u)
            chemins[item.id] = c
            return c
        }
        return cheminNote(item).map(Self.cle)
    }

    func remove(_ item: RecentFile) {
        items.removeAll { $0.id == item.id }
        save()
    }

    func clear() {
        items = []
        save()
    }

    private func load() {
        #if DEBUG
        if ModeDemo.actif { return }   // l'accueil de démonstration n'a pas de récents
        #endif
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([RecentFile].self, from: data) else { return }
        // Celles qui y sont entrées avant le build 327 en sortent, sans toucher au disque.
        items = decoded.filter { item in !(cheminNote(item).map { FichiersPensees.estFichierPensee($0.path) } ?? false) }
        if items.count != decoded.count { save() }
    }

    private func save() {
        #if DEBUG
        if ModeDemo.actif { return }
        #endif
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: key)
        }
        // 1.7 : le widget des documents récents.
        WidgetDocuments.publier()
    }
}
