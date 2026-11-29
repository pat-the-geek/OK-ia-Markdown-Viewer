import Foundation

/// 1.6 — Les invites MCP du coffre (TACHES-1.6.md, point B bis) : des demandes toutes prêtes, que
/// l'utilisateur choisit dans son assistant (le menu « + » de Claude Desktop, `/` dans Claude Code
/// ou VS Code). Chacune devient un message de l'utilisateur qui dit quels outils appeler et
/// rappelle la règle du coffre : rien qui ne soit pas dans les documents, chaque fait cité.
///
/// Le message est en français si l'app est en français, sinon en anglais, avec la langue de l'app
/// demandée pour la réponse : l'assistant répond dans la langue de l'utilisateur sans quinze
/// traductions de consignes.
@MainActor
enum InvitesMCPCoffre {

    struct Argument {
        let nom: String
        let fr: String
        let en: String
        let requis: Bool
    }

    struct Invite {
        let nom: String
        let titre: (fr: String, en: String)
        let description: (fr: String, en: String)
        let arguments: [Argument]
        let message: (_ francais: Bool, _ a: [String: String]) -> String
    }

    private static var francais: Bool { Localization.shared.code.hasPrefix("fr") }

    /// « Answer in Japanese. » quand l'app n'est ni en français ni en anglais.
    private static var langueDeReponse: String {
        let code = Localization.shared.code
        guard !code.hasPrefix("fr"), !code.hasPrefix("en"),
              let nom = Locale(identifier: "en").localizedString(forIdentifier: code) else { return "" }
        return "\n\nWrite the answer in \(nom)."
    }

    static let catalogue: [Invite] = [
        Invite(
            nom: "topic_brief",
            titre: ("Note de synthèse sur un sujet", "Brief on a topic"),
            description: ("Une note de synthèse tirée du coffre seul, chaque fait cité par son document.",
                          "A brief drawn from the vault alone, each fact cited to its document."),
            arguments: [Argument(nom: "topic", fr: "Le sujet.", en: "The topic.", requis: true)],
            message: { fr, a in
                let sujet = a["topic"] ?? ""
                return fr ? """
                    Rédige une note de synthèse sur « \(sujet) » à partir de mon coffre md Viewer, et de lui seul.

                    Cherche avec mdviewer_search (essaie plusieurs formulations ; mdviewer_list_entities aide à trouver les noms liés), puis lis les passages utiles avec mdviewer_get_document, section par section pour les longs documents.

                    La note : l'essentiel en un paragraphe, puis les points principaux, puis ce qui reste incertain ou se contredit d'un document à l'autre. Cite chaque fait par le titre et le chemin de son document. N'ajoute rien qui ne soit pas dans les documents ; si le coffre ne suffit pas, dis-le.
                    """ : """
                    Write a brief on "\(sujet)" from my md Viewer vault, and from it alone.

                    Search with mdviewer_search (try several phrasings; mdviewer_list_entities helps find related names), then read the useful passages with mdviewer_get_document, section by section for long documents.

                    The brief: the gist in one paragraph, then the main points, then what remains uncertain or contradicts itself from one document to another. Cite each fact by the title and path of its document. Add nothing that is not in the documents; if the vault is not enough, say so.
                    """
            }),
        Invite(
            nom: "who_is",
            titre: ("Qui est… dans mes documents", "Who is… in my documents"),
            description: ("Une personne, une organisation ou un lieu, d'après le coffre seul.",
                          "A person, organization or place, according to the vault alone."),
            arguments: [Argument(nom: "name", fr: "Le nom.", en: "The name.", requis: true)],
            message: { fr, a in
                let nom = a["name"] ?? ""
                return fr ? """
                    Qui est « \(nom) » d'après mon coffre md Viewer ?

                    Lis sa fiche avec mdviewer_get_entity (sinon, cherche le nom avec mdviewer_search), puis les passages des documents où il apparaît.

                    Dis ce que c'est (personne, organisation, lieu…), ce que mes documents en disent, depuis quand il y apparaît et avec qui il revient le plus souvent. Cite chaque document par son titre et son chemin. Rien qui ne vienne pas du coffre : une description Wikidata de la fiche se présente comme telle.
                    """ : """
                    Who is "\(nom)" according to my md Viewer vault?

                    Read the entity with mdviewer_get_entity (otherwise search the name with mdviewer_search), then the passages of the documents where it appears.

                    Say what it is (person, organization, place…), what my documents say about it, since when it appears and who it comes up with most often. Cite each document by its title and path. Nothing that does not come from the vault: a Wikidata description from the entity is presented as such.
                    """
            }),
        Invite(
            nom: "whats_new",
            titre: ("Ce qui a changé dans le coffre", "What's new in the vault"),
            description: ("Le point de la semaine, commenté : les documents arrivés, les noms nouveaux et ceux qui reviennent.",
                          "The weekly review, explained: new documents, new names and names on the rise."),
            arguments: [Argument(nom: "period", fr: "7d (par défaut), 30d ou since_last_visit.",
                                 en: "7d (default), 30d or since_last_visit.", requis: false)],
            message: { fr, a in
                let p = ["7d", "30d", "since_last_visit"].contains(a["period"] ?? "") ? a["period"]! : "7d"
                return fr ? """
                    Fais-moi le point sur ce qui est entré dans mon coffre md Viewer : appelle mdviewer_week_review avec period « \(p) », puis ouvre les documents qui comptent le plus.

                    Regroupe par sujet, signale les noms nouveaux et ceux qui reviennent plus souvent, et dis en une phrase pourquoi chaque document compte. Cite les documents par leur titre et leur chemin. Une page au plus, rien qui ne soit pas dans les documents.
                    """ : """
                    Give me a review of what came into my md Viewer vault: call mdviewer_week_review with period "\(p)", then open the documents that matter most.

                    Group by topic, point out new names and names that come up more often, and say in one sentence why each document matters. Cite the documents by title and path. One page at most, nothing that is not in the documents.
                    """
            }),
        Invite(
            nom: "slide_outline",
            titre: ("Préparer un diaporama", "Draft a slideshow"),
            description: ("Un diaporama tiré du coffre, en Markdown que md Viewer présente tel quel, notes de l'orateur comprises.",
                          "A slideshow drawn from the vault, in Markdown that md Viewer presents as is, speaker notes included."),
            arguments: [Argument(nom: "topic", fr: "Le sujet.", en: "The topic.", requis: true),
                        Argument(nom: "slides", fr: "Le nombre de diapositives (10 par défaut).",
                                 en: "Number of slides (10 by default).", requis: false)],
            message: { fr, a in
                let sujet = a["topic"] ?? ""
                let n = Int(a["slides"] ?? "").map { min(max($0, 3), 40) } ?? 10
                return fr ? """
                    Prépare un diaporama d'environ \(n) diapositives sur « \(sujet) », à partir de mon coffre md Viewer seul.

                    Cherche et lis les documents utiles (mdviewer_search, mdviewer_get_document). Pour reprendre le ton d'un diaporama existant : mdviewer_get_slides.

                    Rends un seul document Markdown, que md Viewer présente tel quel : les diapositives séparées par une ligne `---` ; un titre `##` par diapositive ; cinq puces courtes au plus ; sous chaque diapositive, les notes de l'orateur dans un commentaire HTML `<!-- … -->`, avec ce qu'il faut dire et la source (titre et chemin du document). Rien qui ne soit pas dans les documents.
                    """ : """
                    Draft a slideshow of about \(n) slides on "\(sujet)", from my md Viewer vault alone.

                    Search and read the useful documents (mdviewer_search, mdviewer_get_document). To match the tone of an existing slideshow: mdviewer_get_slides.

                    Return a single Markdown document that md Viewer presents as is: slides separated by a `---` line; one `##` title per slide; five short bullets at most; under each slide, the speaker notes in an HTML comment `<!-- … -->`, with what to say and the source (title and path of the document). Nothing that is not in the documents.
                    """
            }),
    ]

    // MARK: - prompts/list, prompts/get

    static var declarations: [[String: Any]] {
        let fr = francais
        return catalogue.map { i in
            [
                "name": i.nom,
                "title": fr ? i.titre.fr : i.titre.en,
                "description": fr ? i.description.fr : i.description.en,
                "arguments": i.arguments.map { ["name": $0.nom, "description": fr ? $0.fr : $0.en, "required": $0.requis] as [String: Any] },
            ]
        }
    }

    /// Le résultat de `prompts/get`, ou l'erreur (argument requis manquant, invite inconnue).
    static func obtenir(_ nom: String, _ brut: [String: MCP.Valeur]) -> (resultat: [String: Any]?, erreur: String?) {
        guard let i = catalogue.first(where: { $0.nom == nom }) else { return (nil, "Invite inconnue : \(nom)") }
        var a: [String: String] = [:]
        for (k, v) in brut {
            let t: String?
            switch v {
            case .texte(let s): t = s
            case .nombre(let n): t = n == n.rounded() ? String(Int(n)) : String(n)
            default: t = nil
            }
            if let t = t?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty { a[k] = String(t.prefix(300)) }
        }
        if let manquant = i.arguments.first(where: { $0.requis && a[$0.nom] == nil }) {
            return (nil, "Argument « \(manquant.nom) » manquant.")
        }
        let fr = francais
        let texte = i.message(fr, a) + (fr ? "" : langueDeReponse)
        return ([
            "description": fr ? i.description.fr : i.description.en,
            "messages": [["role": "user", "content": ["type": "text", "text": texte]]],
        ], nil)
    }
}
