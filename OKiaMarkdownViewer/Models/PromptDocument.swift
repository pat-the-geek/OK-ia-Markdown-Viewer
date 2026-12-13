import Foundation

// 1.7 — Le document prompt (Patrick, 13/12/2026 : « Peut-on donner de l'assistance pour les
// documents où on travaille sur un prompt ? Suivant les bonnes pratiques. Un modèle de document et
// des fonctions d'édition », puis « On fait maintenant »).
//
// Un document est un prompt quand son en-tête porte `type: prompt` (le modèle « Prompt » le pose,
// le menu Document aussi). Ce fichier fait ce que le code sait faire seul, sans modèle, donc pour
// tous et testable : vérifier le prompt d'après les conseils publiés par Anthropic et OpenAI, compter
// ses caractères et ses jetons, trouver ses variables `{{nom}}`, et donner le texte à copier — sans
// l'en-tête ni les commentaires, qui sont des notes pour soi.

enum PromptDocument {
    // MARK: L'en-tête

    /// Le document est un prompt : `type: prompt` dans son en-tête.
    nonisolated static func estUnPrompt(entete: String?) -> Bool {
        EnteteYAML.propriete("type", dans: entete)?.lowercased() == "prompt"
    }

    /// La limite de longueur, en caractères (`limite: 3650`, ou `limit:`) : celle de Siri, d'un champ…
    nonisolated static func limite(entete: String?) -> Int? {
        let v = EnteteYAML.propriete("limite", dans: entete) ?? EnteteYAML.propriete("limit", dans: entete)
        guard let v else { return nil }
        let n = Int(v.filter(\.isNumber))
        return (n ?? 0) > 0 ? n : nil
    }

    // MARK: Le texte à copier

    /// Le prompt tel qu'on le colle dans un assistant : sans l'en-tête YAML, sans les commentaires
    /// `<!-- … -->` (les notes pour soi, et le bloc des annotations), sans le mode d'emploi
    /// (`> [!howto]`), sans lignes vides en série.
    nonisolated static func texteACopier(_ texte: String) -> String {
        // Des blocs ```prompt dans le document : le prompt, c'est eux ; le reste (le mode d'emploi,
        // les explications) est pour le lecteur.
        let blocs = blocsPrompt(texte)
        var s = blocs.isEmpty ? texte
            : blocs.map { (texte as NSString).substring(with: $0) }.joined(separator: "\n\n")
        if let re = try? NSRegularExpression(pattern: #"(?s)\A---\n.*?\n---[ \t]*(?:\n|\z)"#) {
            s = re.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: "")
        }
        if let re = try? NSRegularExpression(pattern: #"[ \t]*<!--[\s\S]*?-->[ \t]*"#) {
            s = re.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: "")
        }
        // Le mode d'emploi (13/12/2026, Patrick : « dans les documents du prompt idéal, il faut aussi
        // un mode d'emploi ») : un encadré `> [!howto]`, visible dans le lecteur, est pour soi
        // comme les commentaires — il ne part pas avec le prompt.
        if let re = try? NSRegularExpression(pattern: #"(?m)^[ \t]*>[ \t]*\[!howto\][^\n]*(?:\n[ \t]*>[^\n]*)*"#) {
            s = re.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: "")
        }
        // Les images (13/12/2026) : l'illustration d'un document prompt est pour le coffre, pas pour
        // l'assistant — une image rangée dans le fichier (`data:` en base64) pèserait des milliers de
        // jetons. L'image seule sur sa ligne, et la définition de sa référence, partent.
        for motif in [#"(?m)^[ \t]*!\[[^\]\n]*\](?:\([^)\n]*\)|\[[^\]\n]*\])[ \t]*$"#,
                      #"(?m)^[ \t]*\[[^\]\n]+\]:[ \t]*<?data:image/[^\n]*$"#] {
            if let re = try? NSRegularExpression(pattern: motif) {
                s = re.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: "")
            }
        }
        // Des lignes devenues vides (un commentaire seul sur sa ligne) : au plus une ligne vide.
        var lignes: [String] = []
        for l in s.components(separatedBy: "\n") {
            let vide = l.trimmingCharacters(in: .whitespaces).isEmpty
            if vide, lignes.last?.trimmingCharacters(in: .whitespaces).isEmpty ?? true { continue }
            lignes.append(vide ? "" : l)
        }
        return lignes.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Une estimation du nombre de jetons : environ quatre caractères par jeton dans les écritures
    /// latines, cyrilliques ou grecques ; à peu près un par caractère en chinois, japonais, coréen,
    /// en devanagari ou en thaï. Les assistants comptent chacun à leur façon : un ordre de grandeur.
    nonisolated static func jetonsEstimes(_ s: String) -> Int {
        var denses = 0, autres = 0
        for u in s.unicodeScalars {
            switch u.value {
            case 0x0900...0x0DFF, 0x0E00...0x0E7F, 0x1100...0x11FF, 0x3040...0x30FF, 0x3400...0x4DBF,
                 0x4E00...0x9FFF, 0xAC00...0xD7AF, 0xF900...0xFAFF:
                denses += 1
            default:
                autres += 1
            }
        }
        return denses + Int((Double(autres) / 4).rounded(.up))
    }

    // MARK: Les variables

    /// Les variables `{{nom}}` du texte, dans leur ordre d'apparition, sans doublon (hors des
    /// commentaires et des blocs de code).
    nonisolated static func variables(_ texte: String) -> [String] {
        let lisible = masquer(texte)
        guard let re = try? NSRegularExpression(pattern: #"\{\{\s*([^{}\n]{1,60}?)\s*\}\}"#) else { return [] }
        var vus = Set<String>(), r: [String] = []
        let ns = lisible as NSString
        for m in re.matches(in: lisible, range: NSRange(location: 0, length: ns.length)) {
            let nom = ns.substring(with: m.range(at: 1))
            if vus.insert(nom).inserted { r.append(nom) }
        }
        return r
    }

    /// Le texte avec les variables remplies ; une variable sans valeur reste telle quelle.
    nonisolated static func remplir(_ texte: String, _ valeurs: [String: String]) -> String {
        guard let re = try? NSRegularExpression(pattern: #"\{\{\s*([^{}\n]{1,60}?)\s*\}\}"#) else { return texte }
        let ns = texte as NSString
        var s = texte
        for m in re.matches(in: texte, range: NSRange(location: 0, length: ns.length)).reversed() {
            let nom = ns.substring(with: m.range(at: 1))
            guard let v = valeurs[nom], !v.isEmpty, let r = Range(m.range, in: s) else { continue }
            s.replaceSubrange(r, with: v)
        }
        return s
    }

    // MARK: La vérification

    enum Genre: String, Equatable, Sendable {
        case rubrique, balise, variable, emphase, negation, doublon, longueur
    }

    struct Remarque: Equatable, Identifiable, Sendable {
        let genre: Genre
        /// Le passage montré dans le texte (unités UTF-16) ; longueur nulle pour une remarque sur
        /// tout le document (une rubrique qui manque, la longueur).
        let plage: NSRange
        let extrait: String
        let detail: String
        var id: String { "\(genre.rawValue)-\(plage.location)-\(plage.length)-\(detail.hashValue)" }
    }

    /// Les rubriques que le modèle « Prompt » pose, dans l'ordre. Une vérification les reconnaît
    /// dans la langue de l'app, en français et en anglais.
    nonisolated static let rubriques = ["Rôle et contexte", "Objectif", "Données", "Consignes", "Contraintes",
                                        "Format de sortie", "Exemples", "Vérification"]
    nonisolated static let rubriquesAnglaises = ["Role and context", "Goal", "Data", "Instructions", "Constraints",
                                                 "Output format", "Examples", "Check"]

    /// Ce qui manque le plus souvent à un prompt, et ce que dit la remarque.
    nonisolated static let rubriquesEssentielles: [(cle: String, conseil: String)] = [
        ("Objectif", "Pas de rubrique « Objectif » : dites en une phrase ce que vous attendez."),
        ("Format de sortie", "Pas de rubrique « Format de sortie » : décrivez la forme exacte de la réponse."),
        ("Exemples", "Pas de rubrique « Exemples » : un à trois exemples variés guident mieux qu’une longue consigne."),
    ]

    /// Les balises HTML qui n'ont pas de fermeture : elles ne comptent pas parmi les balises du prompt.
    nonisolated static let balisesSansFin: Set<String> = ["br", "hr", "img", "input", "meta", "link", "source", "wbr", "col", "area", "base", "embed", "param", "track"]

    /// Des mots qui crient, en capitales : avec les modèles récents, ils font plus de mal que de bien
    /// (ils suivent la consigne trop loin). Une raison aide davantage.
    nonisolated static let motsQuiCrient: Set<String> = MotsQuiCrient.liste

    /// Une consigne en négatif, en tête de ligne ou de phrase : mieux vaut dire ce qu'il faut faire.
    nonisolated static let debutsNegatifs = [
        "ne pas ", "n’", "n'", "ne ", "pas de ", "jamais ", "aucun ", "aucune ", "évite ", "évitez ", "éviter ",
        "don't ", "don’t ", "do not ", "never ", "avoid ", "no ",
        "nicht ", "kein ", "keine ", "niemals ", "vermeide ",
        "no ", "nunca ", "evita ", "evite ",
        "non ", "mai ", "evita ",
        "não ", "nunca ",
        "niet ", "geen ", "nooit ", "vermijd ",
    ]

    /// Au-delà de tant de mots qui crient dans un document, chacun est signalé.
    nonisolated static let seuilEmphase = 2

    /// Les remarques sur le texte d'un prompt (le corps, sans son en-tête), dans l'ordre du texte.
    /// `limite` : la limite de l'en-tête, comparée au texte à copier.
    nonisolated static func verifier(_ texte: String, limite: Int? = nil) -> [Remarque] {
        let lisible = masquer(texte)
        let ns = lisible as NSString
        let tout = NSRange(location: 0, length: ns.length)
        var r: [Remarque] = []
        func extrait(_ p: NSRange) -> String {
            (texte as NSString).substring(with: p).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        // Les rubriques : seulement quand le prompt en a (deux titres au moins). Un prompt court,
        // d'un seul bloc, n'en a pas besoin.
        let titres = titresDeRubrique(lisible)
        if titres.count >= 2 {
            for (cle, conseil) in rubriquesEssentielles {
                let noms = Set([cle, tr(cle), rubriquesAnglaises[rubriques.firstIndex(of: cle) ?? 0]].map(normaliser))
                if !titres.contains(where: { noms.contains(normaliser($0)) }) {
                    r.append(Remarque(genre: .rubrique, plage: NSRange(location: 0, length: 0), extrait: "", detail: tr(conseil)))
                }
            }
        }

        // Les balises : chaque ouverture a sa fermeture, dans l'ordre.
        if let re = try? NSRegularExpression(pattern: #"<(/?)([A-Za-z][\w.-]*)(?:\s[^<>]*)?(/?)>"#) {
            var pile: [(String, NSRange)] = []
            for m in re.matches(in: lisible, range: tout) {
                let fermeture = m.range(at: 1).length > 0
                let nom = ns.substring(with: m.range(at: 2))
                let autoFermee = m.range(at: 3).length > 0
                if autoFermee || balisesSansFin.contains(nom.lowercased()) { continue }
                if !fermeture {
                    pile.append((nom, m.range))
                } else if let k = pile.lastIndex(where: { $0.0 == nom }) {
                    // Les balises ouvertes après elle et jamais fermées.
                    for (n, p) in pile[(k + 1)...] {
                        r.append(Remarque(genre: .balise, plage: p, extrait: extrait(p),
                                          detail: tr("La balise <%@> n’est jamais fermée.", n)))
                    }
                    pile.removeSubrange(k...)
                } else {
                    r.append(Remarque(genre: .balise, plage: m.range, extrait: extrait(m.range),
                                      detail: tr("La balise </%@> ferme une balise qui n’est pas ouverte.", nom)))
                }
            }
            for (n, p) in pile {
                r.append(Remarque(genre: .balise, plage: p, extrait: extrait(p),
                                  detail: tr("La balise <%@> n’est jamais fermée.", n)))
            }
        }

        // Les variables à remplir avant l'envoi.
        if let re = try? NSRegularExpression(pattern: #"\{\{\s*([^{}\n]{1,60}?)\s*\}\}"#) {
            var vues = Set<String>()
            for m in re.matches(in: lisible, range: tout) {
                let nom = ns.substring(with: m.range(at: 1))
                guard vues.insert(nom).inserted else { continue }
                r.append(Remarque(genre: .variable, plage: m.range, extrait: extrait(m.range),
                                  detail: tr("Variable « %@ » : à remplir avant l’envoi (« Copier le prompt » la demande).", nom)))
            }
        }

        // Les mots qui crient.
        var cris: [NSRange] = []
        if let re = try? NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])\p{Lu}{3,}(?![\p{L}\p{N}])"#) {
            for m in re.matches(in: lisible, range: tout) where motsQuiCrient.contains(ns.substring(with: m.range)) {
                cris.append(m.range)
            }
        }
        if cris.count > seuilEmphase {
            for p in cris {
                r.append(Remarque(genre: .emphase, plage: p, extrait: ligne(de: p, dans: texte),
                                  detail: tr("« %@ » en capitales : les modèles récents suivent déjà les consignes ; une raison aide davantage qu’un cri.", ns.substring(with: p))))
            }
        }

        // Les consignes en négatif, et les consignes en double.
        var dejaVues: [String: NSRange] = [:]
        var debut = 0
        for l in lisible.components(separatedBy: "\n") {
            let longueur = (l as NSString).length
            defer { debut += longueur + 1 }
            let p = NSRange(location: debut, length: longueur)
            let corps = sansMarqueDeListe(l)
            guard !corps.isEmpty else { continue }
            let bas = corps.lowercased()
            if debutsNegatifs.contains(where: { bas.hasPrefix($0) }) {
                r.append(Remarque(genre: .negation, plage: p, extrait: extrait(p),
                                  detail: tr("Consigne en négatif : dites plutôt ce qu’il faut faire, et pourquoi.")))
            }
            // Une consigne de quelques mots au moins, répétée mot pour mot.
            let cle = normaliser(corps)
            if corps.split(separator: " ").count >= 4 {
                if dejaVues[cle] != nil {
                    r.append(Remarque(genre: .doublon, plage: p, extrait: extrait(p),
                                      detail: tr("Consigne en double : elle est déjà plus haut.")))
                } else {
                    dejaVues[cle] = p
                }
            }
        }

        r.sort { $0.plage.location < $1.plage.location }

        // La longueur, en tête : c'est elle qui fait refuser un prompt (Siri, un champ limité).
        if let limite {
            let n = texteACopier(texte).count
            if n > limite {
                r.insert(Remarque(genre: .longueur, plage: NSRange(location: 0, length: 0), extrait: "",
                                  detail: tr("%@ caractères : %@ de trop pour la limite de %@.",
                                             String(n), String(n - limite), String(limite))), at: 0)
            }
        }
        return r
    }

    /// Où ajouter à une rubrique (« Exemples ») : juste après sa dernière ligne écrite, avant la
    /// rubrique suivante. Nil si le texte n'a pas cette rubrique.
    nonisolated static func finDeRubrique(_ cle: String, dans texte: String) -> Int? {
        let noms = Set([cle, tr(cle), rubriquesAnglaises[rubriques.firstIndex(of: cle) ?? 0]].map(normaliser))
        let lisible = masquer(texte)
        let ns = lisible as NSString
        var dedans = false, niveau = 0, fin: Int?
        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: .byLines) { l, r, _, stop in
            let ligne = (l ?? "").trimmingCharacters(in: .whitespaces)
            let dieses = ligne.prefix(while: { $0 == "#" }).count
            let estTitre = dieses > 0 && dieses <= 6 && ligne.dropFirst(dieses).first == " "
            if dedans {
                if estTitre && dieses <= niveau { stop.pointee = true; return }
                // Une ligne écrite (un commentaire masqué compte aussi : il est dans le texte).
                if !(texte as NSString).substring(with: r).trimmingCharacters(in: .whitespaces).isEmpty {
                    fin = NSMaxRange(r)
                }
            } else if estTitre, noms.contains(normaliser(String(ligne.dropFirst(dieses)))) {
                dedans = true; niveau = dieses; fin = NSMaxRange(r)
            }
        }
        return fin
    }

    /// Le bloc d'exemple vide qu'a posé le modèle (`<exemple>` puis `</exemple>`, rien entre) :
    /// les exemples proposés prennent sa place plutôt que de s'ajouter après lui.
    nonisolated static func exempleVide(dans texte: String) -> NSRange? {
        let noms = Set(["exemple", "example", tr("exemple")].map { NSRegularExpression.escapedPattern(for: $0) })
        let motif = "<(" + noms.joined(separator: "|") + ")>\\s*</\\1>"
        guard let re = try? NSRegularExpression(pattern: motif) else { return nil }
        let lisible = masquer(texte)
        return re.firstMatch(in: lisible, range: NSRange(location: 0, length: (lisible as NSString).length))?.range
    }

    // MARK: Outils

    /// Le texte où l'en-tête, les commentaires et les blocs de code deviennent des blancs : les
    /// positions ne bougent pas, mais rien n'y est vérifié (un exemple de code peut crier).
    nonisolated static func masquer(_ texte: String) -> String {
        let m = NSMutableString(string: texte)
        func blanchir(_ r: NSRange) {
            let s = m.substring(with: r)
            m.replaceCharacters(in: r, with: String(s.utf16.map { $0 == 10 ? "\n" : " " }.joined()))
        }
        // Des blocs ```prompt : seul leur contenu est le prompt (leurs clôtures comprises, blanchies).
        let blocs = blocsPrompt(texte)
        if !blocs.isEmpty {
            var debut = 0
            for b in blocs {
                if b.location > debut { blanchir(NSRange(location: debut, length: b.location - debut)) }
                debut = NSMaxRange(b)
            }
            if m.length > debut { blanchir(NSRange(location: debut, length: m.length - debut)) }
        }
        for p in [#"(?s)\A---\n.*?\n---[ \t]*(?:\n|\z)"#,
                  #"(?m)^[ \t]*(```|~~~)[^\n]*\n[\s\S]*?^[ \t]*\1[^\n]*$"#,
                  #"<!--[\s\S]*?-->"#,
                  #"`[^`\n]+`"#] {
            guard let re = try? NSRegularExpression(pattern: p) else { continue }
            for r in re.matches(in: m as String, range: NSRange(location: 0, length: m.length)).reversed() { blanchir(r.range) }
        }
        return m as String
    }

    /// Les noms d'un bloc de code qui est un prompt (les mêmes que la coloration).
    nonisolated static let langagesPrompt: Set<String> = ["prompt", "prompts", "llm", "system-prompt"]

    /// Le contenu des blocs ```prompt du texte (sans leurs clôtures), dans l'ordre. Une clôture de
    /// quatre accents graves (````prompt) laisse le prompt contenir des blocs de code à trois.
    nonisolated static func blocsPrompt(_ texte: String) -> [NSRange] {
        let ns = texte as NSString
        var r: [NSRange] = []
        var ouvert: (car: Character, n: Int, prompt: Bool, debut: Int)?
        var pos = 0
        while pos < ns.length {
            let ligne = ns.lineRange(for: NSRange(location: pos, length: 0))
            let brut = ns.substring(with: ligne)
            let l = brut.trimmingCharacters(in: .whitespacesAndNewlines)
            if let c = l.first, c == "`" || c == "~" {
                let n = l.prefix(while: { $0 == c }).count
                if n >= 3 {
                    let info = l.dropFirst(n).trimmingCharacters(in: .whitespaces)
                    if let o = ouvert {
                        if c == o.car, n >= o.n, info.isEmpty {
                            if o.prompt { r.append(NSRange(location: o.debut, length: ligne.location - o.debut)) }
                            ouvert = nil
                        }
                    } else if !(c == "`" && info.contains("`")) {
                        let nom = info.split(separator: " ").first.map { $0.lowercased() } ?? ""
                        ouvert = (c, n, langagesPrompt.contains(nom), NSMaxRange(ligne))
                    }
                }
            }
            pos = NSMaxRange(ligne)
        }
        if let o = ouvert, o.prompt { r.append(NSRange(location: o.debut, length: ns.length - o.debut)) }
        return r
    }

    /// Les titres du document (« ## Objectif » → « Objectif »), de tous niveaux sauf le premier.
    nonisolated static func titresDeRubrique(_ texte: String) -> [String] {
        texte.components(separatedBy: "\n").compactMap { l in
            let t = l.trimmingCharacters(in: .whitespaces)
            guard t.hasPrefix("##") else { return nil }
            let nom = t.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)
            return nom.isEmpty ? nil : nom
        }
    }

    nonisolated static func normaliser(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
            .components(separatedBy: .whitespaces).filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Une ligne sans sa marque de liste (« - », « * », « 1. », « > »).
    nonisolated static func sansMarqueDeListe(_ l: String) -> String {
        var s = l.trimmingCharacters(in: .whitespaces)
        if let re = try? NSRegularExpression(pattern: #"^(?:[-*+]\s+(?:\[[ xX]\]\s+)?|\d+[.)]\s+|>\s*)"#),
           let m = re.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)),
           let r = Range(m.range, in: s) {
            s.removeSubrange(r)
        }
        return s.trimmingCharacters(in: .whitespaces)
    }

    /// La ligne qui contient un passage, pour la montrer dans la remarque.
    nonisolated static func ligne(de p: NSRange, dans texte: String) -> String {
        let ns = texte as NSString
        return ns.substring(with: ns.lineRange(for: p)).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
