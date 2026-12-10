import Foundation

/// 1.7 — Les coffres Obsidian (relevé du 10/12/2026, avant tout message sur r/ObsidianMD). Coller une
/// image dans Obsidian écrit `![[photo.png]]` : une inclusion que md Viewer lisait comme un lien wiki,
/// « !photo.png » au lieu de l'image. Obsidian retrouve ces fichiers PAR LEUR NOM dans tout le coffre,
/// en commençant par le dossier des pièces jointes de ses réglages (`.obsidian/app.json`).
enum CoffreObsidian {
    nonisolated static let extensionsImage: Set<String> =
        ["png", "jpg", "jpeg", "gif", "webp", "svg", "heic", "heif", "avif", "bmp", "tif", "tiff"]

    private static let inclusion = try! NSRegularExpression(pattern: #"!\[\[([^\]\|\n]+?)(?:\|([^\]\n]*))?\]\]"#)
    private static let blocCode = try! NSRegularExpression(pattern: #"(?m)^ {0,3}(```|~~~)[\s\S]*?^ {0,3}\1"#)
    private static let taille = try! NSRegularExpression(pattern: #"^\d+(\s*x\s*\d+)?$"#)

    /// Le coffre Obsidian du document : le premier dossier parent qui contient `.obsidian`, sans
    /// remonter au-dessus du coffre de md Viewer.
    nonisolated static func racine(de document: URL, borne: URL?) -> URL? {
        let fm = FileManager.default
        var d = document.deletingLastPathComponent().standardizedFileURL
        let limite = borne?.standardizedFileURL.path
        for _ in 0..<16 {
            var dossier: ObjCBool = false
            if fm.fileExists(atPath: d.appendingPathComponent(".obsidian").path, isDirectory: &dossier), dossier.boolValue { return d }
            if let limite, d.path == limite || !d.path.hasPrefix(limite + "/") { return nil }
            let parent = d.deletingLastPathComponent()
            if parent.path == d.path { return nil }
            d = parent
        }
        return nil
    }

    /// Le dossier des pièces jointes réglé dans Obsidian (`attachmentFolderPath`) ; nil sans réglage.
    /// `/` : la racine du coffre ; `./` : le dossier du document ; `./sous` : un sous-dossier du
    /// document ; sinon un chemin depuis la racine du coffre.
    nonisolated static func dossierPiecesJointes(pour document: URL, obsidian: URL) -> URL? {
        guard let data = try? Data(contentsOf: obsidian.appendingPathComponent(".obsidian/app.json")),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let brut = json["attachmentFolderPath"] as? String else { return nil }
        let valeur = brut.trimmingCharacters(in: .whitespaces)
        if valeur.isEmpty || valeur == "/" { return valeur.isEmpty ? nil : obsidian }
        let ici = document.deletingLastPathComponent()
        if valeur == "." || valeur == "./" { return ici }
        if valeur.hasPrefix("./") {
            return ici.appendingPathComponent(String(valeur.dropFirst(2)).trimmingCharacters(in: CharacterSet(charactersIn: "/")), isDirectory: true)
        }
        return obsidian.appendingPathComponent(valeur.trimmingCharacters(in: CharacterSet(charactersIn: "/")), isDirectory: true)
    }

    /// Le fichier d'une inclusion : un chemin depuis la racine du coffre ou le document, sinon le
    /// dossier des pièces jointes, le dossier du document et son `images/`, puis tout le coffre par
    /// le nom — le plus proche du document d'abord.
    nonisolated static func trouver(_ cible: String, document: URL, coffre: URL?) -> URL? {
        let fm = FileManager.default
        let ici = document.deletingLastPathComponent()
        let obsidian = racine(de: document, borne: coffre)
        let base = obsidian ?? coffre
        var candidats: [URL] = []
        if cible.contains("/") {
            if let base { candidats.append(base.appendingPathComponent(cible)) }
            candidats.append(ici.appendingPathComponent(cible))
        }
        let nom = (cible as NSString).lastPathComponent
        if let obsidian, let pj = dossierPiecesJointes(pour: document, obsidian: obsidian) {
            candidats.append(pj.appendingPathComponent(nom))
        }
        candidats += [ici.appendingPathComponent(nom), ici.appendingPathComponent("images").appendingPathComponent(nom)]
        if let u = candidats.first(where: { fm.fileExists(atPath: $0.path) }) { return u.standardizedFileURL }
        guard let base else { return nil }
        let trouves = index(de: base)[nom.lowercased()] ?? []
        let depuis = ici.standardizedFileURL.pathComponents
        return trouves.max { a, b in prefixeCommun(a.pathComponents, depuis) < prefixeCommun(b.pathComponents, depuis) }
    }

    nonisolated private static func prefixeCommun(_ a: [String], _ b: [String]) -> Int {
        var n = 0
        while n < min(a.count, b.count), a[n] == b[n] { n += 1 }
        return n
    }

    /// Les images d'un coffre, par nom en minuscules : relu au plus toutes les 30 secondes (l'aperçu
    /// de l'éditeur se rend à chaque pause de la frappe).
    nonisolated(unsafe) private static var index: [String: (date: Date, noms: [String: [URL]])] = [:]
    private static let verrou = NSLock()

    nonisolated private static func index(de base: URL) -> [String: [URL]] {
        let cle = base.standardizedFileURL.path
        verrou.lock()
        if let deja = index[cle], Date().timeIntervalSince(deja.date) < 30 { verrou.unlock(); return deja.noms }
        verrou.unlock()
        var noms: [String: [URL]] = [:]
        var vus = 0
        if let e = FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil,
                                                  options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
            for case let u as URL in e {
                vus += 1
                if vus > 200_000 { break }
                guard extensionsImage.contains(u.pathExtension.lowercased()) else { continue }
                noms[u.lastPathComponent.lowercased(), default: []].append(u.standardizedFileURL)
            }
        }
        verrou.lock()
        index[cle] = (Date(), noms)
        verrou.unlock()
        return noms
    }

    /// Le texte, ses inclusions d'images `![[photo.png|300]]` changées en liens Markdown
    /// `![photo|300](chemin/relatif.png)` — que la suite du rendu sait lire, largeur comprise. Une
    /// image introuvable garde son nom comme chemin : l'aperçu de l'éditeur le montre. Les blocs de
    /// code ne sont pas touchés ; une note incluse (`![[note]]`) non plus.
    nonisolated static func convertirInclusions(_ texte: String, document: URL, coffre: URL?) -> String {
        guard texte.contains("![[") else { return texte }
        let ns = texte as NSString
        let tout = NSRange(location: 0, length: ns.length)
        let codes = blocCode.matches(in: texte, range: tout).map(\.range)
        let ici = document.deletingLastPathComponent()
        var sortie = ""
        var depuis = 0
        for m in inclusion.matches(in: texte, range: tout) {
            guard !codes.contains(where: { NSIntersectionRange($0, m.range).length > 0 }) else { continue }
            let brut = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespaces)
            let cible = brut.components(separatedBy: "#")[0]
            guard extensionsImage.contains((cible as NSString).pathExtension.lowercased()) else { continue }
            let option = m.range(at: 2).location == NSNotFound ? "" :
                ns.substring(with: m.range(at: 2)).trimmingCharacters(in: .whitespaces)
            let nom = ((cible as NSString).lastPathComponent as NSString).deletingPathExtension
            let estTaille = taille.firstMatch(in: option, range: NSRange(location: 0, length: (option as NSString).length)) != nil
            let legende = (estTaille ? nom + "|" + option.replacingOccurrences(of: " ", with: "") : (option.isEmpty ? nom : option))
                .replacingOccurrences(of: "[\\[\\]]", with: "", options: .regularExpression)
            let lien = trouver(cible, document: document, coffre: coffre)
                .map { cheminRelatif(de: $0, depuis: ici) }
                ?? cible.split(separator: "/").map { encoder(String($0)) }.joined(separator: "/")
            sortie += ns.substring(with: NSRange(location: depuis, length: m.range.location - depuis))
            sortie += "![\(legende)](\(lien))"
            depuis = m.range.location + m.range.length
        }
        guard depuis > 0 else { return texte }
        return sortie + ns.substring(from: depuis)
    }

    /// Le chemin relatif d'un fichier depuis le dossier d'un document, prêt pour un lien Markdown.
    nonisolated static func cheminRelatif(de cible: URL, depuis dossier: URL) -> String {
        let a = dossier.standardizedFileURL.resolvingSymlinksInPath().pathComponents
        let b = cible.standardizedFileURL.resolvingSymlinksInPath().pathComponents
        var commun = 0
        while commun < min(a.count, b.count), a[commun] == b[commun] { commun += 1 }
        let parties = Array(repeating: "..", count: a.count - commun) + b[commun...]
        // Les noms rendus par le système de fichiers sont décomposés (« Pie\u{300}ces ») : composés, le
        // lien reste celui qu'on aurait tapé.
        return parties.map { encoder($0.precomposedStringWithCanonicalMapping) }.joined(separator: "/")
    }

    /// Une partie de chemin sans espace ni parenthèse : le lien Markdown ne se coupe pas.
    nonisolated static func encoder(_ partie: String) -> String {
        var permis = CharacterSet.urlPathAllowed
        permis.remove(charactersIn: "()/ ")
        return partie.addingPercentEncoding(withAllowedCharacters: permis) ?? partie
    }
}
