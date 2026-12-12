import Foundation
import CryptoKit

// 1.7 — Les révisions du document, inscrites dans le fichier lui-même (TACHES-1.7.md, 1 sexies ;
// Patrick, 10/12/2026 : « intégrer dans une zone cachée du document toutes les informations », puis
// « voir toutes les révisions, date, heure et qui les a faites »).
//
// Un commentaire HTML en fin de fichier, juste avant le bloc des annotations et sur son modèle
// (`AnnotationsIntegrees`) : invisible au rendu, gardé par tout éditeur Markdown, retiré du texte
// dès la lecture (`AnnotationsIntegrees.separer`), hors de l'empreinte du document. Une révision par
// ligne de JSON, pour qu'un fichier suivi dans Git reste lisible.
//
// Ce qu'il garde : quand, qui (un assistant par son nom, « vous » par le type d'appareil, un
// appareil relié par le nom qu'on lui a donné, jamais un nom de personne), quoi et où. Les passages
// d'avant et d'après seulement pour un assistant, courts, et jamais un passage qu'il a retiré. Les
// versions complètes restent dans l'historique de l'appareil (`HistoriqueEdition`).

enum RevisionsDocument {
    enum Qui: String, Codable, Sendable { case assistant, vous, appareil, externe }

    enum Geste: String, Codable, Sendable {
        /// Un passage remplacé par un assistant (`old_text` / `new_text`).
        case retouche
        /// Un bloc inséré par un assistant.
        case ajout
        /// Le document entier réécrit par un assistant (`content`).
        case remplacement
        /// Une séance d'écriture dans l'éditeur, ici ou sur un appareil relié.
        case ecriture
        /// « Annuler ce changement ».
        case annulation
        /// Le fichier a changé hors de md Viewer.
        case externe
    }

    struct Revision: Codable, Hashable, Identifiable, Sendable {
        var id: String
        var debut: Date
        var fin: Date
        var qui: Qui
        /// L'assistant tel qu'il se présente, le type d'appareil (« iPhone »), le nom d'un appareil relié.
        var nom: String?
        var geste: Geste
        /// Les titres des sections touchées (quatre au plus).
        var sections: [String]?
        /// Lignes non vides ajoutées et retirées ; nil quand on ne le sait pas (une longue séance
        /// d'un appareil relié, faite de nombreuses écritures).
        var ajoutees: Int?
        var retirees: Int?
        /// Le passage d'avant et celui d'après (un assistant seulement). `avant` nil : retiré, pas gardé.
        var avant: String?
        var apres: String?
        /// Pourquoi, en une phrase (`reason` d'un outil MCP).
        var raison: String?
        /// L'empreinte du texte laissé par cette révision : ce qui permet de voir qu'il a changé
        /// ailleurs depuis.
        var empreinte: String
        /// Une séance de l'éditeur : ses écritures successives allongent la même révision.
        var seance: String?
        /// L'annulation : la révision annulée.
        var annule: String?
        /// Apple Intelligence : où le texte a été rédigé, « appareil » ou « pcc » (Private Cloud
        /// Compute). Un champ de plus, qu'un build plus ancien ignore en relisant le bloc.
        var moteur: String?

        /// « Annuler ce changement » est-il possible ?
        var annulable: Bool { avant != nil && apres?.isEmpty == false && geste != .annulation }
    }

    struct Journal: Codable, Equatable, Sendable {
        var version = 1
        var revisions: [Revision]
    }

    /// Ce qu'une écriture veut noter.
    struct Nouvelle: Sendable {
        var qui: Qui
        var nom: String?
        var geste: Geste
        var raison: String? = nil
        /// Garder les passages d'avant et d'après (un assistant).
        var passages = false
        /// La séance de l'éditeur, et l'écart depuis son ouverture (lignes ajoutées, retirées).
        var seance: String? = nil
        var ajouteesSeance: Int? = nil
        var retireesSeance: Int? = nil
        /// La révision qu'on annule.
        var annule: String? = nil
        /// Apple Intelligence : « appareil » ou « pcc ».
        var moteur: String? = nil
    }

    /// 1.7 — Le nom qu'Apple Intelligence porte dans les révisions : une marque, jamais traduite.
    static let appleIntelligence = "Apple Intelligence"

    /// Une écriture d'Apple Intelligence : ses passages gardés, pour « Annuler ce changement ».
    static func parAppleIntelligence(_ geste: Geste, pcc: Bool) -> Nouvelle {
        Nouvelle(qui: .assistant, nom: appleIntelligence, geste: geste, passages: true, moteur: pcc ? "pcc" : "appareil")
    }

    static let entete = "<!-- md-viewer-revisions"
    /// Le bloc, avec les blancs qui le précèdent : le retirer rend le texte d'avant.
    private static let expression = try? NSRegularExpression(pattern: #"\s*<!-- md-viewer-revisions\n([\s\S]*?)\n-->[ \t]*"#)

    /// Au-delà, les plus anciennes s'en vont.
    static let maximum = 50
    /// La longueur au-delà de laquelle un passage n'est pas gardé.
    static let passageMax = 2_000
    /// Deux écritures d'un même appareil relié à moins de 30 minutes : la même révision.
    static let ecartSeance: TimeInterval = 30 * 60

    // MARK: Lire et écrire le bloc

    /// Le texte sans le bloc, et le journal (nil s'il n'y en a pas, ou s'il ne se lit pas).
    static func separer(_ texte: String) -> (texte: String, journal: Journal?) {
        guard texte.contains(entete), let re = expression else { return (texte, nil) }
        let tout = NSRange(texte.startIndex..., in: texte)
        var journal: Journal?
        if let m = re.firstMatch(in: texte, range: tout), let json = Range(m.range(at: 1), in: texte) {
            journal = try? decodeur.decode(Journal.self, from: Data(texte[json].utf8))
        }
        return (re.stringByReplacingMatches(in: texte, range: tout, withTemplate: ""), journal)
    }

    static func sans(_ texte: String) -> String { separer(texte).texte }

    static func lire(_ texte: String) -> Journal? { separer(texte).journal }

    /// Le bloc tel qu'il est écrit, sans les blancs qui le précèdent.
    static func brut(_ texte: String) -> String? {
        guard texte.contains(entete), let re = expression,
              let m = re.firstMatch(in: texte, range: NSRange(texte.startIndex..., in: texte)),
              let r = Range(m.range, in: texte) else { return nil }
        return texte[r].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let decodeur: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private static let encodeur: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.withoutEscapingSlashes, .sortedKeys]
        return e
    }()

    /// Le bloc qui porte ce journal : une révision par ligne. Les « -- » s'écrivent « -- » : un
    /// commentaire HTML ne doit pas en contenir, et le JSON les relit pareil.
    static func texteDuBloc(_ j: Journal) -> String? {
        var lignes: [String] = []
        for r in j.revisions {
            guard let d = try? encodeur.encode(r), let s = String(data: d, encoding: .utf8) else { return nil }
            lignes.append(s)
        }
        let json = "{\"version\":\(j.version),\"revisions\":[\n" + lignes.joined(separator: ",\n") + "\n]}"
        return entete + "\n" + json.replacingOccurrences(of: "--", with: "-\\u002d") + "\n-->"
    }

    // MARK: L'empreinte et l'écart

    /// L'empreinte du texte d'un document : sans ses commentaires (notes de l'orateur, diapositives
    /// masquées, blocs cachés), blancs confondus — un autre éditeur qui retouche les fins de ligne ne
    /// compte pas comme un changement.
    static func empreinte(_ texte: String) -> String {
        var t = texte
        if t.contains("<!--") { t = t.replacingOccurrences(of: #"<!--[\s\S]*?-->"#, with: " ", options: .regularExpression) }
        let mots = t.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        return SHA256.hash(data: Data(mots.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    struct Ecart: Equatable {
        /// Les lignes remplacées, et celles qui les remplacent.
        var avant: [String]
        var apres: [String]
        /// La ligne où commence le changement, dans le texte d'avant.
        var ligne: Int
        var sections: [String]
        var ajoutees: Int { apres.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count }
        var retirees: Int { avant.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count }
    }

    /// Ce qui a changé entre deux textes, ligne par ligne : le début et la fin communs mis de côté,
    /// le milieu. nil : pareils.
    static func ecart(_ a: String, _ b: String) -> Ecart? {
        guard a != b else { return nil }
        let la = a.components(separatedBy: "\n"), lb = b.components(separatedBy: "\n")
        var p = 0
        while p < la.count, p < lb.count, la[p] == lb[p] { p += 1 }
        var s = 0
        while s < la.count - p, s < lb.count - p, la[la.count - 1 - s] == lb[lb.count - 1 - s] { s += 1 }
        let avant = Array(la[p..<(la.count - s)]), apres = Array(lb[p..<(lb.count - s)])
        // La section : le titre au-dessus du changement ; sinon le premier titre du passage.
        var sections: [String] = []
        if let t = titre(avant: la, ligne: p) { sections.append(t) }
        else if let t = (apres + avant).lazy.compactMap(titreDe).first { sections.append(t) }
        return Ecart(avant: avant, apres: apres, ligne: p, sections: sections)
    }

    /// Le texte d'un titre Markdown (« ## Calendrier » → « Calendrier »), nil sinon.
    static func titreDe(_ ligne: String) -> String? {
        let s = ligne.trimmingCharacters(in: .whitespaces)
        guard let m = s.range(of: #"^#{1,6}\s+"#, options: .regularExpression) else { return nil }
        let t = s[m.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: "# ").union(.whitespaces))
        return t.isEmpty ? nil : String(t.prefix(80))
    }

    /// Le dernier titre avant `ligne`, hors des blocs de code.
    private static func titre(avant lignes: [String], ligne: Int) -> String? {
        var dansCode = false, dernier: String?
        for l in lignes.prefix(ligne) {
            let s = l.trimmingCharacters(in: .whitespaces)
            if s.hasPrefix("```") || s.hasPrefix("~~~") { dansCode.toggle(); continue }
            if !dansCode, let t = titreDe(l) { dernier = t }
        }
        return dernier
    }

    /// Un passage qu'on peut garder : court, sans image intégrée.
    private static func gardable(_ lignes: [String]) -> String? {
        let t = lignes.joined(separator: "\n")
        guard t.count <= passageMax, !t.contains("data:image/") else { return nil }
        return t
    }

    // MARK: Noter une écriture

    /// Le journal après une écriture qui fait passer le texte d'`avant` à `apres` (les deux sans
    /// leurs blocs). nil : rien à changer au journal (texte pareil, et rien d'autre à noter).
    /// `dateFichier` : la date du fichier avant l'écriture — celle d'un changement fait ailleurs.
    static func noter(_ nouvelle: Nouvelle, dans journal: Journal?, avant: String, apres: String,
                      date: Date = Date(), dateFichier: Date? = nil) -> Journal? {
        // À la seconde : c'est ce que garde le fichier (ISO 8601).
        let date = Date(timeIntervalSince1970: date.timeIntervalSince1970.rounded(.down))
        let dateFichier = dateFichier.map { Date(timeIntervalSince1970: $0.timeIntervalSince1970.rounded(.down)) }
        var revisions = journal?.revisions ?? []
        var change = false
        let empreinteAvant = empreinte(avant), empreinteApres = empreinte(apres)
        // Changé ailleurs depuis la dernière révision : on le dit d'abord.
        if let derniere = revisions.last, derniere.empreinte != empreinteAvant {
            let quand = min(dateFichier ?? date, date)
            revisions.append(Revision(id: identifiant(), debut: max(quand, derniere.fin), fin: max(quand, derniere.fin),
                                      qui: .externe, geste: .externe, empreinte: empreinteAvant))
            change = true
        }
        // Rien dans le texte lui-même (une note de l'orateur, des blancs) : rien à noter.
        guard empreinteAvant != empreinteApres, let e = ecart(avant, apres) else {
            return change ? Journal(revisions: Array(revisions.suffix(maximum))) : nil
        }
        // La même séance : la révision s'allonge.
        if let i = revisions.indices.last, prolonge(revisions[i], par: nouvelle, date: date) {
            var r = revisions[i]
            r.fin = date
            r.empreinte = empreinteApres
            for s in e.sections where !(r.sections ?? []).contains(s) && (r.sections ?? []).count < 4 {
                r.sections = (r.sections ?? []) + [s]
            }
            if nouvelle.seance != nil {
                r.ajoutees = nouvelle.ajouteesSeance
                r.retirees = nouvelle.retireesSeance
            } else {
                r.ajoutees = nil
                r.retirees = nil
            }
            revisions[i] = r
        } else {
            var r = Revision(id: identifiant(), debut: date, fin: date, qui: nouvelle.qui, nom: nouvelle.nom,
                             geste: nouvelle.geste, sections: e.sections.isEmpty ? nil : e.sections,
                             ajoutees: nouvelle.ajouteesSeance ?? e.ajoutees, retirees: nouvelle.retireesSeance ?? e.retirees,
                             raison: nouvelle.raison.flatMap(raisonCourte), empreinte: empreinteApres,
                             seance: nouvelle.seance, annule: nouvelle.annule, moteur: nouvelle.moteur)
            if nouvelle.passages, let apres = gardable(e.apres) {
                r.apres = apres
                // Un passage retiré n'est pas gardé : seulement qu'il l'a été.
                if !apres.isEmpty { r.avant = gardable(e.avant) }
            }
            revisions.append(r)
        }
        return Journal(revisions: Array(revisions.suffix(maximum)))
    }

    private static func prolonge(_ r: Revision, par n: Nouvelle, date: Date) -> Bool {
        guard n.geste == .ecriture, r.geste == .ecriture, r.qui == n.qui, r.nom == n.nom else { return false }
        if let s = n.seance { return r.seance == s }
        return r.seance == nil && date.timeIntervalSince(r.fin) < ecartSeance
    }

    private static func raisonCourte(_ r: String) -> String? {
        let t = r.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : String(t.prefix(300))
    }

    private static func identifiant() -> String {
        String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(10)).lowercased()
    }

    // MARK: Annuler un changement

    enum RefusAnnulation: Error, Equatable {
        /// La révision ne garde pas ses passages.
        case passagesInconnus
        /// Le passage d'après n'est plus dans le texte, ou s'y trouve plusieurs fois.
        case passageIntrouvable
        case passageMultiple
    }

    /// `texte` où le passage écrit par la révision redevient celui d'avant.
    static func annuler(_ r: Revision, dans texte: String) -> Result<String, RefusAnnulation> {
        guard r.annulable, let avant = r.avant, let apres = r.apres else { return .failure(.passagesInconnus) }
        let lignes = texte.components(separatedBy: "\n")
        let cherche = apres.components(separatedBy: "\n")
        guard cherche.count <= lignes.count else { return .failure(.passageIntrouvable) }
        var trouves: [Int] = []
        for i in 0...(lignes.count - cherche.count) where lignes[i] == cherche[0] {
            if Array(lignes[i..<(i + cherche.count)]) == cherche { trouves.append(i) }
            if trouves.count > 1 { break }
        }
        guard let i = trouves.first else { return .failure(.passageIntrouvable) }
        guard trouves.count == 1 else { return .failure(.passageMultiple) }
        var nouvelles = lignes
        nouvelles.replaceSubrange(i..<(i + cherche.count), with: avant.isEmpty ? [] : avant.components(separatedBy: "\n"))
        return .success(nouvelles.joined(separator: "\n"))
    }
}
