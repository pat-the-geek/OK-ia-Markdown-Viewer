import Foundation
import SwiftUI

/// 1.7 — Les Pensées : des notes simples, comme des post-it (TACHES-1.8.md, « Les Pensées » ;
/// Patrick, 15/12/2026 : « On fait le cœur dans la 1.7 »).
///
/// **Un fichier par pensée**, un petit `.md` du coffre, nommé par sa date, sans titre à choisir :
/// `coffre md viewer/Pensées/AAAA/MM/2026-12-15 08.12.md`. Lisible partout, synchronisé comme le
/// reste ; la recherche le voit. L'en-tête garde la date, la couleur du papier et, pour une pensée
/// qu'un assistant a écrite, son nom :
///
/// ```
/// ---
/// date: 2026-12-15T08:12:05+01:00
/// couleur: "#FCE79A"
/// genre: pensée
/// ---
///
/// Le texte, en mini Markdown : **gras**, *italique*, listes, [[Titre]] et liens web.
/// ```
///
/// Le lien va dans un seul sens, de la pensée vers le document (`[[Titre]]`). Sur un appareil relié,
/// les pensées sont celles du Mac du coffre : elles arrivent toutes (elles sont minuscules) et
/// restent lisibles sans réseau ; une pensée écrite sans réseau attend le retour du Mac.
struct Pensee: Identifiable, Equatable, Sendable, Codable {
    /// Son chemin sous la racine du coffre ; « attente:<uuid> » pour une pensée pas encore reçue
    /// par le Mac (appareil relié, sans réseau).
    var chemin: String
    var id: String { chemin }
    var date: Date
    /// « #RRGGBB ».
    var couleur: String
    /// Le texte, sans l'en-tête.
    var texte: String
    /// L'assistant qui l'a écrite (MCP) ; nil : l'utilisateur.
    var auteur: String?
    /// Écrite ici sans réseau : elle attend le Mac du coffre.
    var enAttente: Bool = false
    /// 1.7 : une tâche laissée à un agent (MCP), et ce qu'il en a fait.
    var tache: TachePensee? = nil

    /// Les documents qu'elle cite (`[[Titre]]`), dans l'ordre, sans doublon.
    var liens: [String] { FichiersPensees.liens(texte) }
}

/// 1.7 — Une tâche laissée à un agent dans une pensée (Patrick, 15/12/2026 : « Si une IA peut lire
/// mes pensées : est-ce que je peux lui laisser une tâche à faire ? », puis « l'IA répond par un
/// document dans le coffre, et le lien et la vignette du document sont mis dans la note. Et dans la
/// note on met le nom de l'agent, la date et l'heure de la tâche accomplie »).
///
/// Dans l'en-tête du fichier, en clair et dans aucune langue en particulier :
/// ```
/// tache: agent                  ← à effectuer
/// tache: faite                  ← accomplie, avec :
/// tache_par: "Claude"
/// tache_le: 2026-12-15T18:42:00+01:00
/// tache_document: "coffre md viewer/Réponse.md"
/// ```
/// L'agent rend son travail dans un document du coffre ; la clore est la seule écriture qu'il fasse
/// dans une pensée (`mdviewer_complete_task`) : l'en-tête, et le lien `[[Titre]]` du document à la
/// fin du texte. Les tâches planifiées, c'est l'utilisateur qui les crée dans son assistant.
struct TachePensee: Equatable, Sendable, Codable {
    var faite = false
    /// L'agent qui l'a accomplie.
    var agent: String?
    var le: Date?
    /// Le chemin du document de réponse, depuis la racine du coffre.
    var document: String?

    /// Le titre du document de réponse : son nom de fichier, sans extension.
    var titreDocument: String? {
        document.map { (($0 as NSString).lastPathComponent as NSString).deletingPathExtension.precomposedStringWithCanonicalMapping }
    }

    /// « Tâche accomplie par Claude le 15/12/2026 à 18:42 », ou « Tâche à effectuer par un agent ».
    var mention: String {
        guard faite else { return tr("Tâche à effectuer par un agent") }
        let jour = le.map { $0.formatted(date: .numeric, time: .omitted) } ?? ""
        let heure = le.map { $0.formatted(date: .omitted, time: .shortened) } ?? ""
        return tr("Tâche accomplie par %@ le %@ à %@", agent ?? tr("un agent"), jour, heure)
    }
}

// MARK: - La palette

/// Les couleurs des vrais blocs, nommées en français et en anglais (le MCP accepte les deux).
enum PalettePensees {
    struct Couleur: Identifiable, Hashable, Sendable {
        let code: String
        let fr: String
        let en: String
        var id: String { code }
    }

    static let couleurs: [Couleur] = [
        Couleur(code: "#FCE79A", fr: "jaune", en: "yellow"),
        Couleur(code: "#FFCF9E", fr: "orange", en: "orange"),
        Couleur(code: "#F9C0D3", fr: "rose", en: "pink"),
        Couleur(code: "#F6A9A3", fr: "corail", en: "coral"),
        Couleur(code: "#C9E7A7", fr: "vert", en: "green"),
        Couleur(code: "#B8E6D9", fr: "menthe", en: "mint"),
        Couleur(code: "#B5D8F5", fr: "bleu", en: "blue"),
        Couleur(code: "#D7C6F2", fr: "violet", en: "purple"),
        Couleur(code: "#E4E1DA", fr: "gris", en: "grey"),
    ]

    static let parDefaut = "#FCE79A"

    /// Un nom de la palette (français ou anglais, sans casse ni accents) ou un code `#RRGGBB` ;
    /// nil : rien de reconnu.
    static func code(_ demande: String) -> String? {
        let d = demande.trimmingCharacters(in: .whitespacesAndNewlines)
        if let c = normaliser(d) { return c }
        let plie = d.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let synonymes = ["gray": "grey", "lavande": "violet", "lavender": "purple", "rouge": "corail", "red": "coral"]
        let cle = synonymes[plie] ?? plie
        return couleurs.first { $0.fr == cle || $0.en == cle }?.code
    }

    /// « #rrggbb » ou « rrggbb » → « #RRGGBB » ; nil sinon.
    static func normaliser(_ c: String) -> String? {
        var h = c.trimmingCharacters(in: .whitespaces)
        if h.hasPrefix("#") { h.removeFirst() }
        guard h.count == 6, h.allSatisfy(\.isHexDigit) else { return nil }
        return "#" + h.uppercased()
    }

    /// Le nom de la palette d'un code (le plus proche s'il n'y est pas tel quel), dans la langue demandée.
    static func nom(_ code: String, anglais: Bool) -> String {
        let cible = rgb(code)
        let proche = couleurs.min { distance(rgb($0.code), cible) < distance(rgb($1.code), cible) } ?? couleurs[0]
        return anglais ? proche.en : proche.fr
    }

    /// Le nom à l'écran, dans la langue de l'app (les quinze).
    static func nomAffiche(_ code: String) -> String {
        tr(nom(code, anglais: false).capitalized)
    }

    static func rgb(_ code: String) -> (Double, Double, Double) {
        let h = normaliser(code) ?? parDefaut
        let v = Int(h.dropFirst(), radix: 16) ?? 0xFCE79A
        return (Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255)
    }

    private static func distance(_ a: (Double, Double, Double), _ b: (Double, Double, Double)) -> Double {
        (a.0 - b.0) * (a.0 - b.0) + (a.1 - b.1) * (a.1 - b.1) + (a.2 - b.2) * (a.2 - b.2)
    }

    /// Le papier : la couleur, un peu assourdie en mode sombre (sans devenir noire).
    static func papier(_ code: String, sombre: Bool) -> Color {
        let (r, g, b) = rgb(code)
        let k = sombre ? 0.78 : 1.0
        return Color(red: r * k, green: g * k, blue: b * k)
    }

    /// 1.7 — La pastille d'une couleur dans un menu (Patrick, 17/12/2026 : « mettre une pastille
    /// correspondant à la couleur dans le menu pour choisir la couleur ») : un menu teinte ses
    /// icônes d'une seule couleur, les ronds y étaient tous blancs. Une image dessinée, gardée telle
    /// quelle (`.alwaysOriginal`) ; la couleur choisie porte une coche.
    static func pastille(_ code: String, choisie: Bool) -> UIImage {
        let (r, g, b) = rgb(code)
        let fond = UIColor(red: r, green: g, blue: b, alpha: 1)
        let cote: CGFloat = 22
        let image = UIGraphicsImageRenderer(size: CGSize(width: cote, height: cote)).image { _ in
            let rond = UIBezierPath(ovalIn: CGRect(x: 1, y: 1, width: cote - 2, height: cote - 2))
            fond.setFill(); rond.fill()
            UIColor.black.withAlphaComponent(0.18).setStroke(); rond.lineWidth = 1; rond.stroke()
            if choisie, let coche = UIImage(systemName: "checkmark", withConfiguration:
                                                UIImage.SymbolConfiguration(pointSize: 10, weight: .bold))?
                .withTintColor(UIColor(white: 0.16, alpha: 1), renderingMode: .alwaysOriginal) {
                coche.draw(at: CGPoint(x: (cote - coche.size.width) / 2, y: (cote - coche.size.height) / 2))
            }
        }
        return image.withRenderingMode(.alwaysOriginal)
    }

    /// L'encre : sombre sur un papier clair, claire sur un papier foncé (contraste calculé).
    static func encre(_ code: String, sombre: Bool) -> Color {
        let (r, g, b) = rgb(code)
        let k = sombre ? 0.78 : 1.0
        func lin(_ c: Double) -> Double { let c = c * k; return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let lum = 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
        return lum > 0.22 ? Color(red: 0.16, green: 0.15, blue: 0.13) : Color(white: 0.97)
    }
}

// MARK: - Les fichiers

/// Lire et écrire les fichiers des pensées, hors du fil principal.
enum FichiersPensees {

    /// Le dossier des pensées, dans « coffre md viewer » : son nom suit la langue de l'app à la
    /// création ; à la lecture, tous ses noms connus.
    /// Le nom du dossier dans les quinze langues de l'app : un changement de langue ne cache pas les
    /// pensées déjà écrites, et n'ouvre pas un second dossier.
    nonisolated static let nomsConnus = ["Pensées", "Pensees", "Thoughts", "Gedanken", "Pensamientos", "Pensieri",
                                         "ひらめき", "생각", "随想", "Pensamentos", "Gedachten", "Мысли", "Думки",
                                         "Düşünceler", "Suy nghĩ", "विचार"]

    static func nomsDossier(_ courant: String) -> [String] {
        var n = nomsConnus
        if !n.contains(courant) { n.append(courant) }
        return n
    }

    /// Le dossier où écrire : celui qui existe déjà (dans quelque langue qu'il ait été créé), sinon le
    /// nom dans la langue de l'app.
    nonisolated static func dossierOuEcrire(_ courant: String) -> String {
        let base = racine().url.appendingPathComponent(RangementDocuments.dossierDuCoffre, isDirectory: true)
        for n in [courant] + nomsConnus where FileManager.default.fileExists(atPath: base.appendingPathComponent(n).path) {
            return n
        }
        return courant
    }

    /// Un fichier du disque (le coffre, ou la copie reçue du Mac sur un appareil relié) est-il une
    /// pensée : « …/coffre md viewer/<Pensées, dans une des langues>/… » ? Sans toucher au disque.
    nonisolated static func estFichierPensee(_ chemin: String) -> Bool {
        let morceaux = chemin.precomposedStringWithCanonicalMapping.split(separator: "/").map(String.init)
        guard let i = morceaux.lastIndex(of: RangementDocuments.dossierDuCoffre), i + 2 < morceaux.count else { return false }
        let dossier = morceaux[i + 1]
        return nomsConnus.contains { $0.precomposedStringWithCanonicalMapping == dossier }
    }

    /// Un chemin sous la racine du coffre désigne-t-il une pensée ?
    nonisolated static func estPensee(_ chemin: String, noms: [String]) -> Bool {
        // Le disque rend parfois « é » décomposé (NFD) : comparé en forme composée.
        var c = chemin.precomposedStringWithCanonicalMapping
        if c.hasPrefix("coffre:") { c.removeFirst("coffre:".count) }
        while c.hasPrefix("/") { c.removeFirst() }
        let prefixe = RangementDocuments.dossierDuCoffre + "/"
        guard c.hasPrefix(prefixe) else { return false }
        let reste = c.dropFirst(prefixe.count)
        guard let premier = reste.split(separator: "/").first else { return false }
        return noms.contains(String(premier)) && reste.contains("/")
    }

    // MARK: Le texte

    /// L'en-tête et le texte d'un fichier de pensée.
    nonisolated static func analyser(_ brut: String) -> (date: Date?, couleur: String?, auteur: String?, texte: String, tache: TachePensee?) {
        var s = brut.replacingOccurrences(of: "\r\n", with: "\n")
        if s.hasPrefix("\u{FEFF}") { s.removeFirst() }
        var date: Date?, couleur: String?, auteur: String?
        var tache: TachePensee?, par: String?, le: Date?, document: String?
        if s.hasPrefix("---\n"), let fin = s.range(of: "\n---", range: s.index(s.startIndex, offsetBy: 3)..<s.endIndex) {
            let entete = s[s.index(s.startIndex, offsetBy: 4)..<fin.lowerBound]
            for ligne in entete.split(separator: "\n") {
                guard let deux = ligne.firstIndex(of: ":") else { continue }
                let cle = ligne[..<deux].trimmingCharacters(in: .whitespaces).lowercased()
                var valeur = ligne[ligne.index(after: deux)...].trimmingCharacters(in: .whitespaces)
                if valeur.count >= 2, let p = valeur.first, (p == "\"" || p == "'"), valeur.last == p {
                    valeur = String(valeur.dropFirst().dropLast())
                }
                switch cle {
                case "date": date = lireDate(valeur)
                case "couleur", "color": couleur = PalettePensees.code(valeur)
                case "auteur", "author": auteur = valeur.isEmpty ? nil : valeur
                case "tache", "tâche", "task":
                    switch valeur.lowercased() {
                    case "agent", "à faire", "a faire", "pending", "todo": tache = TachePensee()
                    case "faite", "fait", "done": tache = TachePensee(faite: true)
                    default: break
                    }
                case "tache_par", "task_by": par = valeur.isEmpty ? nil : valeur
                case "tache_le", "task_done": le = lireDate(valeur)
                case "tache_document", "task_document": document = valeur.isEmpty ? nil : valeur
                default: break
                }
            }
            var apres = s[fin.upperBound...]
            if let n = apres.firstIndex(of: "\n") { apres = apres[apres.index(after: n)...] } else { apres = "" }
            s = String(apres)
        }
        if tache?.faite == true { tache?.agent = par; tache?.le = le; tache?.document = document }
        return (date, couleur, auteur, s.trimmingCharacters(in: .whitespacesAndNewlines), tache)
    }

    nonisolated static func lireDate(_ v: String) -> Date? {
        let iso = ISO8601DateFormatter()
        if let d = iso.date(from: v) { return d }
        iso.formatOptions = [.withFullDate]
        return iso.date(from: String(v.prefix(10)))
    }

    /// Le fichier d'une pensée : l'en-tête, puis le texte.
    nonisolated static func contenu(texte: String, date: Date, couleur: String, auteur: String?, tache: TachePensee? = nil) -> String {
        let iso = ISO8601DateFormatter.string(from: date, timeZone: .current, formatOptions: [.withInternetDateTime])
        var e = "---\ndate: \(iso)\ncouleur: \"\(PalettePensees.normaliser(couleur) ?? PalettePensees.parDefaut)\"\ngenre: pensée\n"
        if let auteur {
            let propre = auteur.components(separatedBy: .newlines).joined(separator: " ")
                .replacingOccurrences(of: "\"", with: "'").prefix(80)
            e += "auteur: \"\(propre)\"\n"
        }
        if let tache {
            func propre(_ v: String) -> String {
                v.components(separatedBy: .newlines).joined(separator: " ").replacingOccurrences(of: "\"", with: "'")
            }
            if tache.faite {
                e += "tache: faite\n"
                if let a = tache.agent { e += "tache_par: \"\(propre(String(a.prefix(80))))\"\n" }
                if let d = tache.le {
                    e += "tache_le: \(ISO8601DateFormatter.string(from: d, timeZone: .current, formatOptions: [.withInternetDateTime]))\n"
                }
                if let d = tache.document { e += "tache_document: \"\(propre(d))\"\n" }
            } else {
                e += "tache: agent\n"
            }
        }
        return e + "---\n\n" + texte.trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
    }

    /// La première ligne d'une pensée, sans ses marques : son titre dans une carte, ou le nom d'un
    /// document qu'on en fait.
    nonisolated static func titre(_ texte: String) -> String {
        let premiere = texte.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty } ?? ""
        var t = premiere.replacingOccurrences(of: #"^(#+|[-*+]( \[[ xX]\])?|>|\d{1,3}[.)])\s+"#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: #"\[\[([^\]|]*\|)?([^\]]*)\]\]"#, with: "$2", options: .regularExpression)
        for m in ["**", "__", "~~", "`", "*"] { t = t.replacingOccurrences(of: m, with: "") }
        t = t.trimmingCharacters(in: .whitespaces)
        if t.count > 80 { t = String(t.prefix(80)).trimmingCharacters(in: .whitespaces) + "…" }
        return t
    }

    /// Le reste de la pensée, sous son titre.
    nonisolated static func corps(_ texte: String) -> String {
        var l = texte.components(separatedBy: "\n")
        if let i = l.firstIndex(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) { l.removeSubrange(...i) }
        return l.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Le lien qui ouvre la pensée dans md Viewer (`mdviewer://coffre/…`), comme celui d'un document.
    nonisolated static func lien(_ p: Pensee) -> String {
        RessourcesMCPCoffre.uriDocument(p.chemin.precomposedStringWithCanonicalMapping)
    }

    /// Les `[[Titre]]` d'un texte, sans doublon.
    nonisolated static func liens(_ texte: String) -> [String] {
        var vus: [String] = []
        var reste = texte[...]
        while let a = reste.range(of: "[["), let b = reste.range(of: "]]", range: a.upperBound..<reste.endIndex) {
            var t = String(reste[a.upperBound..<b.lowerBound])
            if let barre = t.firstIndex(of: "|") { t = String(t[..<barre]) }
            t = t.trimmingCharacters(in: .whitespaces)
            if !t.isEmpty, !t.contains("\n"), !vus.contains(t) { vus.append(t) }
            reste = reste[b.upperBound...]
        }
        return vus
    }

    // MARK: Le disque

    enum Erreur: LocalizedError {
        case introuvable
        var errorDescription: String? { tr("Cette pensée n’est plus dans le coffre.") }
    }

    /// La racine où vivent les pensées : le coffre, sinon (aucun coffre choisi) les documents de
    /// l'app, pour qu'une pensée ne se perde jamais.
    nonisolated static func racine() -> (url: URL, coffre: Bool) {
        if let r = RangementDocuments.racineCoffre() { return (r, true) }
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return (docs, false)
    }

    /// Toutes les pensées sous la racine, de la plus récente à la plus ancienne.
    nonisolated static func lireTout(noms: [String]) -> [Pensee] {
        let (racine, _) = racine()
        let acces = racine.startAccessingSecurityScopedResource()
        defer { if acces { racine.stopAccessingSecurityScopedResource() } }
        let fm = FileManager.default
        let base = racine.appendingPathComponent(RangementDocuments.dossierDuCoffre, isDirectory: true)
        var resultat: [Pensee] = []
        for nom in noms {
            let dossier = base.appendingPathComponent(nom, isDirectory: true)
            guard let e = fm.enumerator(at: dossier, includingPropertiesForKeys: [.contentModificationDateKey],
                                        options: [.skipsPackageDescendants]) else { continue }
            for case let u as URL in e {
                let n = u.lastPathComponent
                // Un fichier libéré par iCloud (« .nom.md.icloud ») : il revient pour la prochaine fois.
                if n.hasPrefix("."), n.hasSuffix(".icloud") {
                    try? fm.startDownloadingUbiquitousItem(at: u)
                    continue
                }
                guard !n.hasPrefix("."), u.pathExtension.lowercased() == "md",
                      let d = try? Data(contentsOf: u) else { continue }
                let brut = String(decoding: d, as: UTF8.self)
                let a = analyser(brut)
                // Le chemin sous le dossier, les liens symboliques résolus des deux côtés (« /private »).
                let basePath = dossier.resolvingSymlinksInPath().path, p = u.resolvingSymlinksInPath().path
                guard p.hasPrefix(basePath + "/") else { continue }
                let relatif = RangementDocuments.dossierDuCoffre + "/" + nom + "/" + p.dropFirst(basePath.count + 1)
                let modif = (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                resultat.append(Pensee(chemin: relatif, date: a.date ?? modif ?? Date(),
                                       couleur: a.couleur ?? PalettePensees.parDefaut, texte: a.texte, auteur: a.auteur,
                                       tache: a.tache))
            }
        }
        return resultat.sorted { $0.date > $1.date }
    }

    /// Une nouvelle pensée : `coffre md viewer/<Pensées>/AAAA/MM/AAAA-MM-JJ HH.mm.md`, jamais à la
    /// place d'une autre (« … 2.md »).
    nonisolated static func creer(texte: String, couleur: String, date: Date, auteur: String?, nomDossier: String,
                                  tache: TachePensee? = nil) throws -> Pensee {
        let (racine, coffre) = racine()
        let acces = racine.startAccessingSecurityScopedResource()
        defer { if acces { racine.stopAccessingSecurityScopedResource() } }
        let nomDossier = dossierOuEcrire(nomDossier)
        var estDossier: ObjCBool = false
        if coffre {
            guard FileManager.default.fileExists(atPath: racine.path, isDirectory: &estDossier), estDossier.boolValue
            else { throw RangementDocuments.ErreurCoffre.injoignable }
        }
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: date)
        let annee = String(format: "%04d", c.year ?? 0), mois = String(format: "%02d", c.month ?? 0)
        let dossier = racine.appendingPathComponent(RangementDocuments.dossierDuCoffre, isDirectory: true)
            .appendingPathComponent(nomDossier, isDirectory: true)
            .appendingPathComponent(annee, isDirectory: true)
            .appendingPathComponent(mois, isDirectory: true)
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH.mm"
        let base = f.string(from: date)
        var nom = base + ".md"
        var n = 2
        while FileManager.default.fileExists(atPath: dossier.appendingPathComponent(nom, isDirectory: false).path) {
            nom = "\(base) \(n).md"; n += 1
        }
        let u = dossier.appendingPathComponent(nom, isDirectory: false)
        let couleur = PalettePensees.normaliser(couleur) ?? PalettePensees.parDefaut
        try ecrire(contenu(texte: texte, date: date, couleur: couleur, auteur: auteur, tache: tache), vers: u, nouveau: true)
        return Pensee(chemin: [RangementDocuments.dossierDuCoffre, nomDossier, annee, mois, nom].joined(separator: "/"),
                      date: date, couleur: couleur, texte: texte.trimmingCharacters(in: .whitespacesAndNewlines), auteur: auteur,
                      tache: tache)
    }

    /// Le fichier d'une pensée existante, sous la racine ; refusé hors du dossier des pensées.
    nonisolated static func fichier(_ chemin: String, racine: URL, noms: [String]) throws -> URL {
        guard estPensee(chemin, noms: noms), !chemin.split(separator: "/").contains(".."),
              chemin.lowercased().hasSuffix(".md") else { throw Erreur.introuvable }
        return chemin.split(separator: "/").reduce(racine) { $0.appendingPathComponent(String($1), isDirectory: false) }
    }

    /// Réécrit une pensée (l'utilisateur, jamais un assistant) : son texte et sa couleur ; sa date
    /// et son auteur restent. `tache` : nil garde la tâche telle quelle ; `true` en pose une à
    /// effectuer (celle qui existe déjà reste) ; `false` la retire.
    nonisolated static func modifier(_ chemin: String, texte: String, couleur: String, noms: [String],
                                     tache marquer: Bool? = nil) throws -> Pensee {
        let (racine, _) = racine()
        let acces = racine.startAccessingSecurityScopedResource()
        defer { if acces { racine.stopAccessingSecurityScopedResource() } }
        let u = try fichier(chemin, racine: racine, noms: noms)
        guard let d = try? Data(contentsOf: u) else { throw Erreur.introuvable }
        let avant = analyser(String(decoding: d, as: UTF8.self))
        let date = avant.date ?? Date()
        let couleur = PalettePensees.normaliser(couleur) ?? avant.couleur ?? PalettePensees.parDefaut
        var tache = avant.tache
        switch marquer {
        case true?: if tache == nil { tache = TachePensee() }
        case false?: tache = nil
        case nil: break
        }
        try ecrire(contenu(texte: texte, date: date, couleur: couleur, auteur: avant.auteur, tache: tache), vers: u, nouveau: false)
        return Pensee(chemin: chemin, date: date, couleur: couleur,
                      texte: texte.trimmingCharacters(in: .whitespacesAndNewlines), auteur: avant.auteur, tache: tache)
    }

    enum ErreurTache: LocalizedError {
        case pasUneTache, dejaFaite(String)
        var errorDescription: String? {
            switch self {
            case .pasUneTache: return "Cette pensée n'est pas une tâche pour un agent : l'utilisateur ne l'a pas marquée. Rien n'a été écrit."
            case .dejaFaite(let m): return "Cette tâche est déjà accomplie (\(m)). Rien n'a été écrit."
            }
        }
    }

    /// Clôt la tâche d'une pensée (un agent, par MCP) : l'en-tête dit qui l'a faite, quand, et dans
    /// quel document ; le lien `[[Titre]]` du document s'ajoute à la fin du texte. Rien d'autre ne
    /// change.
    nonisolated static func clore(_ chemin: String, agent: String, document: String, noms: [String],
                                  le date: Date = Date()) throws -> Pensee {
        let (racine, _) = racine()
        let acces = racine.startAccessingSecurityScopedResource()
        defer { if acces { racine.stopAccessingSecurityScopedResource() } }
        let u = try fichier(chemin, racine: racine, noms: noms)
        guard let d = try? Data(contentsOf: u) else { throw Erreur.introuvable }
        let avant = analyser(String(decoding: d, as: UTF8.self))
        guard let t = avant.tache else { throw ErreurTache.pasUneTache }
        if t.faite { throw ErreurTache.dejaFaite(t.mention) }
        let tache = TachePensee(faite: true, agent: agent, le: date, document: document)
        var texte = avant.texte
        if let titre = tache.titreDocument, !texte.contains("[[\(titre)]]") { texte += "\n\n[[\(titre)]]" }
        let pensee = avant.date ?? Date()
        let couleur = avant.couleur ?? PalettePensees.parDefaut
        try ecrire(contenu(texte: texte, date: pensee, couleur: couleur, auteur: avant.auteur, tache: tache), vers: u, nouveau: false)
        return Pensee(chemin: chemin, date: pensee, couleur: couleur, texte: texte, auteur: avant.auteur, tache: tache)
    }

    /// À la Corbeille (on la reprend de là), comme un document.
    nonisolated static func supprimer(_ chemin: String, noms: [String]) throws {
        let (racine, _) = racine()
        let acces = racine.startAccessingSecurityScopedResource()
        defer { if acces { racine.stopAccessingSecurityScopedResource() } }
        let u = try fichier(chemin, racine: racine, noms: noms)
        guard FileManager.default.fileExists(atPath: u.path) else { throw Erreur.introuvable }
        try SuppressionDocument.supprimer(u)
    }

    nonisolated private static func ecrire(_ texte: String, vers u: URL, nouveau: Bool) throws {
        var erreurCoordination: NSError?
        var erreur: Error?
        NSFileCoordinator().coordinate(writingItemAt: u, options: nouveau ? [] : .forReplacing, error: &erreurCoordination) { cible in
            do { try Data(texte.utf8).write(to: cible, options: .atomic) } catch { erreur = error }
        }
        if let e = erreurCoordination ?? erreur { throw e }
    }
}

// MARK: - Le mur

/// Les pensées de l'accueil (la page « Pensées ») et de l'écriture rapide.
@MainActor
final class PenseesStore: ObservableObject {
    static let partage = PenseesStore()

    @Published private(set) var pensees: [Pensee] = []
    @Published private(set) var chargee = false
    @Published var erreur: String?

    /// La couleur de la dernière pensée écrite : la suivante la reprend.
    static let cleCouleur = "okia.pensees.derniereCouleur"
    var derniereCouleur: String {
        get { UserDefaults.standard.string(forKey: Self.cleCouleur) ?? PalettePensees.parDefaut }
        set { UserDefaults.standard.set(newValue, forKey: Self.cleCouleur) }
    }

    /// Le dossier des pensées dans la langue de l'app, et tous ses noms connus.
    var nomDossier: String { tr("Pensées") }
    var noms: [String] { FichiersPensees.nomsDossier(nomDossier) }

    private var client: Bool { ModeCoffre.courant == .client }

    /// La pensée d'un chemin du coffre (un lien `mdviewer://coffre/…`, une carte dans un document) ;
    /// relue une fois si elle n'est pas encore là.
    func pensee(chemin: String) async -> Pensee? {
        func cle(_ c: String) -> String {
            var c = c.precomposedStringWithCanonicalMapping
            if c.hasPrefix("coffre:") { c.removeFirst("coffre:".count) }
            while c.hasPrefix("/") { c.removeFirst() }
            return c.lowercased()
        }
        let k = cle(chemin.removingPercentEncoding ?? chemin)
        if let p = pensees.first(where: { cle($0.chemin) == k }) { return p }
        await charger()
        return pensees.first { cle($0.chemin) == k }
    }

    /// Relit les pensées : sur le disque, ou auprès du Mac du coffre (appareil relié).
    func charger() async {
        if client {
            if !chargee, let gardees = Self.lireCache() { publier(gardees) }
            await envoyerEnAttente()
            do {
                let r = try await ClientMac.partage.appeler("mdviewer_app_thoughts", [:], delai: 15)
                let recues = ((r["thoughts"] as? [[String: Any]]) ?? []).compactMap(Self.depuisJSON)
                Self.garderCache(recues)
                publier(recues)
            } catch {
                // Sans réseau : les pensées gardées ici, et celles qui attendent.
                publier(Self.lireCache() ?? pensees.filter { !$0.enAttente })
                if case ClientMac.Erreur.reponse(let m) = error, Self.macSansPensees(m) { avertirMacSansPensees() }
            }
        } else {
            let noms = self.noms
            let lues = await Task.detached(priority: .userInitiated) { FichiersPensees.lireTout(noms: noms) }.value
            publier(lues)
        }
    }

    /// Les pensées reçues, et par-dessus celles qui attendent le Mac.
    private func publier(_ liste: [Pensee]) {
        var l = liste
        for e in Self.enAttente() {
            if let chemin = e.chemin, let i = l.firstIndex(where: { $0.chemin == chemin }) {
                l[i].texte = e.texte; l[i].couleur = e.couleur; l[i].enAttente = true
                if let t = e.tache { l[i].tache = t ? (l[i].tache ?? TachePensee()) : nil }
            } else if e.chemin == nil {
                l.append(Pensee(chemin: "attente:" + e.id.uuidString, date: e.date, couleur: e.couleur,
                                texte: e.texte, auteur: nil, enAttente: true, tache: e.tache == true ? TachePensee() : nil))
            }
        }
        pensees = l.sorted { $0.date > $1.date }
        chargee = true
    }

    /// Écrit une pensée : nouvelle (`existante` nil) ou réécrite. Un texte vide n'écrit rien.
    func enregistrer(_ existante: Pensee?, texte: String, couleur: String, tache: Bool? = nil) async {
        let t = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        derniereCouleur = couleur
        // `tache` : nil la garde ; true en pose une à effectuer ; false la retire.
        let tacheChange = tache.map { $0 != (existante?.tache != nil) } ?? false
        if let existante, existante.texte == t, existante.couleur == couleur, !tacheChange { return }
        if client {
            // Une pensée qui attend encore le Mac : on change ce qui attend.
            if let existante, existante.chemin.hasPrefix("attente:") {
                var a = Self.enAttente()
                if let i = a.firstIndex(where: { "attente:" + $0.id.uuidString == existante.chemin }) {
                    a[i].texte = t; a[i].couleur = couleur
                    if let tache { a[i].tache = tache }
                    Self.garderEnAttente(a)
                }
                publier(pensees.filter { !$0.enAttente })
                return
            }
            var a = Self.enAttente()
            a.append(Envoi(id: UUID(), chemin: existante?.chemin, date: existante?.date ?? Date(), texte: t, couleur: couleur,
                           tache: tache))
            Self.garderEnAttente(a)
            publier(pensees.filter { !$0.enAttente })
            await charger()
            return
        }
        let noms = self.noms, nomDossier = self.nomDossier
        let r = await Task.detached(priority: .userInitiated) { () -> Result<Pensee, Error> in
            Result {
                if let existante {
                    return try FichiersPensees.modifier(existante.chemin, texte: t, couleur: couleur, noms: noms, tache: tache)
                }
                return try FichiersPensees.creer(texte: t, couleur: couleur, date: Date(), auteur: nil, nomDossier: nomDossier,
                                                 tache: tache == true ? TachePensee() : nil)
            }
        }.value
        switch r {
        case .success(let p):
            var l = pensees.filter { $0.chemin != p.chemin }
            l.append(p)
            publier(l)
            Task { await VaultStore.partage.rafraichirEnArrierePlan() }
        case .failure(let e):
            erreur = e.localizedDescription
        }
    }

    /// À la Corbeille (celle du Mac, sur un appareil relié).
    func supprimer(_ p: Pensee) async {
        if p.chemin.hasPrefix("attente:") {
            Self.garderEnAttente(Self.enAttente().filter { "attente:" + $0.id.uuidString != p.chemin })
            publier(pensees.filter { $0.chemin != p.chemin && !$0.enAttente })
            return
        }
        do {
            if client {
                try await ClientMac.partage.mettreALaCorbeille("coffre:" + p.chemin)
            } else {
                let noms = self.noms
                try await Task.detached(priority: .userInitiated) { try FichiersPensees.supprimer(p.chemin, noms: noms) }.value
                Task { await VaultStore.partage.rafraichirEnArrierePlan() }
            }
            let l = pensees.filter { $0.chemin != p.chemin && !$0.enAttente }
            if client { Self.garderCache(l) }
            publier(l)
        } catch {
            erreur = error.localizedDescription
        }
    }

    // MARK: Appareil relié : ce qui attend le Mac

    struct Envoi: Codable {
        var id: UUID
        /// nil : une nouvelle pensée ; sinon celle qu'on réécrit.
        var chemin: String?
        var date: Date
        var texte: String
        var couleur: String
        /// nil : la tâche reste telle quelle ; true : une tâche pour un agent ; false : retirée.
        var tache: Bool? = nil
    }

    static let cleEnAttente = "okia.pensees.enAttente"
    static func enAttente() -> [Envoi] {
        UserDefaults.standard.data(forKey: cleEnAttente).flatMap { try? JSONDecoder().decode([Envoi].self, from: $0) } ?? []
    }
    static func garderEnAttente(_ a: [Envoi]) {
        if a.isEmpty { UserDefaults.standard.removeObject(forKey: cleEnAttente) }
        else if let d = try? JSONEncoder().encode(a) { UserDefaults.standard.set(d, forKey: cleEnAttente) }
    }

    private var envoi = false

    /// Le Mac du coffre ne connaît pas les outils des pensées : une version d'avant la 1.7 (325).
    static func macSansPensees(_ message: String) -> Bool {
        message.hasPrefix("Outil inconnu") && message.contains("thought")
    }

    /// Dit une fois par lancement que le Mac du coffre doit être mis à jour ; les pensées attendent.
    private var averti = false
    private func avertirMacSansPensees() {
        guard !averti else { return }
        averti = true
        erreur = tr("Le Mac du coffre n’a pas encore les Pensées : mettez à jour md Viewer sur ce Mac, puis ouvrez-le. Vos pensées attendent ici et partiront ensuite.")
    }

    /// Envoie au Mac, dans l'ordre, ce qui a été écrit sans lui. Le Mac injoignable : tout attend ;
    /// une pensée refusée (disparue du Mac) quitte la file.
    func envoyerEnAttente() async {
        guard client, !envoi else { return }
        envoi = true
        defer { envoi = false }
        for e in Self.enAttente() {
            do {
                if let chemin = e.chemin {
                    var a: [String: Any] = ["path": chemin, "text": e.texte, "color": e.couleur]
                    if let t = e.tache { a["task"] = t }
                    _ = try await ClientMac.partage.appeler("mdviewer_app_write_thought", a, delai: 15)
                } else {
                    var a: [String: Any] = ["text": e.texte, "color": e.couleur, "date": e.date.timeIntervalSince1970]
                    if e.tache == true { a["task"] = true }
                    _ = try await ClientMac.partage.appeler("mdviewer_app_new_thought", a, delai: 15)
                }
            } catch ClientMac.Erreur.reponse(let m) where Self.macSansPensees(m) {
                // Un Mac du coffre d'avant les Pensées (build 325, 15/12/2026 : l'iMac encore en 324
                // perdait la pensée du Duo) : tout attend, comme sans réseau, jusqu'à sa mise à jour.
                avertirMacSansPensees()
                return
            } catch ClientMac.Erreur.reponse(let m) {
                erreur = m
            } catch {
                return
            }
            Self.garderEnAttente(Self.enAttente().filter { $0.id != e.id })
        }
    }

    // MARK: Appareil relié : les pensées gardées ici

    private static var fichierCache: URL {
        ClientMac.dossierCache.appendingPathComponent("pensees.json", isDirectory: false)
    }

    private static func garderCache(_ l: [Pensee]) {
        guard let d = try? JSONEncoder().encode(l.filter { !$0.enAttente }) else { return }
        try? FileManager.default.createDirectory(at: ClientMac.dossierCache, withIntermediateDirectories: true)
        try? d.write(to: fichierCache, options: .atomic)
    }

    private static func lireCache() -> [Pensee]? {
        (try? Data(contentsOf: fichierCache)).flatMap { try? JSONDecoder().decode([Pensee].self, from: $0) }
    }

    /// Une pensée telle que le Mac la donne (`OutilsPensees.json`).
    static func depuisJSON(_ o: [String: Any]) -> Pensee? {
        guard let chemin = o["path"] as? String, let texte = o["text"] as? String else { return nil }
        let date = (o["date"] as? String).flatMap(FichiersPensees.lireDate)
            ?? (o["timestamp"] as? Double).map { Date(timeIntervalSince1970: $0) } ?? Date()
        let couleur = ((o["color"] as? [String: Any])?["code"] as? String) ?? (o["color"] as? String) ?? PalettePensees.parDefaut
        var tache: TachePensee?
        if let t = o["task"] as? [String: Any] {
            tache = TachePensee(faite: (t["status"] as? String) == "done", agent: t["by"] as? String,
                                le: (t["done_at"] as? String).flatMap(FichiersPensees.lireDate),
                                document: (t["document"] as? [String: Any])?["path"] as? String)
        }
        return Pensee(chemin: chemin, date: date, couleur: PalettePensees.normaliser(couleur) ?? PalettePensees.parDefaut,
                      texte: texte, auteur: o["author"] as? String, tache: tache)
    }
}
