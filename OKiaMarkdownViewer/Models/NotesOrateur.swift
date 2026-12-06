import Foundation

// Option Analytic (1.5) — écrire les notes de l'orateur dans l'app (Patrick, 1er novembre 2026 :
// « Je ne trouve pas comment ajouter les notes de l'orateur », puis « Prend note pour une prochaine
// version »).
//
// La note vit dans le fichier lui-même, en commentaire HTML à la fin de sa diapositive — le format
// que l'import PowerPoint écrit déjà, et que tout éditeur Markdown garde. Le texte du fichier est
// retouché par le diaporama (`presentation.js`, `ecrireNote`), avec son propre découpage en
// diapositives ; ici, on l'enregistre.
//
// Les annotations du document ne bougent pas : son empreinte ne compte pas les commentaires
// (`IdentiteDocument.sansMarques`).

@MainActor
enum NotesOrateur {
    enum Erreur: LocalizedError {
        case pasDeFichier, diapositiveIntrouvable
        var errorDescription: String? {
            switch self {
            case .pasDeFichier: return tr("Ce document n’a pas de fichier où écrire ses notes.")
            case .diapositiveIntrouvable: return tr("La diapositive ne se retrouve pas dans le fichier.")
            }
        }
    }

    /// Le texte que l'app a écrit en dernier dans chaque fichier, depuis son lancement : le lecteur
    /// garde le texte qu'il a ouvert, le diaporama suivant repart de celui-ci.
    private static var ecrits: [URL: String] = [:]

    /// Les fichiers que l'on peut retoucher : du Markdown, hors de l'app. Jamais un Word, un PDF ou
    /// un PowerPoint, que le lecteur montre converti.
    static let extensions: Set<String> = ["md", "markdown", "mdown", "mkd", "txt"]

    /// Le document peut-il recevoir des notes ?
    static func modifiable(_ d: MarkdownDocument) -> Bool {
        guard let u = d.sourceURL, u.isFileURL, extensions.contains(u.pathExtension.lowercased()) else { return false }
        return !u.standardizedFileURL.path.hasPrefix(Bundle.main.bundleURL.standardizedFileURL.path)
    }

    /// Le document avec les notes écrites depuis son ouverture.
    static func aJour(_ d: MarkdownDocument) -> MarkdownDocument {
        guard let u = d.sourceURL?.standardizedFileURL, let t = ecrits[u], t != d.text else { return d }
        return MarkdownDocument(filename: d.filename, text: t, sourceURL: d.sourceURL)
    }

    /// Enregistre `texte` — le fichier entier, avec la note — à la place du document.
    static func enregistrer(_ texte: String, document d: MarkdownDocument) throws {
        guard let u = d.sourceURL, modifiable(d) else { throw Erreur.pasDeFichier }
        // L'accès au fichier : le sien (un fichier choisi, un récent), ou celui du coffre qui le
        // contient.
        let fichier = u.startAccessingSecurityScopedResource()
        var coffre: URL?
        if let racine = VaultStore.partage.resolveFolder(),
           u.standardizedFileURL.path.hasPrefix(racine.standardizedFileURL.path + "/"),
           racine.startAccessingSecurityScopedResource() {
            coffre = racine
        }
        defer {
            if fichier { u.stopAccessingSecurityScopedResource() }
            coffre?.stopAccessingSecurityScopedResource()
        }
        // Coordonné : le fichier est souvent dans iCloud Drive.
        var erreur: NSError?
        var ecriture: Error?
        NSFileCoordinator().coordinate(writingItemAt: u, options: .forReplacing, error: &erreur) { cible in
            // Les annotations inscrites à la fin du fichier y restent (`AnnotationsIntegrees`).
            let complet = AnnotationsIntegrees.reporter(texte, depuis: cible)
            do { try complet.write(to: cible, atomically: true, encoding: .utf8) } catch { ecriture = error }
        }
        if let erreur { throw erreur }
        if let ecriture { throw ecriture }
        ecrits[u.standardizedFileURL] = texte
    }
}

extension NotesOrateur {
    /// Le texte que l'app vient d'écrire dans le fichier par un autre chemin (la balise des
    /// entités) : une note de l'orateur écrite ensuite repart de lui, et ne l'efface pas.
    static func retenir(_ texte: String, pour u: URL) {
        ecrits[u.standardizedFileURL] = texte
    }
}

// Option Analytic (1.6) — le diagramme des entités, gardé dans le fichier (Patrick, 6 décembre
// 2026 : « est-ce que le diagramme "calculé" est mémorisé dans le fichier md avec des tags adaptés à
// md viewer ? », puis « Oui, dans le .md »).
//
// Une balise sous le titre de la section des entités, en commentaire HTML — invisible dans tout
// éditeur Markdown, hors de l'empreinte du document (`IdentiteDocument.sansMarques`), hors de
// l'analyse du coffre et de ce que lisent les assistants (les commentaires y sont retirés), hors
// des notes de l'orateur (`okia:`, `marqueInterne` dans presentation.js) :
//
//     ## Entités
//
//     <!-- okia:entites
//     {"v":1,"vue":"diagramme","cle":"…","paragraphes":{"Nom":[0,3]},"relations":[{"a":…}],"ponts":[…]}
//     -->
//
// Elle garde ce que le calcul a demandé de long ou d'introuvable ailleurs : les paragraphes où
// chaque nom paraît (une diapositive ne les a pas), les relations lues par le modèle de l'appareil,
// les ponts de Wikidata et du coffre — et le choix du diagramme. Le placement, lui, se refait à
// chaque écran (il dépend de sa largeur et de son orientation). Le JSON vient de la page
// (`entites-graphe.js`), qui le relit à l'ouverture, au lecteur comme au diaporama.
enum BaliseEntites {
    static let entete = "<!-- okia:entites"
    private static let expression = try? NSRegularExpression(pattern: #"\n?[ \t]*<!--\s*okia:entites\b[\s\S]*?-->[ \t]*\n?"#)
    private static let file = DispatchQueue(label: "ch.ok-ia.balise-entites", qos: .utility)

    /// La balise qui porte `json`. Les « -- » s'écrivent « -- » : un commentaire HTML ne doit
    /// pas en contenir, et le JSON les relit pareil.
    static func balise(_ json: String) -> String {
        entete + "\n" + json.replacingOccurrences(of: "--", with: "-\\u002d") + "\n-->"
    }

    /// Le texte avec `json` sous le titre des entités (à la place d'une balise déjà là), ou nil s'il
    /// n'y a rien à changer — pas de section des entités, ou la même balise.
    nonisolated static func avec(_ json: String, dans texte: String) -> String? {
        let nouvelle = balise(json)
        if texte.contains(nouvelle) { return nil }
        var t = texte
        if let re = expression {
            t = re.stringByReplacingMatches(in: t, range: NSRange(t.startIndex..., in: t), withTemplate: "\n")
        }
        // Le titre des entités, hors des blocs de code.
        var lignes = t.components(separatedBy: "\n")
        var dansCode = false, titre: Int?
        for (i, l) in lignes.enumerated() {
            let s = l.trimmingCharacters(in: .whitespaces)
            if s.hasPrefix("```") || s.hasPrefix("~~~") { dansCode.toggle(); continue }
            guard !dansCode, let m = s.range(of: #"^#{1,6}\s+"#, options: .regularExpression) else { continue }
            if RapportDecoupe.estTitreEntites(RapportDecoupe.sansNumero(String(s[m.upperBound...]).trimmingCharacters(in: .whitespaces))) {
                titre = i
                break
            }
        }
        guard let titre else { return nil }
        // Une ligne vide de chaque côté : la balise reste un bloc HTML à elle seule.
        var suite = titre + 1
        while suite < lignes.count && lignes[suite].trimmingCharacters(in: .whitespaces).isEmpty { suite += 1 }
        lignes.replaceSubrange((titre + 1)..<suite, with: ["", nouvelle, ""])
        let resultat = lignes.joined(separator: "\n")
        return resultat == texte ? nil : resultat
    }

    /// Inscrit `json` dans le fichier du document, si l'app peut y écrire — hors du fil principal.
    /// Un appareil relié au Mac (1.6) : la balise part aussi au Mac, qui l'écrit dans son fichier
    /// (`ClientMac.envoyerBalise`) ; la copie d'ici la garde, comme les annotations.
    @MainActor
    static func inscrire(_ json: String, document d: MarkdownDocument) {
        guard NotesOrateur.modifiable(d), let u = d.sourceURL,
              let donnees = json.data(using: .utf8), (try? JSONSerialization.jsonObject(with: donnees)) is [String: Any]
        else { return }
        if ClientMac.idDuCache(u) != nil {
            // Déjà dans la copie d'ici (le Mac l'a reçue, ou l'a écrite lui-même) : rien à envoyer.
            let copie = (try? Data(contentsOf: u)).flatMap { String(data: $0, encoding: .utf8) }
            if let copie, avec(json, dans: copie) != nil { ClientMac.partage.envoyerBalise(fichier: u, json: json) }
        }
        let racine = VaultStore.partage.resolveFolder()
        file.async {
            let fichier = u.startAccessingSecurityScopedResource()
            let coffre = racine.flatMap { r in
                u.standardizedFileURL.path.hasPrefix(r.standardizedFileURL.path + "/") && r.startAccessingSecurityScopedResource() ? r : nil
            }
            defer {
                if fichier { u.stopAccessingSecurityScopedResource() }
                coffre?.stopAccessingSecurityScopedResource()
            }
            var erreur: NSError?
            var ecrit: String?
            NSFileCoordinator().coordinate(writingItemAt: u, options: .forReplacing, error: &erreur) { cible in
                // Un fichier qui ne se lit pas en UTF-8 garde son encodage : on n'y touche pas.
                guard let octets = try? Data(contentsOf: cible), let texte = String(data: octets, encoding: .utf8),
                      let nouveau = avec(json, dans: texte) else { return }
                if (try? nouveau.write(to: cible, atomically: true, encoding: .utf8)) != nil { ecrit = nouveau }
            }
            if let ecrit {
                let sans = AnnotationsIntegrees.separer(ecrit).texte
                DispatchQueue.main.async { NotesOrateur.retenir(sans, pour: u) }
            }
        }
    }
}
