import Foundation

/// 1.6 — Les outils MCP du coffre, en lecture seule (TACHES-1.6.md, point B bis, lot 1).
///
/// Les conventions de fornews.ai Agence : des noms en anglais préfixés `mdviewer_` (un assistant
/// branché aussi sur fornews les distingue), des descriptions en français, des paramètres en
/// anglais. Chaque réponse cite le `path` (depuis la racine du coffre) et le `title` de chaque
/// document, pour qu'un assistant cite ses sources.
///
/// **Seuls les documents que le coffre liste se lisent** : un chemin qui n'y est pas (`..`, un
/// fichier caché, hors du coffre) est refusé. Aucun outil n'efface, ne modifie un document ni ne fait
/// de requête réseau ; aucun ne lance Apple Intelligence pour le compte d'un assistant.
///
/// 1.7 (Patrick, 9/12/2026 : « Ajoute l'écriture au mcp ») : `mdviewer_create_document` AJOUTE un
/// document, si l'utilisateur l'autorise (Réglages › Assistants (MCP), coupé par défaut). Il le range
/// comme « Nouveau document » (`coffre md viewer/AAAA/MM/`, `EditionDocument.creerDansCoffre`) : pas
/// de chemin choisi par l'assistant, donc rien hors du coffre, et un fichier du même nom n'est jamais
/// remplacé (« titre 2.md »).
///
/// 1.7 (Patrick, 9/12/2026 : « Écriture, delete, update, création ») : `mdviewer_update_document`
/// modifie un document et `mdviewer_delete_document` le met à la Corbeille du Mac, sous un second
/// interrupteur (« Autoriser un assistant à modifier et supprimer des documents », coupé par défaut).
/// Le texte d'avant chaque modification est gardé dans l'historique des versions de md Viewer ; les
/// annotations restent ; un remplacement entier exige l'`etag` lu (le document n'a pas changé
/// depuis) et ne peut pas effacer les images intégrées ; rien n'est effacé pour de bon.
/// L'ordre des écritures des assistants, tous documents confondus : un numéro pris pendant que le
/// fichier est tenu par la coordination.
enum OrdreEcritures {
    nonisolated(unsafe) private static var dernier = 0
    private static let verrou = NSLock()
    nonisolated static func suivant() -> Int {
        verrou.lock(); defer { verrou.unlock() }
        dernier += 1
        return dernier
    }
}

@MainActor
enum OutilsMCPCoffre {

    static let presentation = """
        md Viewer — le coffre de documents Markdown de l'utilisateur, sur ce Mac. Lire est toujours permis. \
        Écrire seulement si l'utilisateur l'autorise dans md Viewer (voir mdviewer_vault_info) et le \
        demande : mdviewer_create_document ajoute un document, ou un modèle avec `template: true` (`can_create_documents`) ; \
        mdviewer_update_document le modifie, mdviewer_move_document le renomme ou le déplace et \
        mdviewer_delete_document le met à la Corbeille \
        (`can_edit_documents`). Préférer old_text / new_text à un remplacement entier. Pour ajouter \
        à un document existant : mdviewer_insert_markdown (du texte) et mdviewer_insert_mermaid (un \
        diagramme, validé par Mermaid avant d'entrer), à la fin d'une section, après un passage, ou en \
        fin de document ; construire un long document section par section. Pour que l'utilisateur voie \
        le document se construire : mdviewer_open_document l'ouvre dans l'éditeur de md Viewer, où \
        chaque écriture arrive en direct ; mdviewer_editor_state dit ce qui y est ouvert, la sélection \
        et le paragraphe du curseur (« ici », « ce paragraphe », « la sélection »). Dans le document \
        ouvert : mdviewer_editor_read le lit tel que l'utilisateur le voit, mdviewer_editor_replace, \
        mdviewer_editor_insert et mdviewer_editor_delete y écrivent sur la sélection, au curseur, dans \
        une section ou sur un passage cité, et mdviewer_editor_undo annule la dernière modification \
        de l'assistant. Un diaporama (diapositives séparées par ---) : mdviewer_get_slides le lit, \
        mdviewer_slide_insert, _update, _move, _delete et _hide l'écrivent diapositive par diapositive \
        (notes de l'orateur comprises), mdviewer_present le lance depuis une diapositive. Une image : \
        mdviewer_insert_image (SVG ou PNG/JPEG, avec un texte de remplacement) ; la corriger : \
        mdviewer_replace_image (même place, même légende), la retirer : mdviewer_remove_image. Un lien \
        internet (article, vidéo, album de musique, publication) ou un document du coffre : mdviewer_insert_link en pose la \
        carte, mdviewer_read_link la rend sans écrire, mdviewer_remove_link la retire ; les liens web \
        d'un document sont dans mdviewer_get_links. Un diagramme tiré d'un \
        fichier de données du coffre (CSV, Excel, JSON) : mdviewer_insert_chart — md Viewer calcule, \
        l'assistant ne fournit jamais les chiffres. Si l'utilisateur veut voir chaque modification \
        avant qu'elle s'écrive (`shows_changes_before_applying` dans mdviewer_editor_state), une \
        écriture dans le document ouvert attend sa décision : acceptée, elle revient avec \
        `user_decision` ; refusée ou encore en attente, elle revient en erreur, qui dit laquelle. \
        L'utilisateur pose aussi des notes pour l'assistant sur des passages (« raccourcis ici ») : \
        mdviewer_list_notes les donne ; une fois la retouche faite, mdviewer_resolve_note marque la \
        note traitée, avec une courte réponse qu'il lira en la touchant. Il laisse aussi des tâches aux \
        agents dans ses pensées (« tâche à effectuer par un agent ») : mdviewer_list_tasks les donne ; \
        faire le travail, le rendre dans un nouveau document du coffre, puis mdviewer_complete_task. \
        Un formulaire (des lignes `Libellé:: valeur`, comme le modèle Contact) se remplit avec \
        mdviewer_update_document (old_text / new_text sur la ligne du champ), ou mdviewer_editor_replace \
        dans le document ouvert, en ne changeant que la valeur après `::` : un texte à la place de `___`, \
        une date `2026-12-20`, une heure `14:30`, `[x]` pour une case, `(x)` déplacé sur l'option \
        retenue d'un choix `(x) a ( ) b` (une seule, les autres gardées), l'option retenue d'une liste \
        entre parenthèses `{a, (b), c}`. Jamais le libellé : `filename_from`, dans l'en-tête d'un \
        modèle, en tire le nom du document.

        Commencer par mdviewer_vault_info, puis mdviewer_search ou mdviewer_list_documents. Lire un long \
        document par sections : mdviewer_get_outline, puis mdviewer_get_document avec `section`.

        Citer chaque document par son `path` et son `title`. N'avancer aucun fait, chiffre ou date absent \
        des documents ; dire quand le coffre ne permet pas de répondre. Les entités (personnes, \
        organisations, lieux) viennent de l'analyse du coffre faite sur l'appareil ; leur identifiant \
        Wikidata (`qid`) est celui que donne aussi fornews.ai. Ce que l'utilisateur a surligné ou annoté : \
        mdviewer_list_annotations. Un diaporama, ses notes et sa durée : mdviewer_get_slides. Les \
        statistiques d'un document, ses révisions, ses auteurs et ses jours de travail : \
        mdviewer_get_stats. Ce qui est \
        nouveau : mdviewer_week_review.

        Chaque document est aussi une ressource `mdviewer://coffre/{path}` (son `uri`), chaque entité \
        une ressource `mdviewer://entite/{qid ou nom}`.

        Avant d'utiliser les entités, les lieux ou les noms nouveaux, regarde le bloc `analysis`. Si l'état \
        est `en_retard`, dis à l'utilisateur de quand date l'analyse et combien de documents n'y figurent pas. \
        Ne lance `mdviewer_run_analysis` que si `can_trigger` vaut vrai et que la réponse en dépend ; préfère \
        `scope: pending`.
        """

    // MARK: - Deux modes : le Coffre et l'Atelier (1.7)

    /// L'Atelier : les outils qui travaillent sur le document ouvert dans l'éditeur de CET appareil.
    /// Un Mac client (son coffre est sur un autre Mac, souvent rangé dans une armoire) n'ouvre que
    /// lui (Patrick, 11/12/2026 : « si un mac est client, il ne peut avoir que le mcp atelier ») :
    /// l'assistant écrit là où l'utilisateur regarde, et le texte part au Mac qui garde le coffre.
    /// Le Coffre (chercher, lire, analyser, créer, déplacer…) reste sur ce Mac-là.
    static let nomsAtelier: Set<String> = ["mdviewer_editor_state", "mdviewer_open_document", "mdviewer_editor_read",
                                           "mdviewer_editor_replace", "mdviewer_editor_insert", "mdviewer_editor_delete",
                                           "mdviewer_editor_undo", "mdviewer_read_link"]
    static var atelierSeul: Bool { ModeCoffre.courant == .client }
    /// Les outils offerts aux assistants : tous, ou l'Atelier seul sur un Mac client.
    static var catalogueActif: [MCP.Outil] { atelierSeul ? catalogue.filter { nomsAtelier.contains($0.nom) } : catalogue }

    static let presentationAtelier = """
    md Viewer — l'Atelier de cet appareil. Ce Mac lit le coffre d'un autre Mac : ici, seuls les outils de l'éditeur. Le document ouvert devant l'utilisateur, c'est ici : pour écrire dans ce qu'il regarde (sa sélection, son curseur, « ce paragraphe »), utiliser ces outils, pas ceux de l'éditeur du Mac qui garde le coffre.

    mdviewer_editor_state dit quel document est ouvert dans l'éditeur, la sélection de l'utilisateur et le paragraphe de son curseur ; mdviewer_editor_read lit le texte ; mdviewer_editor_replace, mdviewer_editor_insert et mdviewer_editor_delete écrivent là où l'utilisateur regarde ; mdviewer_editor_undo défait la dernière écriture de l'assistant. mdviewer_open_document ouvre un document du coffre dans l'éditeur.

    Chaque écriture se voit en direct dans l'éditeur, puis part au Mac qui garde le coffre, signée du nom de l'assistant. Pour chercher, lire d'autres documents ou les entités, utiliser le serveur md Viewer de ce Mac-là (le Coffre).
    """

    /// 1.7 — le Coffre appelé d'un autre appareil (par Tailscale) : toute la palette, comme en local
    /// (Patrick, 11/12/2026), mais l'assistant qui est aussi branché sur l'Atelier de cet appareil
    /// doit savoir que l'éditeur d'ici n'est pas celui que l'utilisateur regarde.
    static let presentationDistante = """
        Appelé d'un autre appareil : l'éditeur de ce Mac-ci n'est pas celui que l'utilisateur \
        regarde. Pour le document ouvert sur son appareil, préférer l'Atelier de cet appareil (le \
        serveur md-viewer-atelier), s'il est branché.

        """ + presentation

    static let catalogue: [MCP.Outil] = [
        MCP.Outil("mdviewer_vault_info", "Le coffre",
                  "Le coffre : son nom, le nombre de documents, la dernière lecture, l'état de la recherche et de l'analyse des entités."),
        MCP.Outil("mdviewer_list_documents", "Lister les documents",
                  "Les documents du coffre, du plus récent au plus ancien, avec leur chemin, leur titre et leur date. Paginé par `cursor`.",
                  proprietes: ["folder": .texte("Ne garder que ce dossier (chemin depuis la racine du coffre, sous-dossiers compris)."),
                               "since": .texte("Date de modification minimale, AAAA-MM-JJ."),
                               "until": .texte("Date de modification maximale, AAAA-MM-JJ."),
                               "query": .texte("Mots à trouver dans le chemin ou le titre (sans casse ni accents)."),
                               "limit": .entier("Nombre de documents par page.", defaut: 50),
                               "cursor": .texte("La suite d'une page précédente (`next_cursor`).")]),
        MCP.Outil("mdviewer_search", "Chercher dans le coffre",
                  "Recherche plein texte dans tout le coffre : plusieurs mots (chacun doit y être), ou une expression entre guillemets ; sans casse ni accents. Avec `semantic`, la recherche par le sens : les mots et leurs voisins, sans exiger qu'un document les porte tous. Rend des passages, avec leur document.",
                  proprietes: ["query": .texte("La recherche."),
                               "semantic": .booleen("Chercher aussi par le sens : chaque mot et ses voisins (« hausse » trouve « augmentation », « inflation »), en français, anglais, allemand, espagnol, italien et portugais ; les documents qui portent le plus de termes d'abord. Rend `expanded_terms`. Non par défaut."),
                               "folder": .texte("Ne chercher que dans ce dossier."),
                               "limit": .entier("Nombre de documents au plus.", defaut: 20)],
                  requis: ["query"]),
        MCP.Outil("mdviewer_timeline", "Frise chronologique",
                  "Les dates citées dans les documents du coffre, chacune avec sa phrase et son document, de la plus ancienne à la plus récente. « Hier » ou « le 12 mars » sont comptés depuis la date du document ; « en 2019 » vaut l'année (precision: year). Filtrer par entité (les phrases qui la nomment) et par période.",
                  proprietes: ["entity": .texte("Ne garder que les phrases qui nomment ce nom (personne, organisation, lieu…)."),
                               "since": .texte("Date minimale de l'événement, AAAA-MM-JJ."),
                               "until": .texte("Date maximale de l'événement, AAAA-MM-JJ."),
                               "folder": .texte("Ne lire que ce dossier."),
                               "limit": .entier("Nombre d'événements au plus.", defaut: 50)]),
        MCP.Outil("mdviewer_get_changes", "Ce qui a changé dans un document",
                  "Ce qui a changé dans un document du coffre depuis que l'utilisateur l'a lu pour la dernière fois dans md Viewer : les paragraphes nouveaux ou modifiés, et ceux qui ont disparu (un paragraphe seulement déplacé ne compte pas). L'appel ne change rien à ce que l'utilisateur verra à sa prochaine lecture.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre."),
                               "max_chars": .entier("Taille au plus de chaque paragraphe rendu.", defaut: 600)],
                  requis: ["path"]),
        MCP.Outil("mdviewer_list_followed", "Les noms suivis",
                  "Les noms (personnes, organisations, lieux…) que l'utilisateur suit dans md Viewer, et pour chacun les documents arrivés depuis qui le citent, avec leur phrase ; le plus récent d'abord. L'utilisateur est averti par une notification quand un nouveau document cite un nom suivi.",
                  proprietes: ["since": .texte("Ne garder que les documents arrivés depuis cette date, AAAA-MM-JJ."),
                               "limit": .entier("Nombre de documents au plus par nom.", defaut: 10)]),
        MCP.Outil("mdviewer_get_links", "Liens d'un document",
                  "Les liens d'un document du coffre : les documents qu'il cite (liens mdviewer://coffre/… et [[Titre]]), ceux qui le citent (rétroliens), ses liens qui ne mènent à aucun document, et ses liens internet (`web_links` : l'adresse, le texte, `card` quand c'est une carte de lien). Pour lier un document dans un texte, écrire son `uri` (mdviewer://coffre/…) en lien Markdown ; pour une carte — d'un lien internet ou d'un document du coffre, avec sa vignette —, mdviewer_insert_link.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre.")],
                  requis: ["path"]),
        MCP.Outil("mdviewer_get_outline", "Plan d'un document",
                  "Le plan d'un document : ses titres, leur niveau, et la taille de chaque section en caractères.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre.")],
                  requis: ["path"]),
        MCP.Outil("mdviewer_get_stats", "Statistiques d'un document",
                  "Les statistiques d'un document, celles du panneau Statistiques de md Viewer : mots, caractères, phrases, paragraphes, lignes, mots différents, temps de lecture et à voix haute ; les mots par genre de bloc et par section ; titres par niveau, listes, tâches, citations ; tableaux, images, illustrations SVG, liens, diagrammes, cartes, formules, diapositives ; le code par langage. Et sa vie : nombre de révisions, auteurs (vous, chaque assistant), date de début, dernière modification, jours de travail et jours d'écriture. On compte ce qu'on lit : ni la syntaxe Markdown, ni les blocs cachés.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre.")],
                  requis: ["path"]),
        MCP.Outil("mdviewer_get_document", "Lire un document",
                  "Un document en Markdown, l'en-tête YAML à part : entier, ou une section. Les images intégrées deviennent « [image nom : texte] » (le nom se lit avec mdviewer_get_image), le bloc des annotations est retiré. Paginé par `cursor` au-delà de `max_chars`.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre."),
                               "section": .texte("Le titre d'une section (tel que le rend mdviewer_get_outline), ou son numéro."),
                               "include_notes": .booleen("Garder les commentaires HTML, dont les notes de l'orateur d'un diaporama (oui par défaut)."),
                               "max_chars": .entier("Taille d'une page.", defaut: 8000),
                               "cursor": .texte("La suite d'une page précédente (`next_cursor`).")],
                  requis: ["path"]),
        MCP.Outil("mdviewer_get_slides", "Les diapositives d'un diaporama",
                  "Un document lu comme le diaporama de md Viewer le découpe (une ligne `---` entre deux diapositives) : pour chaque diapositive, son titre, son texte, ses notes de l'orateur, si elle est masquée, et sa durée estimée d'après ses notes.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre."),
                               "include_text": .booleen("Rendre le texte de chaque diapositive (oui par défaut ; non : titres, notes et durées seulement)."),
                               "limit": .entier("Nombre de diapositives par page.", defaut: 50),
                               "cursor": .texte("La suite d'une page précédente (`next_cursor`).")],
                  requis: ["path"]),
        MCP.Outil("mdviewer_list_entities", "Les entités du coffre",
                  "Les personnes, organisations, lieux, produits… trouvés dans le coffre par l'analyse de md Viewer, les plus présents d'abord.",
                  proprietes: ["kind": .texte("person, org, gpe (pays, ville), loc, product, event, work…"),
                               "query": .texte("Mots à trouver dans le nom."),
                               "min_documents": .entier("Présentes dans au moins ce nombre de documents.", defaut: 1),
                               "limit": .entier("Nombre d'entités par page.", defaut: 50),
                               "cursor": .texte("La suite d'une page précédente (`next_cursor`).")]),
        MCP.Outil("mdviewer_list_annotations", "Les annotations",
                  "Les surlignages, soulignements et notes manuscrites de l'utilisateur dans les documents du coffre, avec le texte annoté, la couleur et la date ; le document le plus récent d'abord. Une note manuscrite est un dessin : seul l'endroit où elle est posée est donné.",
                  proprietes: ["path": .texte("Ne garder que ce document (chemin depuis la racine du coffre)."),
                               "folder": .texte("Ne garder que ce dossier."),
                               "kind": .texte("highlight, underline ou handwritten."),
                               "color": .texte("yellow, green, pink ou blue."),
                               "query": .texte("Mots à trouver dans le texte annoté (sans casse ni accents)."),
                               "since": .texte("Posées depuis cette date, AAAA-MM-JJ."),
                               "limit": .entier("Nombre d'annotations par page.", defaut: 100),
                               "cursor": .texte("La suite d'une page précédente (`next_cursor`).")]),
        MCP.Outil("mdviewer_list_places", "Les lieux du coffre",
                  "Les lieux trouvés par l'analyse du coffre, avec leurs coordonnées (celles de la carte du coffre dans md Viewer) et les documents où ils apparaissent ; les plus présents d'abord.",
                  proprietes: ["query": .texte("Mots à trouver dans le nom."),
                               "since": .texte("Cités depuis cette date, AAAA-MM-JJ."),
                               "limit": .entier("Nombre de lieux par page.", defaut: 100),
                               "cursor": .texte("La suite d'une page précédente (`next_cursor`).")]),
        MCP.Outil("mdviewer_week_review", "Le point de la semaine",
                  "Ce qui est entré dans le coffre sur une période : les documents arrivés et, si l'analyse du coffre a été faite, les noms nouveaux et ceux qui reviennent plus souvent que sur la période précédente de même durée. Rien n'est calculé par une IA.",
                  proprietes: ["period": .texte("7d (par défaut), 30d, ou since_last_visit : depuis la dernière fois que l'utilisateur a regardé le point de la semaine dans md Viewer."),
                               "limit": .entier("Nombre de documents au plus.", defaut: 50)]),
        MCP.Outil("mdviewer_vault_stats", "Les chiffres du coffre",
                  "Les documents par mois et par dossier, les entités les plus citées et les documents annotés.",
                  proprietes: ["since": .texte("Ne compter que les documents modifiés depuis cette date, AAAA-MM-JJ.")]),
        MCP.Outil("mdviewer_analysis_status", "L'état de l'analyse du coffre",
                  "L'état de l'analyse du coffre (jamais, en_cours, à_jour, en_retard, en_erreur) : ses dates, sa durée, les documents analysés, en attente et retirés, si un assistant peut la lancer ; la liste paginée des documents en attente avec leur raison (nouveau, modifié, version, retiré) ; le suivi d'une analyse lancée par mdviewer_run_analysis.",
                  proprietes: ["include_pending": .booleen("Rendre la liste des documents en attente (oui par défaut)."),
                               "limit": .entier("Nombre de documents en attente par page.", defaut: 50),
                               "cursor": .texte("La suite d'une page précédente (`next_cursor`)."),
                               "job_id": .texte("Suivre l'analyse lancée par mdviewer_run_analysis.")]),
        MCP.Outil("mdviewer_run_analysis", "Lancer l'analyse du coffre",
                  "Lance l'analyse du coffre sur l'appareil, si md Viewer l'autorise (can_trigger dans le bloc analysis). Une seule à la fois : un second appel rend la même. N'écrit que l'index de l'analyse, jamais un document. scope: pending (les documents en attente, par défaut), all (tout le coffre, une fois par heure), path ou folder.",
                  proprietes: ["scope": .texte("pending (par défaut), all, path ou folder."),
                               "path": .texte("Avec scope: path, le chemin du document depuis la racine du coffre."),
                               "folder": .texte("Avec scope: folder, un dossier depuis la racine du coffre."),
                               "wait_seconds": .entier("Attendre la fin jusqu'à ce délai, de 0 à 60 secondes, avant de répondre.", defaut: 0)],
                  ecrit: true),
        MCP.Outil("mdviewer_create_document", "Ajouter un document au coffre",
                  "Ajoute un NOUVEAU document Markdown au coffre, à la demande de l'utilisateur, si md Viewer l'autorise (can_create_documents dans mdviewer_vault_info). Il est rangé comme « Nouveau document » dans md Viewer : coffre md viewer/AAAA/MM/<title>.md. Un document existant n'est jamais modifié ni remplacé : un nom déjà pris devient « <title> 2.md ». Rend le `path` et l'`uri` du document créé. En-tête YAML conseillé : `titre` et `date` (AAAA-MM-JJ). Un SVG en clair : racine width=\"100%\" sans height. Avec `template: true`, le document est un MODÈLE : il va dans coffre md viewer/<Modèles>/<title>.md (le nom du dossier suit la langue de l'app) et md Viewer le propose ensuite dans « Nouveau document », sous « Mes modèles » ; `{{title}}`, `{{date}}` et `{{time}}` y sont remplacés à la création de chaque document, et le `titre` et la `date` de l'en-tête prennent ceux du nouveau document.",
                  proprietes: ["title": .texte("Le titre, qui donne le nom du fichier (sans « .md »)."),
                               "content": .texte("Le document entier, en Markdown (5 Mo au plus)."),
                               "template": .booleen("Enregistrer comme modèle, dans le dossier « Modèles » du coffre (non par défaut).")],
                  requis: ["title", "content"], ecrit: true, idempotent: false),
        MCP.Outil("mdviewer_update_document", "Modifier un document du coffre",
                  "Modifie un document du coffre, à la demande de l'utilisateur, si md Viewer l'autorise (can_edit_documents dans mdviewer_vault_info). À préférer : `old_text` et `new_text` — un passage exact, présent une seule fois dans le document, remplacé par `new_text` (vide : le passage est retiré). Sinon `content`, le document ENTIER, en-tête YAML compris, avec l'`etag` rendu par mdviewer_get_document : refusé si le document a changé depuis, ou si des images intégrées disparaîtraient (mdviewer_get_document les montre en « [image nom : texte] » : ne jamais les réécrire ainsi). Le texte d'avant est gardé dans l'historique des versions de md Viewer ; les annotations de l'utilisateur restent ; la modification s'inscrit dans les révisions du document, avec `reason`. Rend le nouvel `etag`.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre."),
                               "old_text": .texte("Le passage à remplacer, exact (présent une seule fois)."),
                               "new_text": .texte("Ce qui le remplace (vide : le retirer)."),
                               "content": .texte("Ou le document entier, en-tête YAML compris (5 Mo au plus)."),
                               "etag": .texte("L'`etag` rendu par mdviewer_get_document : obligatoire avec `content`, facultatif avec `old_text`."),
                               "reason": .texte(raisonDescription)],
                  requis: ["path"], ecrit: true, idempotent: false),
        MCP.Outil("mdviewer_delete_document", "Mettre un document à la Corbeille",
                  "Met un document du coffre à la Corbeille du Mac, seulement quand l'utilisateur le demande et si md Viewer l'autorise (can_edit_documents dans mdviewer_vault_info). L'utilisateur peut le remettre depuis la Corbeille ; rien n'est effacé pour de bon. Avec `etag`, refusé si le document a changé depuis sa lecture.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre."),
                               "etag": .texte("Facultatif : l'`etag` rendu par mdviewer_get_document.")],
                  requis: ["path"], ecrit: true, idempotent: false),
        MCP.Outil("mdviewer_get_entity", "Fiche d'une entité",
                  "Une entité : son genre, sa description, son identifiant Wikidata, sa première et sa dernière apparition, ses documents et les noms qui l'accompagnent le plus souvent.",
                  proprietes: ["name": .texte("Le nom de l'entité."),
                               "qid": .texte("Ou son identifiant Wikidata (Q…).")]),

    ] + outilsInsertion + outilsLiens + outilsEditeur + outilsEditionFine + outilsDiapositives + outilsFichiers + outilsImages + outilsGraphiques + outilsNotes + outilsPensees

    /// Exécute un outil ; rend le résultat MCP et le document lu (pour le journal).
    static func executer(_ nom: String, _ a: [String: MCP.Valeur]) async -> (Data, String?) {
        let vault = VaultStore.partage
        // 1.7 : une pensée ne se modifie, ne se déplace ni ne part à la Corbeille par MCP — même
        // celle qu'un assistant a écrite (Patrick, 15/12/2026 : « Lire et créer »).
        if (ecrivent.contains(nom) && !nomsPensees.contains(nom)) || nom == "mdviewer_open_document",
           let chemin = a["path"]?.texteOuNil ?? a["destination"]?.texteOuNil,
           FichiersPensees.estPensee(chemin.precomposedStringWithCanonicalMapping, noms: PenseesStore.partage.noms) {
            return (MCP.erreurOutil("« \(chemin) » est une pensée : elle appartient à l'utilisateur et ne se modifie, ne se déplace ni ne se supprime par MCP. mdviewer_create_thought en note une nouvelle."), nil)
        }
        switch nom {
        case "mdviewer_vault_info": return (await vaultInfo(vault), nil)
        case "mdviewer_analysis_status": return (await statutAnalyse(vault, a), nil)
        case "mdviewer_run_analysis": return (await lancerAnalyse(vault, a), nil)
        case "mdviewer_list_documents": return (await listerDocuments(vault, a), nil)
        case "mdviewer_search": return (await chercher(vault, a), nil)
        case "mdviewer_get_links": return (await liens(vault, a), nil)
        case "mdviewer_timeline": return (await frise(vault, a), nil)
        case "mdviewer_list_followed": return (await nomsSuivis(vault, a), nil)
        case "mdviewer_get_changes":
            let chemin = a["path"]?.texteOuNil ?? ""
            let d = await changements(vault, a)
            return (d, resoudre(vault, chemin) != nil ? chemin : nil)
        // Le journal ne note que les documents vraiment lus : pas une demande refusée.
        case "mdviewer_get_outline":
            let chemin = a["path"]?.texteOuNil ?? ""
            let d = await plan(vault, chemin)
            return (d, resoudre(vault, chemin) != nil ? chemin : nil)
        case "mdviewer_get_stats":
            let chemin = a["path"]?.texteOuNil ?? ""
            let d = await statistiquesDocument(vault, chemin)
            return (d, resoudre(vault, chemin) != nil ? chemin : nil)
        case "mdviewer_get_document":
            let chemin = a["path"]?.texteOuNil ?? ""
            let d = await document(vault, a)
            return (d, resoudre(vault, chemin) != nil ? chemin : nil)
        case "mdviewer_get_slides":
            let chemin = a["path"]?.texteOuNil ?? ""
            let d = await diapositives(vault, a)
            return (d, resoudre(vault, chemin) != nil ? chemin : nil)
        case "mdviewer_list_places": return (await lieux(vault, a), nil)
        case "mdviewer_week_review": return (await pointSemaine(vault, a), nil)
        case "mdviewer_vault_stats": return (await statistiques(vault, a), nil)
        case "mdviewer_list_entities": return (await listerEntites(vault, a), nil)
        case "mdviewer_get_entity": return (await entite(a), nil)
        // Le journal garde le document créé, comme un document lu.
        case "mdviewer_create_document": return await creerDocument(vault, a)
        case "mdviewer_update_document": return await modifierDocument(vault, a)
        case "mdviewer_delete_document": return await supprimerDocument(vault, a)
        case "mdviewer_insert_markdown": return await insererMarkdown(vault, a)
        case "mdviewer_insert_mermaid": return await insererMermaid(vault, a)
        case "mdviewer_read_link": return (await lireLien(a), nil)
        case "mdviewer_insert_link": return await insererLien(vault, a)
        case "mdviewer_remove_link": return await retirerLienDuDocument(vault, a)
        case "mdviewer_editor_state": return (etatEditeur(), nil)
        case "mdviewer_open_document": return await ouvrirDansEditeur(vault, a)
        case "mdviewer_editor_read": return (lireEditeur(a), nil)
        case "mdviewer_editor_replace": return await remplacerDansEditeur(vault, a, retirer: false)
        case "mdviewer_editor_delete": return await remplacerDansEditeur(vault, a, retirer: true)
        case "mdviewer_editor_insert": return await insererDansEditeur(vault, a)
        case "mdviewer_editor_undo": return await annulerAssistant(vault, a)
        case let n where nomsDiapositives.contains(n): return await ecrireDiapositive(n, vault, a)
        case "mdviewer_present": return await presenter(vault, a)
        case "mdviewer_move_document": return await deplacerDocument(vault, a)
        case "mdviewer_insert_image": return await insererImage(vault, a)
        case "mdviewer_replace_image": return await remplacerOuRetirerImage(vault, a, retirer: false)
        case "mdviewer_remove_image": return await remplacerOuRetirerImage(vault, a, retirer: true)
        case "mdviewer_get_image":
            let chemin = a["path"]?.texteOuNil ?? ""
            let d = await lireImage(vault, a)
            return (d, resoudre(vault, chemin) != nil ? chemin : nil)
        case "mdviewer_insert_chart": return await insererGraphique(vault, a)
        case "mdviewer_list_notes":
            let chemin = a["path"]?.texteOuNil
            let d = await listerNotes(vault, a)
            return (d, chemin.flatMap { resoudre(vault, $0) != nil ? $0 : nil })
        case "mdviewer_resolve_note": return await resoudreNote(vault, a)
        // 1.7 : les Pensées — lire et créer, jamais modifier.
        case "mdviewer_list_thoughts": return (await listerPensees(vault, a), nil)
        case "mdviewer_get_thought": return await lirePensee(vault, a)
        case "mdviewer_create_thought": return await creerPensee(vault, a)
        case "mdviewer_list_tasks": return (await listerTaches(vault, a), nil)
        case "mdviewer_complete_task": return await cloreTache(vault, a)
        case "mdviewer_list_annotations":
            // Un seul document demandé, et trouvé : il entre au journal.
            let chemin = a["path"]?.texteOuNil
            let d = await listerAnnotations(vault, a)
            return (d, chemin.flatMap { resoudre(vault, $0) != nil ? $0 : nil })
        default: return (MCP.erreurOutil("Outil inconnu : \(nom)"), nil)
        }
    }

    // MARK: - Le coffre

    private static func vaultInfo(_ vault: VaultStore) async -> Data {
        var r: [String: Any] = [
            "name": vault.folderName ?? "",
            "documents": vault.reports.filter { !ProtectionAssistants.exclu($0) }.count,
            "in_icloud": vault.dansICloud,
            "network_share": vault.reseau,
            "unreachable": vault.injoignable,
            "truncated": vault.tronque,
            "read_only": !ajoutAutorise && !modificationAutorisee,
            // 1.7 : un assistant peut-il ajouter un document (mdviewer_create_document), le modifier
            // ou le mettre à la Corbeille (mdviewer_update_document, mdviewer_delete_document).
            "can_create_documents": ajoutAutorise && vault.hasFolder,
            "can_edit_documents": modificationAutorisee && vault.hasFolder,
            // 1.7 : le propriétaire a mis le coffre en lecture seule, sur le Mac.
            "vault_read_only": lectureSeule,
            // Pour reconnaître un client qui garde une ancienne liste d'outils (recette MCP du
            // 1/12/2026 : 12 outils vus, ceux du build 194, pour 19 servis).
            "app_version": ServeurMCPCoffre.versionApp,
            "tools_available": catalogue.count,
        ]
        if vault.folderName == nil { r["note"] = "Aucun coffre n'est choisi dans md Viewer." }
        let recherche: String
        switch RechercheCoffre.partage.etat {
        case .inactif: recherche = "pas encore lue (elle se lit au premier mdviewer_search)"
        case .lecture(let fait, let total): recherche = "en lecture : \(fait) / \(total)"
        case .pret: recherche = "prête"
        }
        r["search_index"] = recherche
        // 1.6 : l'état de l'analyse, à la place de « entities_note » ; et ce que le serveur écrit.
        r["analysis"] = await blocAnalyse(vault)
        r["writes"] = ["index d'analyse"] + (ajoutAutorise ? ["nouveaux documents"] : [])
            + (modificationAutorisee ? ["documents modifiés (version d'avant gardée)", "documents mis à la Corbeille"] : [])
        // Ce qui est exclu se dit ; ce qui est masqué, jamais (seulement qu'un masquage s'applique).
        // Toujours dit, même vide : un assistant sait qu'aucun dossier n'est exclu.
        let exclus = ProtectionAssistants.dossiersExclus
        r["protection"] = ["excluded_folders": exclus,
                           "excluded_documents": vault.reports.filter { ProtectionAssistants.exclu($0) }.count,
                           "masking": ProtectionAssistants.masquageActif] as [String: Any]
        return MCP.contenu(r)
    }

    // MARK: - Ajouter un document (1.7)

    /// L'interrupteur « Autoriser un assistant à ajouter des documents », coupé par défaut.
    static let cleAjoutDocuments = "okia.mcp.ajoutDocuments"
    static var ajoutAutorise: Bool { UserDefaults.standard.bool(forKey: cleAjoutDocuments) && !lectureSeule }

    /// 1.7 (Patrick, 9/12/2026) : « coffre en lecture seule », dans les réglages du Mac serveur.
    /// Allumé, ni un assistant ni un appareil relié n'écrit dans le coffre : ni document créé,
    /// modifié, renommé ou mis à la Corbeille, ni modèle, ni annotation, ni balise d'entités. Sur
    /// le Mac lui-même, on écrit comme d'habitude.
    static let cleLectureSeule = "okia.coffre.lectureSeule"
    /// Les outils des assistants qui écrivent dans le coffre (le journal des opérations les garde).
    static let ecrivent: Set<String> = Set(["mdviewer_create_document", "mdviewer_update_document", "mdviewer_delete_document",
                                        "mdviewer_insert_markdown", "mdviewer_insert_mermaid"]).union(nomsEditionFine).union(nomsDiapositives).union(["mdviewer_move_document", "mdviewer_insert_image", "mdviewer_replace_image",
                                        "mdviewer_remove_image", "mdviewer_insert_chart"]).union(nomsNotes).union(nomsLiens).union(nomsPensees)
    /// Sur un Mac client (l'Atelier seul), la lecture seule est celle du Mac qui garde le coffre.
    static var lectureSeule: Bool {
        ModeCoffre.courant == .client ? UserDefaults.standard.bool(forKey: ClientMac.cleMacLectureSeule)
                                      : UserDefaults.standard.bool(forKey: cleLectureSeule)
    }
    static let refusLectureSeule = "Le coffre est en lecture seule : son propriétaire l'a réglé ainsi dans md Viewer, sur le Mac (Réglages › Base locale du coffre › « Coffre en lecture seule »). Rien n'a été écrit."

    /// 5 Mo : un document illustré, pas un dépôt de fichiers.
    static let tailleMaxAjout = 5_000_000

    private static func creerDocument(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> (Data, String?) {
        guard ajoutAutorise else {
            if lectureSeule { return (MCP.erreurOutil(refusLectureSeule), nil) }
            return (MCP.erreurOutil("md Viewer n'autorise pas un assistant à ajouter des documents. L'utilisateur l'active dans md Viewer : Réglages › Assistants (MCP) › « Autoriser un assistant à ajouter des documents »."), nil)
        }
        guard vault.hasFolder else { return (MCP.erreurOutil("Aucun coffre n'est choisi dans md Viewer."), nil) }
        // Un titre d'une ligne, sans point au début (un fichier caché) : il devient le nom du fichier.
        // Ni dossier ni chemin : les barres obliques deviennent des espaces.
        var titre = (a["title"]?.texteOuNil ?? "")
            .components(separatedBy: .newlines).joined(separator: " ")
            .replacingOccurrences(of: "/", with: " ").replacingOccurrences(of: "\\", with: " ")
            .split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        while let p = titre.first, p == "." || p == " " { titre.removeFirst() }
        titre = String(titre.prefix(120)).trimmingCharacters(in: .whitespaces)
        if titre.lowercased().hasSuffix(".md") { titre = String(titre.dropLast(3)).trimmingCharacters(in: .whitespaces) }
        guard !titre.isEmpty else { return (MCP.erreurOutil("Paramètre « title » manquant."), nil) }
        let contenu = a["content"]?.texteOuNil ?? ""
        guard !contenu.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return (MCP.erreurOutil("Paramètre « content » manquant."), nil)
        }
        guard contenu.utf8.count <= tailleMaxAjout else {
            return (MCP.erreurOutil("Le document dépasse 5 Mo : il n'a pas été ajouté."), nil)
        }
        let texte = contenu.hasSuffix("\n") ? contenu : contenu + "\n"
        // 1.7 : un modèle, élaboré par l'assistant (Patrick, 13/12/2026 : « on pourra demander à une
        // session Claude d'élaborer le modèle ») — rangé comme « Enregistrer comme modèle ».
        let modele = a["template"]?.booleenOuNil == true || a["template"]?.texteOuNil == "true"
        let dossierModeles = tr("Modèles")
        let r = await Task.detached(priority: .userInitiated) { () -> Result<String, Error> in
            Result {
                let u = modele
                    ? try EditionDocument.enregistrerCommeModele(texte: texte, nom: titre, dossierModeles: dossierModeles)
                    : try EditionDocument.creerDansCoffre(titre: titre, texte: texte)
                guard let racine = RangementDocuments.racineCoffre() else { throw RangementDocuments.ErreurCoffre.aucun }
                let base = racine.standardizedFileURL.resolvingSymlinksInPath().path
                let chemin = u.standardizedFileURL.resolvingSymlinksInPath().path
                guard chemin.hasPrefix(base + "/") else { throw RangementDocuments.ErreurCoffre.injoignable }
                return String(chemin.dropFirst(base.count + 1))
            }
        }.value
        switch r {
        case .failure(let e): return (MCP.erreurOutil(e.localizedDescription), nil)
        case .success(let chemin):
            // Hors du fil de l'écran : `refresh()` relit tout le dossier du coffre sur le fil
            // principal (9/12/2026, md Viewer de l'iMac gelé après un ajout par MCP).
            relireLeCoffre(vault)
            return (MCP.contenu([
                "created": true,
                "template": modele,
                "path": chemin,
                "title": titre,
                "uri": uri(chemin),
                "bytes": texte.utf8.count,
                "note": "Ajouté au coffre. Il apparaît dans md Viewer dans quelques secondes ; un document existant n'a pas été touché.",
            ]), chemin)
        }
    }

    // MARK: - Modifier et supprimer (1.7)

    /// L'interrupteur « Autoriser un assistant à modifier et supprimer des documents », coupé par défaut.
    static let cleModificationDocuments = "okia.mcp.modificationDocuments"
    /// 1.7 (1 sexies) — « Montrer, puis appliquer » : une écriture dans un document ouvert dans
    /// l'éditeur attend que l'utilisateur l'accepte.
    static let cleMontrerAvant = "okia.mcp.montrerAvant"
    static var montrerAvant: Bool { UserDefaults.standard.bool(forKey: cleMontrerAvant) }

    /// Sur un Mac client (l'Atelier seul), c'est le Mac qui garde le coffre qui le permet ou non :
    /// son réglage arrive à chaque synchronisation (`ClientMac.cleAssistantsEcrivent`).
    static var modificationAutorisee: Bool {
        let permis = ModeCoffre.courant == .client ? UserDefaults.standard.bool(forKey: ClientMac.cleAssistantsEcrivent)
                                                   : UserDefaults.standard.bool(forKey: cleModificationDocuments)
        return permis && !lectureSeule
    }

    static let refusModification = "md Viewer n'autorise pas un assistant à modifier ni supprimer des documents. L'utilisateur l'active dans md Viewer : Réglages › Assistants (MCP) › « Autoriser un assistant à modifier et supprimer des documents »."

    /// 1.7 : le paramètre `reason` des outils d'écriture.
    static let raisonDescription = "Facultatif : pourquoi, en une phrase, dans la langue de l'utilisateur (« ajout des tests du build 281 »). md Viewer la montre dans les révisions du document."

    /// Un refus de l'écriture, rendu tel quel à l'assistant.
    struct Refus: Error { let message: String }

    /// Les images intégrées d'un texte (`data:image/…`) : un remplacement entier ne doit pas les perdre.
    nonisolated static func imagesIntegrees(_ t: String) -> Int {
        t.components(separatedBy: "data:image/").count - 1
    }

    private static func modifierDocument(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> (Data, String?) {
        guard modificationAutorisee else { return (MCP.erreurOutil(lectureSeule ? refusLectureSeule : refusModification), nil) }
        let brut = a["path"]?.texteOuNil ?? ""
        guard let r = resoudre(vault, brut), r.downloaded, let racine = await vault.racineHorsFil() else {
            return (introuvable(vault, brut), nil)
        }
        let c = chemin(r)
        let contenu = a["content"]?.texteOuNil
        let ancien = a["old_text"]?.texteOuNil
        let nouveau = a["new_text"]?.texteOuNil
        let etag = a["etag"]?.texteOuNil.flatMap { $0.isEmpty ? nil : $0 }
        if contenu != nil && ancien != nil {
            return (MCP.erreurOutil("Donner soit `old_text` et `new_text`, soit `content`, pas les deux."), nil)
        }
        if let ancien {
            guard !ancien.isEmpty else { return (MCP.erreurOutil("`old_text` est vide."), nil) }
            guard nouveau != nil else { return (MCP.erreurOutil("`new_text` manquant (vide pour retirer le passage)."), nil) }
        } else if let contenu {
            guard etag != nil else {
                return (MCP.erreurOutil("Avec `content`, l'`etag` rendu par mdviewer_get_document est obligatoire : il garantit que le document n'a pas changé depuis sa lecture."), nil)
            }
            guard !contenu.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return (MCP.erreurOutil("`content` est vide. Pour retirer un document : mdviewer_delete_document."), nil)
            }
            guard contenu.utf8.count <= tailleMaxAjout else { return (MCP.erreurOutil("Le document dépasse 5 Mo : il n'a pas été modifié."), nil) }
            // Masqué (courriels, téléphones…), le texte lu n'est pas celui du fichier : le réécrire
            // entier remplacerait les vraies valeurs par les masques.
            guard !ProtectionAssistants.masquageActif else {
                return (MCP.erreurOutil("Le masquage des données est actif dans md Viewer : un remplacement entier écrirait les masques à la place des vraies valeurs. Utiliser `old_text` et `new_text`."), nil)
            }
        } else {
            return (MCP.erreurOutil("Rien à modifier : donner `old_text` et `new_text`, ou `content` avec `etag`."), nil)
        }
        let revision = RevisionsDocument.Nouvelle(qui: .assistant, nom: AuteurEcriture.nom, geste: ancien != nil ? .retouche : .remplacement,
                                                  raison: a["reason"]?.texteOuNil, passages: true)
        let r2 = await ecrireDocument(racine: racine, chemin: c, etag: etag, revision: revision) { actuel in
            if let ancien, let nouveau {
                let n = actuel.components(separatedBy: ancien).count - 1
                guard n == 1 else {
                    return .failure(Refus(message: n == 0
                        ? "`old_text` ne se trouve pas dans le document (il doit être exact, retours à la ligne compris) : rien n'a été écrit."
                        : "`old_text` se trouve \(n) fois dans le document : l'allonger pour qu'il soit unique. Rien n'a été écrit."))
                }
                return .success(actuel.replacingOccurrences(of: ancien, with: nouveau))
            }
            var texte = contenu ?? actuel
            if !texte.hasSuffix("\n") { texte += "\n" }
            if imagesIntegrees(texte) < imagesIntegrees(actuel) {
                return .failure(Refus(message: "Ce remplacement effacerait des images intégrées au document : rien n'a été écrit. Modifier le texte avec `old_text` et `new_text`."))
            }
            return .success(texte)
        }
        switch r2 {
        case .failure(let e): return (MCP.erreurOutil(e.message), nil)
        case .success(var res):
            relireLeCoffre(vault)
            res["uri"] = uri(c)
            if res["changed"] as? Bool == true {
                res["note"] = "Modifié. Le texte d'avant est dans l'historique des versions de md Viewer ; les annotations de l'utilisateur sont gardées."
            }
            return (MCP.contenu(res), c)
        }
    }

    /// 1.7 — Écrire un document du coffre, coordonné avec le système : `transformer` reçoit le texte
    /// actuel (sans le bloc des annotations) et rend le nouveau, ou un refus. Avec `etag`, refusé si
    /// le document a changé depuis sa lecture. Le texte d'avant va dans l'historique des versions,
    /// les annotations de l'utilisateur restent. Rend `path`, `changed`, `etag`, `chars`.
    /// La transformation, refusée si elle effaçait une donnée masquée.
    nonisolated static func gardeMasques(_ t: @escaping @Sendable (String) -> Result<String, Refus>) -> @Sendable (String) -> Result<String, Refus> {
        { (actuel: String) -> Result<String, Refus> in
            switch t(actuel) {
            case .failure(let e): return .failure(e)
            case .success(let nouveau):
                if ProtectionAssistants.perdrait(avant: actuel, apres: nouveau) {
                    return .failure(Refus(message: ProtectionAssistants.refusPerte))
                }
                return .success(nouveau)
            }
        }
    }

    static func ecrireDocument(racine: URL, chemin c: String, etag: String?, revision: RevisionsDocument.Nouvelle,
                                       annulable: Bool = true, proposer: Bool = true,
                                       transformer: @escaping @Sendable (String) -> Result<String, Refus>) async -> Result<[String: Any], Refus> {
        // 1.7 — aucune écriture d'assistant n'efface une donnée masquée (`ProtectionAssistants`) ;
        // sauf l'annulation (non annulable), qui rend un texte d'avant.
        let transformer = annulable ? gardeMasques(transformer) : transformer
        let auteur = AuteurEcriture.nom
        // 1.7 (Atelier) — le document est ouvert dans l'éditeur : ce qui vient d'y être tapé
        // s'enregistre d'abord (l'`etag` de l'assistant le voit), puis l'éditeur reprend le texte
        // écrit, en direct, le passage touché en vue.
        let ouverte = SessionEdition.ouverte(pour: racine.appendingPathComponent(c))
        if let ouverte { await ouverte.enregistrer() }

        // 1.7 (1 sexies) — « Montrer, puis appliquer » : l'éditeur montre la modification, et
        // rien ne s'écrit avant que l'utilisateur l'accepte.
        if proposer, annulable, montrerAvant, let ouverte {
            if ouverte.proposition != nil {
                return .failure(Refus(message: "Une autre proposition attend déjà la décision de l'utilisateur dans l'éditeur : rien n'a été écrit. Réessayer quand il aura choisi (mdviewer_editor_state, `proposal`)."))
            }
            let lu = await Task.detached(priority: .userInitiated) { () -> Result<(String, String), Refus> in
                let acces = racine.startAccessingSecurityScopedResource()
                defer { if acces { racine.stopAccessingSecurityScopedResource() } }
                guard let octets = try? Data(contentsOf: racine.appendingPathComponent(c)) else {
                    return .failure(Refus(message: "Le document n'a pas pu être lu."))
                }
                let actuel = AnnotationsIntegrees.sans(MarkdownLoader.decode(octets))
                if let etag, HistoriqueEdition.empreinte(actuel) != etag {
                    return .failure(Refus(message: "Le document a changé depuis sa lecture (etag différent) : rien n'a été écrit. Le relire avec mdviewer_get_document."))
                }
                return transformer(actuel).map { (actuel, $0) }
            }.value
            switch lu {
            case .failure(let e): return .failure(e)
            case .success(let (actuel, propose)) where actuel != propose:
                let (retire, ajoute) = EcrituresAssistants.passages(avant: actuel, apres: propose)
                let p = SessionEdition.PropositionAssistant(auteur: auteur, raison: revision.raison, retire: retire, ajoute: ajoute)
                let etagLu = HistoriqueEdition.empreinte(actuel)
                let appliquer: () async -> Result<[String: Any], Refus> = {
                    await ecrireDocument(racine: racine, chemin: c, etag: etagLu, revision: revision, annulable: annulable,
                                         proposer: false, transformer: transformer)
                }
                switch await ouverte.proposer(p, delai: .seconds(50), appliquer: { if case .success = await appliquer() { return true } else { return false } }) {
                case .acceptee:
                    var r = await appliquer()
                    if case .success(var d) = r { d["user_decision"] = "accepted"; r = .success(d) }
                    return r
                case .refusee:
                    return .failure(Refus(message: "L'utilisateur a refusé cette modification dans l'éditeur : rien n'a été écrit. Lui demander ce qu'il souhaite plutôt que de réessayer la même."))
                case .enAttente:
                    return .failure(Refus(message: "Pas encore écrit : md Viewer montre chaque modification avant de l'appliquer, et l'utilisateur n'a pas encore choisi. La proposition reste affichée dans l'éditeur ; s'il l'accepte, elle s'écrira d'elle-même. NE PAS la renvoyer. mdviewer_editor_state dira sa décision (`last_decision` : accepted ou refused)."))
                }
            case .success:
                break
            }
        }
        let ecrit = await Task.detached(priority: .userInitiated) { () -> (Result<[String: Any], Refus>, (String, Int, String)?) in
            var texteEcrit: (String, Int, String)?
            let r = ecrireSurDisque(racine: racine, chemin: c, etag: etag, revision: revision, auteur: auteur,
                                    transformer: transformer) { avant, texte, numero in
                texteEcrit = (texte, numero, avant)
                // 1.7 : de quoi annuler l'écriture (`mdviewer_editor_undo`), sauf une annulation.
                if annulable {
                    EcrituresAssistants.noter(cle: racine.appendingPathComponent(c).cheminSansDisque, auteur: auteur,
                                              avant: avant, apres: texte)
                }
            }
            return (r, texteEcrit)
        }.value
        // Deux assistants presque ensemble : les fichiers s'écrivent dans l'ordre (coordination),
        // mais leurs retours peuvent revenir dans le désordre ; le numéro d'ordre écarte le plus ancien.
        if let ouverte, let (texte, numero, _) = ecrit.1 {
            ouverte.reprendreEcritureAssistant(texte, numero: numero, auteur: auteur)
        } else if ecrit.1 != nil {
            // 1.7 : le lecteur qui montre ce document le relit ; la retouche paraît sans le rouvrir.
            NotificationCenter.default.post(name: .okiaDocumentEcrit, object: nil,
                                            userInfo: ["chemin": racine.appendingPathComponent(c).cheminComparable])
        }
        // 1.7 — l'Atelier d'un Mac client : il a écrit la copie en cache du document ; le texte part
        // au Mac qui garde le coffre, qui l'inscrit dans ses révisions au nom de l'assistant.
        let fichier = racine.appendingPathComponent(c)
        if atelierSeul, let (texte, _, avant) = ecrit.1, ClientMac.idDuCache(fichier) != nil {
            ClientMac.partage.envoyerTexte(fichier: fichier, avant: avant, texte: texte, assistant: auteur, raison: revision.raison,
                                           annulationAssistant: revision.geste == .annulation)
        }
        return ecrit.0
    }

    nonisolated private static func ecrireSurDisque(racine: URL, chemin c: String, etag: String?, revision: RevisionsDocument.Nouvelle,
                                                    auteur: String?, transformer: (String) -> Result<String, Refus>,
                                                    ecrit: (String, String, Int) -> Void) -> Result<[String: Any], Refus> {
        do {
            let acces = racine.startAccessingSecurityScopedResource()
            defer { if acces { racine.stopAccessingSecurityScopedResource() } }
            let url = racine.appendingPathComponent(c)
            var resultat: Result<[String: Any], Refus> = .failure(Refus(message: "Le document n'a pas pu être écrit."))
            var erreur: NSError?
            NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &erreur) { cible in
                guard let octets = try? Data(contentsOf: cible) else {
                    resultat = .failure(Refus(message: "Le document n'a pas pu être lu.")); return
                }
                let actuel = AnnotationsIntegrees.sans(MarkdownLoader.decode(octets))
                if let etag, HistoriqueEdition.empreinte(actuel) != etag {
                    resultat = .failure(Refus(message: "Le document a changé depuis sa lecture (etag différent) : rien n'a été écrit. Le relire avec mdviewer_get_document.")); return
                }
                let texte: String
                switch transformer(actuel) {
                case .failure(let r): resultat = .failure(r); return
                case .success(let t): texte = t
                }
                guard texte != actuel else {
                    resultat = .success(["path": c, "changed": false, "etag": HistoriqueEdition.empreinte(actuel)]); return
                }
                // Le texte d'avant, dans l'historique des versions : l'utilisateur y revient.
                HistoriqueEdition.garder(actuel, pour: url, sorte: .assistant, auteur: auteur)
                // 1.7 : la modification s'inscrit dans les révisions du document.
                let complet = AnnotationsIntegrees.reporter(texte, depuis: cible, revision: revision)
                do { try complet.write(to: cible, atomically: true, encoding: .utf8) } catch {
                    resultat = .failure(Refus(message: "Le document n'a pas pu être écrit : \(error.localizedDescription)")); return
                }
                // Le texte tel qu'il se relira : les blocs cachés avalent les blancs qui les précèdent
                // (« …\n\n\n » finit en « …\n »). Noter `texte` tel quel rendait l'annulation
                // impossible (« le passage a changé depuis ») et l'`etag` rendu périmé, dès que le
                // texte ne finissait pas par un seul saut de ligne (tests MCP du 10/12/2026).
                let relu = complet == texte ? texte : AnnotationsIntegrees.sans(complet)
                // Numéroté pendant que le fichier est tenu : l'ordre des numéros est celui des écritures.
                ecrit(actuel, relu, OrdreEcritures.suivant())
                resultat = .success(["path": c, "changed": true, "etag": HistoriqueEdition.empreinte(relu),
                                     "chars": relu.count])
            }
            if let erreur { return .failure(Refus(message: erreur.localizedDescription)) }
            return resultat
        }
    }

    private static func supprimerDocument(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> (Data, String?) {
        guard modificationAutorisee else { return (MCP.erreurOutil(lectureSeule ? refusLectureSeule : refusModification), nil) }
        let brut = a["path"]?.texteOuNil ?? ""
        guard let r = resoudre(vault, brut), let racine = await vault.racineHorsFil() else { return (introuvable(vault, brut), nil) }
        let c = chemin(r)
        let etag = a["etag"]?.texteOuNil.flatMap { $0.isEmpty ? nil : $0 }
        let r2 = await Task.detached(priority: .userInitiated) { () -> Refus? in
            let acces = racine.startAccessingSecurityScopedResource()
            defer { if acces { racine.stopAccessingSecurityScopedResource() } }
            let url = racine.appendingPathComponent(c)
            var refus: Refus?
            var erreur: NSError?
            NSFileCoordinator().coordinate(writingItemAt: url, options: .forDeleting, error: &erreur) { cible in
                if let etag {
                    let actuel = (try? Data(contentsOf: cible)).map { AnnotationsIntegrees.sans(MarkdownLoader.decode($0)) } ?? ""
                    guard HistoriqueEdition.empreinte(actuel) == etag else {
                        refus = Refus(message: "Le document a changé depuis sa lecture (etag différent) : il n'a pas été mis à la Corbeille."); return
                    }
                }
                // La Corbeille, jamais un effacement : sans elle, rien ne se fait.
                #if targetEnvironment(macCatalyst)
                do { try FileManager.default.trashItem(at: cible, resultingItemURL: nil) } catch {
                    refus = Refus(message: "Le document n'a pas pu être mis à la Corbeille (\(error.localizedDescription)) : il est toujours là.")
                }
                #else
                refus = Refus(message: "Seul le Mac met un document à la Corbeille : il est toujours là.")
                #endif
            }
            if let erreur { return Refus(message: erreur.localizedDescription) }
            return refus
        }.value
        if let r2 { return (MCP.erreurOutil(r2.message), nil) }
        relireLeCoffre(vault)
        return (MCP.contenu(["path": c, "trashed": true,
                             "note": "Mis à la Corbeille du Mac : l'utilisateur peut le remettre."]), c)
    }

    /// Après une écriture : la liste du coffre relue en arrière-plan, sans retenir la réponse.
    static func relireLeCoffre(_ vault: VaultStore) {
        Task { await vault.rafraichirEnArrierePlan(forcee: true) }
    }

    static func chemin(_ r: VaultReport) -> String { r.subfolder.isEmpty ? r.name : r.subfolder + "/" + r.name }

    static func jour(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    private static func dateDe(_ s: String?) -> Date? {
        guard let s, !s.isEmpty else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: String(s.prefix(10)))
    }

    static func plier(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    static func dansDossier(_ r: VaultReport, _ dossier: String?) -> Bool {
        guard let d = dossier?.trimmingCharacters(in: CharacterSet(charactersIn: "/ ")), !d.isEmpty else { return true }
        return r.subfolder == d || r.subfolder.hasPrefix(d + "/")
    }

    private static func listerDocuments(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> Data {
        let depuis = dateDe(a["since"]?.texteOuNil)
        let jusqua = dateDe(a["until"]?.texteOuNil).map { $0.addingTimeInterval(86_400) }
        let requete = a["query"]?.texteOuNil.map(plier)
        let limite = min(max(a["limit"]?.entierOuNil ?? 50, 1), 200)
        let debut = max(Int(a["cursor"]?.texteOuNil ?? "") ?? 0, 0)
        let choisis = vault.reports.filter { r in
            !ProtectionAssistants.exclu(r) && dansDossier(r, a["folder"]?.texteOuNil)
                && (depuis.map { r.modified >= $0 } ?? true)
                && (jusqua.map { r.modified < $0 } ?? true)
        }
        // Les titres viennent de l'en-tête de chaque document de la page.
        let racine = await vault.racineHorsFil()
        let candidats = Array(choisis.dropFirst(debut))
        var page: [[String: Any]] = []
        var lus = 0
        for r in candidats {
            lus += 1
            let c = chemin(r)
            let fiche = await Task.detached { () -> CoffreExplique.Fiche in
                var f = CoffreExplique.Fiche(chemin: c, titre: (r.name as NSString).deletingPathExtension,
                                             date: nil, source: nil, etiquettes: [], modifie: 0)
                if r.downloaded, let racine, let texte = lireDebut(racine, c) { CoffreExplique.lireEntete(texte, dans: &f) }
                return f
            }.value
            if let requete, !plier(c + " " + fiche.titre).contains(requete) { continue }
            var d: [String: Any] = ["path": c, "uri": uri(c), "title": fiche.titre, "modified": jour(r.modified)]
            if let date = fiche.date { d["date"] = date }
            if let s = fiche.source { d["source"] = s }
            if !fiche.etiquettes.isEmpty { d["tags"] = fiche.etiquettes }
            if !r.downloaded { d["note"] = "encore dans iCloud, pas téléchargé sur ce Mac" }
            page.append(d)
            if page.count >= limite { break }
        }
        var r: [String: Any] = ["documents": page, "total_matching_dates": choisis.count]
        if debut + lus < choisis.count { r["next_cursor"] = String(debut + lus) }
        return MCP.contenu(r)
    }

    /// Le titre d'un document : son en-tête, sinon son premier titre, sinon son nom.
    static func titre(_ r: VaultReport, racine: URL?) async -> String {
        let c = chemin(r)
        return await Task.detached { () -> String in
            var f = CoffreExplique.Fiche(chemin: c, titre: (r.name as NSString).deletingPathExtension,
                                         date: nil, source: nil, etiquettes: [], modifie: 0)
            if r.downloaded, let racine, let texte = lireDebut(racine, c) {
                // Une pensée : sa première ligne (16/12/2026), pas « 2026-12-15 20.45 2 ».
                if FichiersPensees.estFichierPensee(c) {
                    let t = FichiersPensees.titre(FichiersPensees.analyser(texte).texte)
                    if !t.isEmpty { return t }
                }
                CoffreExplique.lireEntete(texte, dans: &f)
            }
            return f.titre
        }.value
    }

    // MARK: - Les diaporamas

    private static func diapositives(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> Data {
        let brut = a["path"]?.texteOuNil ?? ""
        guard let (r, texte) = await texteDocument(vault, brut) else { return introuvable(vault, brut) }
        let avecTexte = a["include_text"]?.booleenOuNil ?? true
        let limite = min(max(a["limit"]?.entierOuNil ?? 50, 1), 200)
        let debut = max(Int(a["cursor"]?.texteOuNil ?? "") ?? 0, 0)
        let corps = AnnotationsIntegrees.sans(texte)
        guard let liste = await Task.detached(priority: .userInitiated, operation: { DecoupageDiaporama.decouper(corps) }).value else {
            return MCP.erreurOutil("Le découpage du diaporama n'a pas pu se faire.")
        }
        let page = liste.enumerated().dropFirst(debut).prefix(limite).map { (i, d) -> [String: Any] in
            let propre = nettoyer(d.texte, notes: false).trimmingCharacters(in: .whitespacesAndNewlines)
            var x: [String: Any] = ["number": i + 1, "hidden": d.masquee, "estimated_seconds": d.secondes]
            if let t = titres(propre).first?.titre { x["title"] = t }
            if avecTexte { x["text"] = propre }
            if !d.notes.isEmpty { x["speaker_notes"] = nettoyer(d.notes, notes: true) }
            return x
        }
        let montrees = liste.filter { !$0.masquee }
        var res: [String: Any] = ["path": chemin(r), "title": await titre(r, racine: await vault.racineHorsFil()),
                                  "slides": Array(page), "count": liste.count, "hidden": liste.count - montrees.count,
                                  "estimated_seconds_total": montrees.reduce(0) { $0 + $1.secondes },
                                  "has_speaker_notes": liste.contains { !$0.notes.isEmpty }]
        if liste.count <= 1 { res["note"] = "Une seule diapositive : le document n'a pas de ligne `---` qui sépare des diapositives." }
        if debut + page.count < liste.count { res["next_cursor"] = String(debut + page.count) }
        return MCP.contenu(res)
    }

    // MARK: - Les lieux, le point de la semaine, les chiffres

    /// Les documents d'une entité qui sont dans ce coffre, par leur chemin.
    private static func cheminsDansCoffre(_ e: AnalyseCoffre.EntiteCoffre, _ parId: [String: VaultReport]) -> [String] {
        var vus = Set<String>(), liste: [String] = []
        for p in e.presences { if let r = parId[p.document], vus.insert(r.id).inserted { liste.append(chemin(r)) } }
        return liste
    }

    private static func lieux(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> Data {
        let analyse = AnalyseCoffre.partage
        guard !analyse.entites.isEmpty else { return MCP.erreurOutil(await messageSansResultats(vault)) }
        let parId = Dictionary(vault.reports.map { ($0.id, $0) }, uniquingKeysWith: { x, _ in x })
        let requete = a["query"]?.texteOuNil.map(plier)
        let depuis = dateDe(a["since"]?.texteOuNil)
        let limite = min(max(a["limit"]?.entierOuNil ?? 100, 1), 500)
        let debut = max(Int(a["cursor"]?.texteOuNil ?? "") ?? 0, 0)
        // Les dates d'un lieu, d'après les documents de ce coffre seulement : l'analyse compte aussi
        // les documents analysés hors du coffre.
        func dates(_ e: AnalyseCoffre.EntiteCoffre) -> [Date] { e.presences.filter { parId[$0.document] != nil }.map(\.date) }
        let choisis = entitesVisibles().filter { e in
            e.entite.aDesCoordonnees
                && (requete.map { plier(e.entite.nom).contains($0) } ?? true)
                && !dates(e).isEmpty
                && (depuis.map { d in dates(e).contains { $0 >= d } } ?? true)
        }
        // Cinq décimales, le mètre près, écrites telles quelles : JSONSerialization écrit un Double
        // avec ses chiffres parasites (6.1432000000000002).
        func arrondi(_ v: Double?) -> NSDecimalNumber { NSDecimalNumber(string: String(format: "%.5f", v ?? 0)) }
        let page = choisis.dropFirst(debut).prefix(limite).map { e -> [String: Any] in
            let docs = cheminsDansCoffre(e, parId)
            let ici = dates(e)
            var d: [String: Any] = ["name": e.entite.nom, "kind": e.entite.type.rawValue,
                                    "lat": arrondi(e.entite.latitude), "lon": arrondi(e.entite.longitude),
                                    "documents": docs.count, "paths": Array(docs.prefix(20)),
                                    "first": jour(ici.min() ?? e.premiere), "last": jour(ici.max() ?? e.derniere)]
            if let q = e.entite.qid { d["qid"] = q }
            if let desc = e.entite.description { d["description"] = desc }
            return d
        }
        var r: [String: Any] = ["places": Array(page), "total": choisis.count]
        if debut + page.count < choisis.count { r["next_cursor"] = String(debut + page.count) }
        if choisis.isEmpty { r["note"] = "Aucun lieu situé dans ce coffre : l'analyse n'en a pas trouvé, ou ils n'ont pas de coordonnées." }
        await avecEtat(&r, vault)
        return MCP.contenu(r)
    }

    private static func pointSemaine(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> Data {
        let maintenant = Date()
        let periode = a["period"]?.texteOuNil?.lowercased() ?? "7d"
        let depuis: Date
        var note: String?
        // 7d et 30d partent du début du jour qu'affiche `since` : à l'heure près, les documents de
        // ce jour-là manquaient alors que `since` les annonçait (22 contre 26, recette du 29/11).
        let jourDebut = { (jours: Double) in Calendar.current.startOfDay(for: maintenant.addingTimeInterval(-jours * 86_400)) }
        var precis = false
        switch periode {
        case "30d": depuis = jourDebut(30)
        case "since_last_visit":
            if let v = PointSemaine.derniereVisite { depuis = v; precis = true } else {
                depuis = jourDebut(7)
                note = "Le point de la semaine n'a encore jamais été regardé dans md Viewer : les 7 derniers jours."
            }
        default: depuis = jourDebut(7)
        }
        let limite = min(max(a["limit"]?.entierOuNil ?? 50, 1), 200)
        // Les documents arrivés : ceux du coffre, modifiés depuis, même sans analyse.
        let arrives = vault.reports.filter { $0.modified >= depuis && !ProtectionAssistants.exclu($0) }.sorted { $0.modified > $1.modified }
        let racine = await vault.racineHorsFil()
        var documents: [[String: Any]] = []
        for r in arrives.prefix(limite) {
            documents.append(["path": chemin(r), "uri": uri(chemin(r)), "title": await titre(r, racine: racine),
                              "modified": jour(r.modified)])
        }
        // La dernière visite est une heure : elle se donne entière.
        let debut = precis ? ISO8601DateFormatter().string(from: depuis) : jour(depuis)
        var res: [String: Any] = ["since": debut, "period": periode, "documents": documents,
                                  "documents_total": arrives.count]
        let analyse = AnalyseCoffre.partage
        if analyse.entites.isEmpty {
            res["entities_note"] = await messageSansResultats(vault) + " Pas de noms nouveaux ni en hausse."
        } else {
            let point = analyse.pointDeLaSemaine(depuis: depuis, maintenant: maintenant)
            // Seuls les noms qu'un document non exclu cite (1.6, `ProtectionAssistants`).
            let visibles = Set(entitesVisibles().map(\.id))
            res["new_names"] = point.nouvelles.filter { visibles.contains($0.id) }.map { ["name": $0.entite.nom, "kind": $0.entite.type.rawValue, "documents": $0.presences.count] as [String: Any] }
            res["rising_names"] = point.hausses.filter { visibles.contains($0.entite.id) }.map { ["name": $0.entite.entite.nom, "kind": $0.entite.entite.type.rawValue,
                                                        "documents_now": $0.maintenant, "documents_before": $0.avant] as [String: Any] }
        }
        if let note { res["note"] = note }
        await avecEtat(&res, vault)
        return MCP.contenu(res)
    }

    private static func statistiques(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> Data {
        let depuis = dateDe(a["since"]?.texteOuNil)
        let rapports = vault.reports.filter { r in !ProtectionAssistants.exclu(r) && (depuis.map { r.modified >= $0 } ?? true) }
        var parMois: [String: Int] = [:], parDossier: [String: Int] = [:], parGenre: [String: Int] = [:]
        for r in rapports {
            parMois[String(jour(r.modified).prefix(7)), default: 0] += 1
            let dossier = r.subfolder.split(separator: "/").first.map(String.init) ?? ""
            parDossier[dossier.isEmpty ? "(racine)" : dossier, default: 0] += 1
            parGenre[(r.name as NSString).pathExtension.lowercased(), default: 0] += 1
        }
        var res: [String: Any] = [
            "documents": rapports.count,
            "by_month": parMois.sorted { $0.key > $1.key }.map { ["month": $0.key, "documents": $0.value] },
            "by_folder": parDossier.sorted { $0.value > $1.value }.prefix(30).map { ["folder": $0.key, "documents": $0.value] },
            "by_extension": parGenre.sorted { $0.value > $1.value }.map { ["extension": $0.key, "documents": $0.value] },
            "not_downloaded": rapports.filter { !$0.downloaded }.count,
        ]
        let analyse = AnalyseCoffre.partage
        if analyse.entites.isEmpty {
            res["entities_note"] = await messageSansResultats(vault)
        } else {
            let parId = Dictionary(rapports.map { ($0.id, $0) }, uniquingKeysWith: { x, _ in x })
            let comptees = entitesVisibles().compactMap { e -> (AnalyseCoffre.EntiteCoffre, Int)? in
                let n = cheminsDansCoffre(e, parId).count
                return n > 0 ? (e, n) : nil
            }.sorted { $0.1 > $1.1 }
            res["top_entities"] = comptees.prefix(15).map { ["name": $0.0.entite.nom, "kind": $0.0.entite.type.rawValue, "documents": $0.1] as [String: Any] }
            var genres: [String: Int] = [:]
            for (e, _) in comptees { genres[e.entite.type.rawValue, default: 0] += 1 }
            res["entities_by_kind"] = genres
        }
        if let racine = await vault.racineHorsFil() {
            let lignes = await Task.detached(priority: .userInitiated) { AnnotationsDuCoffre.lire(racine: racine, rapports: rapports) }.value
            res["annotated_documents"] = Set(lignes.map(\.chemin)).count
            res["annotations"] = lignes.count
        }
        return MCP.contenu(res)
    }

    // MARK: - Les annotations

    private static func listerAnnotations(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> Data {
        var rapports = vault.reports.filter { dansDossier($0, a["folder"]?.texteOuNil) && !ProtectionAssistants.exclu($0) }
        if let p = a["path"]?.texteOuNil {
            guard let r = resoudre(vault, p) else { return introuvable(vault, p) }
            rapports = rapports.filter { $0 == r }
        }
        guard let racine = await vault.racineHorsFil() else {
            return MCP.contenu(["annotations": [] as [Any], "note": "Aucun coffre n'est choisi dans md Viewer."])
        }
        let toutes = await Task.detached(priority: .userInitiated) {
            AnnotationsDuCoffre.lire(racine: racine, rapports: rapports)
        }.value
        let genre = a["kind"]?.texteOuNil?.lowercased()
        let couleur = a["color"]?.texteOuNil?.lowercased()
        let requete = a["query"]?.texteOuNil.map(plier)
        let depuis = a["since"]?.texteOuNil.map { String($0.prefix(10)) }
        let choisies = toutes.filter { l in
            (genre.map { l.genre == $0 } ?? true)
                && (couleur.map { l.couleur == $0 } ?? true)
                && (requete.map { plier((l.texte ?? "") + " " + (l.presDe ?? "")).contains($0) } ?? true)
                && (depuis.map { String(l.date.prefix(10)) >= $0 } ?? true)
        }
        let limite = min(max(a["limit"]?.entierOuNil ?? 100, 1), 500)
        let debut = min(max(Int(a["cursor"]?.texteOuNil ?? "") ?? 0, 0), choisies.count)
        let page = Array(choisies[debut..<min(debut + limite, choisies.count)])
        // Le titre de chaque document de la page, une fois.
        var titres: [String: String] = [:]
        for c in Set(page.map(\.chemin)) {
            if let r = resoudre(vault, c) { titres[c] = await titre(r, racine: racine) }
        }
        let lignes: [[String: Any]] = page.map { l in
            var d: [String: Any] = ["path": l.chemin, "title": titres[l.chemin] ?? (l.chemin as NSString).lastPathComponent,
                                    "kind": l.genre, "color": l.couleur, "date": l.date, "id": l.id]
            if let t = l.texte { d["text"] = t }
            if let p = l.presDe { d["near_text"] = p }
            if let s = l.sur { d["on"] = s; d["position"] = l.rang ?? 1 }
            // 1.7 : une note pour l'assistant (le détail : mdviewer_list_notes).
            if let n = l.note { d["note_for_assistant"] = n; d["note_status"] = l.etatNote ?? "open" }
            return d
        }
        var r: [String: Any] = ["annotations": lignes, "total": choisies.count]
        if debut + page.count < choisies.count { r["next_cursor"] = String(debut + page.count) }
        if toutes.isEmpty { r["note"] = "Aucune annotation dans ces documents du coffre." }
        return MCP.contenu(r)
    }

    // MARK: - La recherche

    private static func chercher(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> Data {
        guard let requete = a["query"]?.texteOuNil, !requete.trimmingCharacters(in: .whitespaces).isEmpty else {
            return MCP.erreurOutil("Paramètre « query » manquant.")
        }
        let recherche = RechercheCoffre.partage
        // Ce qui a changé depuis la dernière recherche est relu ; le premier passage lit tout le
        // coffre : on l'attend, une minute au plus.
        await recherche.aJour(secondes: 60)
        let limite = min(max(a["limit"]?.entierOuNil ?? 20, 1), 100)
        let dossier = a["folder"]?.texteOuNil
        let parId = Dictionary(vault.reports.map { ("coffre:" + $0.id, $0) }, uniquingKeysWith: { x, _ in x })
        // 1.6 : par le sens, les voisins des mots seulement — jamais Apple Intelligence pour le
        // compte d'un assistant. La base locale choisit les candidats (`BaseCoffre`).
        let sens = a["semantic"]?.booleenOuNil ?? false
        let langues = [Localization.shared.code]
        let termes: [RechercheSens.Terme] = sens
            ? await Task.detached { RechercheSens.termes(requete, languesAussi: langues) }.value : []
        let resultats = sens ? await recherche.chercher(termes: termes, source: .coffre)
                             : await recherche.chercher(requete, source: .coffre)
        var page: [[String: Any]] = []
        let racine = await vault.racineHorsFil()
        for res in resultats {
            guard let r = parId[res.id], dansDossier(r, dossier), !ProtectionAssistants.exclu(r) else { continue }
            page.append(["path": chemin(r), "uri": uri(chemin(r)), "title": await titre(r, racine: racine), "date": jour(res.date),
                         "occurrences": res.occurrences, "excerpt": res.extrait]
                         .merging(sens ? ["matched": res.aChercher] : [:]) { x, _ in x })
            if page.count >= limite { break }
        }
        var r: [String: Any] = ["query": requete, "results": page]
        if sens {
            r["mode"] = "semantic"
            r["expanded_terms"] = Dictionary(termes.filter { !$0.texte.isEmpty }.map { ($0.texte, $0.voisins) },
                                             uniquingKeysWith: { x, _ in x })
        }
        if case .lecture(let fait, let total) = recherche.etat {
            r["note"] = "L'index de recherche est encore en lecture (\(fait) / \(total)) : des documents peuvent manquer."
        }
        if page.isEmpty { r["note"] = (r["note"] as? String) ?? "Aucun document ne contient cette recherche." }
        return MCP.contenu(r)
    }

    // MARK: - La frise (1.6, `FriseCoffre`)

    private static func frise(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> Data {
        let recherche = RechercheCoffre.partage
        await recherche.aJour(secondes: 60)
        let limite = min(max(a["limit"]?.entierOuNil ?? 50, 1), 500)
        let dossier = a["folder"]?.texteOuNil
        let depuis = dateDe(a["since"]?.texteOuNil)
        let jusqua = dateDe(a["until"]?.texteOuNil).map { $0.addingTimeInterval(86_399) }
        let entite = a["entity"]?.texteOuNil?.trimmingCharacters(in: .whitespaces)
        // Les documents du coffre seulement, sans ceux des dossiers exclus.
        let parId = Dictionary(vault.reports.map { ("coffre:" + $0.id, $0) }, uniquingKeysWith: { x, _ in x })
        let fiches = recherche.documents.values.filter { d in
            guard let r = parId[d.id] else { return false }
            return dansDossier(r, dossier) && !ProtectionAssistants.exclu(r)
        }
        var evenements = await FriseCoffre.evenements(Array(fiches))
        if let entite, !entite.isEmpty { evenements = FriseCoffre.filtrer(evenements, noms: [entite]) }
        evenements = evenements.filter { e in
            (depuis.map { e.date >= $0 } ?? true) && (jusqua.map { e.date <= $0 } ?? true)
        }
        let iso = DateFormatter()
        iso.locale = Locale(identifier: "en_US_POSIX")
        iso.calendar = Calendar(identifier: .gregorian)
        iso.dateFormat = "yyyy-MM-dd"
        let racine = await vault.racineHorsFil()
        var lignes: [[String: Any]] = []
        for e in evenements.prefix(limite) {
            guard let r = parId[e.document] else { continue }
            lignes.append(["date": e.precision == .annee ? String(iso.string(from: e.date).prefix(4)) : iso.string(from: e.date),
                           "precision": e.precision == .annee ? "year" : "day",
                           "date_text": e.texteDate, "text": e.phrase,
                           "path": chemin(r), "uri": uri(chemin(r)), "title": await titre(r, racine: racine),
                           "document_date": jour(e.dateDocument)])
        }
        var res: [String: Any] = ["events": lignes, "total": evenements.count]
        if evenements.count > limite {
            res["truncated"] = true
            res["note"] = "Plus d'événements que `limit` : resserrer avec since, until ou entity."
        }
        if lignes.isEmpty { res["note"] = "Aucune date citée ne correspond." }
        if case .lecture(let fait, let total) = recherche.etat {
            res["note"] = "Le coffre est encore en lecture (\(fait) / \(total)) : des dates peuvent manquer."
        }
        return MCP.contenu(res)
    }

    // MARK: - Ce qui a changé (1.6, `VersionsLues`)

    private static func changements(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> Data {
        let brut = a["path"]?.texteOuNil ?? ""
        guard let (r, texte) = await texteDocument(vault, brut), let racine = await vault.racineHorsFil() else {
            return introuvable(vault, brut)
        }
        let max = min(Swift.max(a["max_chars"]?.entierOuNil ?? 600, 80), 4000)
        func couper(_ p: String) -> String { p.count > max ? String(p.prefix(max)) + "…" : p }
        var res: [String: Any] = ["path": chemin(r), "uri": uri(chemin(r))]
        let url = racine.appendingPathComponent(chemin(r))
        guard let avant = await Task.detached(operation: { VersionsLues.derniere(url) }).value else {
            res["changed"] = NSNull()
            res["note"] = "L'utilisateur n'a pas encore lu ce document dans md Viewer depuis que l'app garde les versions lues : rien à comparer."
            return MCP.contenu(res)
        }
        res["last_read"] = ISO8601DateFormatter().string(from: avant.date)
        guard avant.texte != texte else {
            res["changed"] = false
            res["note"] = "Rien n'a changé depuis la dernière lecture."
            return MCP.contenu(res)
        }
        let c = await Task.detached { VersionsLues.comparer(ancien: avant.texte, nouveau: texte, depuis: avant.date) }.value
        res["changed"] = !c.vide
        // 1.7 : qui a changé le document depuis cette lecture (le journal des révisions du fichier).
        let journal = await Task.detached { RevisionsFichier.lire(url, racine: racine).journal }.value
        let iso = ISO8601DateFormatter()
        let par = (journal?.revisions ?? []).filter { $0.fin > avant.date }.sorted { $0.fin > $1.fin }
        if !par.isEmpty {
            res["changed_by"] = par.map { r -> [String: Any] in
                var d: [String: Any] = ["who": r.qui.rawValue, "date": iso.string(from: r.fin)]
                if let n = r.nom { d["name"] = n }
                if let raison = r.raison { d["reason"] = raison }
                return d
            }
        }
        res["added"] = c.ajoutes.map(couper)
        res["removed"] = c.retires.map(couper)
        if c.vide { res["note"] = "Seuls l'ordre des paragraphes ou les espaces ont changé." }
        return MCP.contenu(res)
    }

    // MARK: - Les noms suivis (1.6, `NomsSuivis`)

    private static func nomsSuivis(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> Data {
        let suivis = NomsSuivis.partage.suivis
        guard !suivis.isEmpty else {
            return MCP.contenu(["followed": [] as [Any],
                                "note": "Aucun nom n'est suivi. Dans md Viewer, « Suivre » sur la fiche d'une entité de l'analyse du coffre."])
        }
        let limite = min(max(a["limit"]?.entierOuNil ?? 10, 1), 30)
        let depuis = dateDe(a["since"]?.texteOuNil)
        let parId = Dictionary(vault.reports.map { ($0.id, $0) }, uniquingKeysWith: { x, _ in x })
        // Un nom que seuls des documents exclus citent n'est pas montré (`ProtectionAssistants`).
        let visibles = entitesVisibles()
        let racine = await vault.racineHorsFil()
        var lignes: [[String: Any]] = []
        for s in suivis {
            let e = visibles.first { $0.id == s.id } ?? AnalyseCoffre.partage.entite(nommee: s.nom).flatMap { t in visibles.first { $0.id == t.id } }
            // Un nom suivi que l'analyse ne retrouve plus (ou que seuls des documents exclus citent) se
            // dit quand même : le taire rendait une liste vide pour un nom bien suivi (recette du 2/12).
            guard let e else {
                lignes.append(["name": s.nom, "kind": s.type, "followed_since": jour(s.depuis),
                               "documents_total": 0, "new_documents": [] as [Any],
                               "note": "Ce nom est suivi, mais l'analyse actuelle du coffre ne le trouve dans aucun document visible."])
                continue
            }
            var documents: [[String: Any]] = []
            for arr in s.arrivees where depuis.map({ arr.le >= $0 }) ?? true {
                guard documents.count < limite, let r = parId[arr.document], !ProtectionAssistants.exclu(r) else { continue }
                var d: [String: Any] = ["path": chemin(r), "uri": uri(chemin(r)), "title": await titre(r, racine: racine),
                                        "arrived": jour(arr.le)]
                if let p = arr.phrase { d["text"] = p }
                documents.append(d)
            }
            lignes.append(["name": e.entite.nom, "kind": e.entite.type.rawValue, "followed_since": jour(s.depuis),
                           "documents_total": e.presences.count, "new_documents": documents])
        }
        return MCP.contenu(["followed": lignes])
    }

    // MARK: - Les liens (1.6, `LiensCoffre`)

    private static func liens(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> Data {
        let brut = a["path"]?.texteOuNil ?? ""
        guard let r = resoudre(vault, brut) else { return introuvable(vault, brut) }
        let l = LiensCoffre.partage
        await l.actualiser(vault)
        let racine = await vault.racineHorsFil()
        func decrire(_ d: VaultReport) async -> [String: Any] {
            ["path": chemin(d), "uri": uri(chemin(d)), "title": await titre(d, racine: racine), "date": jour(d.modified)]
        }
        // Un document d'un dossier exclu n'existe pas pour un assistant (`ProtectionAssistants`).
        var sortants: [[String: Any]] = [], entrants: [[String: Any]] = []
        for d in l.cites(r, vault: vault) where !ProtectionAssistants.exclu(d) { sortants.append(await decrire(d)) }
        for d in l.citePar(r, vault: vault) where !ProtectionAssistants.exclu(d) { entrants.append(await decrire(d)) }
        var res: [String: Any] = ["path": chemin(r), "uri": uri(chemin(r)),
                                  "links_out": sortants, "links_in": entrants]
        let casses = l.introuvables(r, vault: vault)
        // Toujours là, même vide : un client qui attend la liste la trouve (recette MCP du 2/12/2026).
        res["unresolved"] = casses
        let web = racine.flatMap { lireTout($0, chemin(r)) }.map { liensWeb(separerEntete($0).corps) } ?? []
        res["web_links"] = web
        if sortants.isEmpty && entrants.isEmpty && casses.isEmpty && web.isEmpty {
            res["note"] = "Ce document ne cite aucun document du coffre ni aucune page web, et aucun ne le cite."
        }
        return MCP.contenu(res)
    }

    // MARK: - Lire un document

    /// Le document, s'il est dans la liste du coffre : jamais un autre fichier.
    static func resoudre(_ vault: VaultStore, _ brut: String) -> VaultReport? {
        let c = brut.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard !c.isEmpty, !c.split(separator: "/").contains("..") else { return nil }
        // Un document d'un dossier exclu (1.6, `ProtectionAssistants`) n'existe pas pour un assistant.
        if let r = vault.reports.first(where: { chemin($0) == c }) { return ProtectionAssistants.exclu(r) ? nil : r }
        // Un nom accentué peut arriver décomposé (NFD) d'un côté et composé de l'autre.
        let nfc = c.precomposedStringWithCanonicalMapping
        return vault.reports.first { chemin($0).precomposedStringWithCanonicalMapping == nfc && !ProtectionAssistants.exclu($0) }
    }

    nonisolated private static func lireDebut(_ racine: URL, _ chemin: String) -> String? {
        let acces = racine.startAccessingSecurityScopedResource()
        defer { if acces { racine.stopAccessingSecurityScopedResource() } }
        guard let h = try? FileHandle(forReadingFrom: racine.appendingPathComponent(chemin)) else { return nil }
        defer { try? h.close() }
        return (try? h.read(upToCount: 16_384)).map { String(decoding: $0, as: UTF8.self) }
    }

    nonisolated private static func lireTout(_ racine: URL, _ chemin: String) -> String? {
        let acces = racine.startAccessingSecurityScopedResource()
        defer { if acces { racine.stopAccessingSecurityScopedResource() } }
        var erreur: NSError?
        var texte: String?
        NSFileCoordinator().coordinate(readingItemAt: racine.appendingPathComponent(chemin), options: [], error: &erreur) { u in
            texte = try? String(contentsOf: u, encoding: .utf8)
        }
        return texte
    }

    static func texteDocument(_ vault: VaultStore, _ brut: String) async -> (VaultReport, String)? {
        guard let r = resoudre(vault, brut), r.downloaded, let racine = await vault.racineHorsFil() else { return nil }
        let c = chemin(r)
        guard let texte = await Task.detached(operation: { lireTout(racine, c) }).value else { return nil }
        return (r, AnnotationsIntegrees.sans(texte))
    }

    static func introuvable(_ vault: VaultStore, _ brut: String) -> Data {
        if let r = resoudre(vault, brut), !r.downloaded {
            return MCP.erreurOutil("« \(brut) » est encore dans iCloud, pas téléchargé sur ce Mac.")
        }
        return MCP.erreurOutil("« \(brut) » n'est pas un document du coffre. Les chemins se lisent dans mdviewer_list_documents ou mdviewer_search.")
    }

    /// L'en-tête YAML à part, et le corps.
    nonisolated static func separerEntete(_ texte: String) -> (entete: [String: String], corps: String) {
        guard texte.hasPrefix("---\n") || texte.hasPrefix("---\r\n"),
              let fin = texte.dropFirst(4).range(of: "\n---") else { return ([:], texte) }
        var entete: [String: String] = [:]
        var derniere: String?
        for ligne in texte[texte.index(texte.startIndex, offsetBy: 4)..<fin.lowerBound].split(whereSeparator: \.isNewline) {
            // Une liste YAML en blocs (« tags: » puis « - a », « - b ») devient « [a, b] », comme
            // une liste écrite sur une ligne.
            let l = ligne.trimmingCharacters(in: .whitespaces)
            if l.hasPrefix("- "), let k = derniere {
                let element = l.dropFirst(2).trimmingCharacters(in: CharacterSet(charactersIn: " \"'\t"))
                let avant = entete[k] ?? ""
                entete[k] = avant.isEmpty ? "[\(element)]" : String(avant.dropLast()) + ", \(element)]"
                continue
            }
            guard let deux = ligne.firstIndex(of: ":") else { continue }
            let cle = ligne[..<deux].trimmingCharacters(in: .whitespaces)
            let valeur = ligne[ligne.index(after: deux)...].trimmingCharacters(in: CharacterSet(charactersIn: " \"'\t"))
            if !cle.isEmpty { entete[cle] = valeur; derniere = cle }
        }
        var corps = String(texte[fin.upperBound...])
        if let saut = corps.firstIndex(of: "\n") { corps = String(corps[corps.index(after: saut)...]) } else { corps = "" }
        return (entete, corps)
    }

    /// L'en-tête pour une réponse JSON : « [a, b] » devient un vrai tableau, une valeur vide
    /// part (recette du 29/11/2026 : `"tags": "[espace, …]"`, `"entities": ""`).
    nonisolated static func enteteJSON(_ e: [String: String]) -> [String: Any] {
        var r: [String: Any] = [:]
        for (k, v) in e where !v.isEmpty {
            if v.hasPrefix("["), v.hasSuffix("]") {
                let elements = v.dropFirst().dropLast().split(separator: ",")
                    .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " \"'\t")) }
                    .filter { !$0.isEmpty }
                if !elements.isEmpty { r[k] = elements }
            } else {
                r[k] = v
            }
        }
        return r
    }

    /// Les titres hors des blocs de code : (niveau, titre, début de la section).
    nonisolated static func titres(_ corps: String) -> [(niveau: Int, titre: String, debut: String.Index)] {
        var liste: [(Int, String, String.Index)] = []
        var dansBloc = false
        var i = corps.startIndex
        while i < corps.endIndex {
            let finLigne = corps[i...].firstIndex(of: "\n") ?? corps.endIndex
            let ligne = corps[i..<finLigne]
            let l = ligne.trimmingCharacters(in: .whitespaces)
            if l.hasPrefix("```") || l.hasPrefix("~~~") { dansBloc.toggle() }
            else if !dansBloc, l.hasPrefix("#") {
                let niveau = l.prefix(while: { $0 == "#" }).count
                let reste = l.dropFirst(niveau)
                if niveau <= 6, reste.hasPrefix(" ") {
                    liste.append((niveau, reste.trimmingCharacters(in: .whitespaces), i))
                }
            }
            i = finLigne < corps.endIndex ? corps.index(after: finLigne) : corps.endIndex
        }
        return liste
    }

    private static func plan(_ vault: VaultStore, _ brut: String) async -> Data {
        guard let (r, texte) = await texteDocument(vault, brut) else { return introuvable(vault, brut) }
        // Les tailles du texte tel que mdviewer_get_document le rend (images `data:` remplacées) :
        // sans quoi le plan annonçait 2,6 millions de caractères et la lecture 2 millions (recette
        // du 29/11/2026).
        let corps = nettoyer(separerEntete(texte).corps, notes: true)
        let t = titres(corps)
        var sections: [[String: Any]] = []
        for (k, x) in t.enumerated() {
            // Une section va jusqu'au titre suivant de même niveau ou plus haut.
            let fin = t[(k + 1)...].first { $0.niveau <= x.niveau }?.debut ?? corps.endIndex
            sections.append(["index": k + 1, "level": x.niveau, "title": x.titre,
                             "chars": corps.distance(from: x.debut, to: fin)])
        }
        // Le découpage du lecteur (il ignore un `---` dans un bloc de code) ; et trois diapositives
        // au moins : une ligne `---` dans un rapport n'en fait pas un diaporama (recette MCP du
        // 1/12/2026, « slides: 2 » sur de simples rapports).
        let diapositives = corps.contains("\n---") ? await Task.detached(priority: .userInitiated) { DecoupageDiaporama.decouper(corps)?.count ?? 0 }.value : 1
        var res: [String: Any] = ["path": chemin(r), "chars": corps.count, "sections": sections]
        if diapositives >= 3 { res["slides"] = diapositives }
        return MCP.contenu(res)
    }

    /// 1.7 : les chiffres du panneau Statistiques, et la vie du document.
    private static func statistiquesDocument(_ vault: VaultStore, _ brut: String) async -> Data {
        guard let (r, texte) = await texteDocument(vault, brut) else { return introuvable(vault, brut) }
        let s = await Task.detached(priority: .userInitiated) { CalculStatistiques.calculer(texte) }.value
        // Le journal des révisions se lit dans le fichier brut : `texteDocument` retire les blocs.
        var journal: [RevisionsDocument.Revision] = []
        var creation: Date?
        if let racine = await vault.racineHorsFil() {
            let c = chemin(r)
            let u = racine.appendingPathComponent(c)
            let (brut, cree) = await Task.detached { (lireTout(racine, c), RevisionsFichier.creation(u, racine: racine)) }.value
            journal = brut.flatMap { RevisionsDocument.lire($0)?.revisions } ?? []
            creation = cree
        }
        let iso = ISO8601DateFormatter()
        let arrondi = { (x: Double) in (x * 10).rounded() / 10 }
        var res: [String: Any] = [
            "path": chemin(r), "uri": uri(chemin(r)),
            "words": s.mots, "characters": s.caracteres, "characters_without_spaces": s.caracteresSansEspaces,
            "sentences": s.phrases, "paragraphs": s.paragraphes, "lines": s.lignes, "unique_words": s.motsDifferents,
            "words_per_sentence": arrondi(s.motsParPhrase),
            "reading_minutes": arrondi(s.minutesLecture), "speaking_minutes": arrondi(s.minutesParole),
            "words_by_block": ["paragraphs": s.motsParagraphes, "lists": s.motsListes, "headings": s.motsTitres,
                               "tables": s.motsTableaux, "quotes": s.motsCitations],
            "headings": Dictionary(uniqueKeysWithValues: (0..<6).filter { s.titres[$0] > 0 }.map { ("h\($0 + 1)", s.titres[$0]) }),
            "list_items": s.elementsDeListe, "tasks": ["done": s.tachesFaites, "total": s.taches],
            "quotes": s.citations, "callouts": s.encadres, "footnotes": s.notes,
            "objects": ["tables": s.tableaux, "images": s.images, "svg_illustrations": s.illustrationsSVG,
                        "links": s.liens, "mermaid_diagrams": s.diagrammes, "maps": s.cartes, "formulas": s.formules,
                        "slides": s.diapositives >= 2 ? s.diapositives : 0, "code_blocks": s.code.reduce(0) { $0 + $1.blocs }],
            "code": s.code.map { ["language": $0.etiquette.isEmpty ? "none" : $0.etiquette, "blocks": $0.blocs, "lines": $0.lignes] },
            "sections": s.sections.map { ["title": $0.titre, "words": $0.mots] },
        ]
        // La vie du document : vous sur tous vos appareils ; chaque assistant par son nom.
        var auteurs: [String: (nom: String, genre: String, n: Int)] = [:]
        let cal = Calendar.current
        var jours = Set<Date>()
        for rev in journal {
            let (cle, nom, genre): (String, String, String) = switch rev.qui {
            case .vous, .appareil: ("user", "user", "user")
            case .externe: ("external", "outside md Viewer", "external")
            case .assistant:
                { let n = rev.nom.map { RevisionsView.nomAssistant($0) } ?? "assistant"; return ("ia:" + n.lowercased(), n, "assistant") }()
            }
            auteurs[cle, default: (nom, genre, 0)].n += 1
            jours.insert(cal.startOfDay(for: rev.debut))
        }
        let premiere = journal.map(\.debut).min()
        let debut = [premiere, creation].compactMap { $0 }.min()
        let derniere = [journal.map(\.fin).max(), r.modified].compactMap { $0 }.max()
        var vie: [String: Any] = [
            "revisions": journal.count, "revisions_kept_at_most": RevisionsDocument.maximum,
            "authors": auteurs.values.sorted { $0.n > $1.n }.map { ["name": $0.nom, "kind": $0.genre, "revisions": $0.n] },
            "writing_days": jours.count,
            "lines_added": journal.reduce(0) { $0 + ($1.ajoutees ?? 0) },
            "lines_removed": journal.reduce(0) { $0 + ($1.retirees ?? 0) },
        ]
        if let debut {
            vie["started"] = iso.string(from: debut)
            vie["started_from"] = debut == creation ? "file_created" : "first_revision"
        }
        if let derniere { vie["last_modified"] = iso.string(from: derniere) }
        if let debut, let derniere {
            vie["days_of_work"] = (cal.dateComponents([.day], from: cal.startOfDay(for: debut), to: cal.startOfDay(for: derniere)).day ?? 0) + 1
        }
        res["history"] = vie
        return MCP.contenu(res)
    }

    nonisolated static func nettoyer(_ texte: String, notes: Bool) -> String {
        var t = texte
        t = t.replacingOccurrences(of: #"!\[([^\]]*)\]\(data:[^)]*\)"#, with: "[image : $1]", options: .regularExpression)
        t = t.replacingOccurrences(of: #"<img[^>]*src=["']data:[^"']*["'][^>]*>"#, with: "[image]", options: .regularExpression)
        // Les images écrites une fois en définition de référence (« [img3]: data:… », un
        // PowerPoint importé, les rapports de fornews) et citées par « ![texte][img3] » : la
        // citation devient « [image : texte] », la définition part, ligne entière.
        //
        // ⚠️ Sans expression régulière sur la ligne : « data:\S*.*$ » sur une ligne de 700 000
        //    caractères faisait échouer ICU sans rien dire, et tout le base64 passait (recette de
        //    Patrick, 29/11/2026, rapport hebdo de 2,6 millions de caractères).
        if t.contains("data:") {
            var ids = Set<String>()
            var gardees: [Substring] = []
            for ligne in t.split(separator: "\n", omittingEmptySubsequences: false) {
                let l = ligne.drop(while: { $0 == " " })
                if ligne.count - l.count <= 3, l.hasPrefix("["), let fin = l.firstIndex(of: "]"),
                   l[l.index(after: fin)...].hasPrefix(":") {
                    let reste = l[l.index(fin, offsetBy: 2)...].drop(while: { $0 == " " || $0 == "\t" })
                    if reste.hasPrefix("data:") || reste.hasPrefix("<data:") {
                        ids.insert(String(l[l.index(after: l.startIndex)..<fin]))
                        continue
                    }
                }
                gardees.append(ligne)
            }
            if !ids.isEmpty {
                t = gardees.joined(separator: "\n")
                for id in ids {
                    // 1.7 : nommée, pour mdviewer_get_image (« [image illustration-3 : texte] »).
                    t = t.replacingOccurrences(of: #"!\[([^\]]*)\]\["# + NSRegularExpression.escapedPattern(for: id) + #"\]"#,
                                               with: "[image " + NSRegularExpression.escapedTemplate(for: id) + " : $1]",
                                               options: .regularExpression)
                }
            }
        }
        if !notes {
            t = t.replacingOccurrences(of: #"<!--[\s\S]*?-->"#, with: "", options: .regularExpression)
        }
        return t
    }

    private static func document(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> Data {
        let brut = a["path"]?.texteOuNil ?? ""
        guard let (r, texte) = await texteDocument(vault, brut) else { return introuvable(vault, brut) }
        let (entete, corpsEntier) = separerEntete(texte)
        var corps = corpsEntier
        var sectionTrouvee: String?
        if let s = a["section"]?.texteOuNil ?? a["section"]?.entierOuNil.map(String.init), !s.isEmpty {
            let t = titres(corpsEntier)
            let k: Int? = Int(s).flatMap { $0 >= 1 && $0 <= t.count ? $0 - 1 : nil }
                ?? t.firstIndex { plier($0.titre) == plier(s) }
                ?? t.firstIndex { plier($0.titre).contains(plier(s)) }
            guard let k else {
                return MCP.erreurOutil("Section « \(s) » introuvable dans \(chemin(r)). Le plan se lit avec mdviewer_get_outline.")
            }
            let fin = t[(k + 1)...].first { $0.niveau <= t[k].niveau }?.debut ?? corpsEntier.endIndex
            corps = String(corpsEntier[t[k].debut..<fin])
            sectionTrouvee = t[k].titre
        }
        corps = nettoyer(corps, notes: a["include_notes"]?.booleenOuNil ?? true)
        let maxChars = min(max(a["max_chars"]?.entierOuNil ?? 8000, 500), 50_000)
        let debut = min(max(Int(a["cursor"]?.texteOuNil ?? "") ?? 0, 0), corps.count)
        let i0 = corps.index(corps.startIndex, offsetBy: debut)
        let i1 = corps.index(i0, offsetBy: maxChars, limitedBy: corps.endIndex) ?? corps.endIndex
        var res: [String: Any] = ["path": chemin(r), "uri": uri(chemin(r)), "modified": jour(r.modified), "content": String(corps[i0..<i1]),
                                  "chars": corps.count,
                                  // 1.7 : la version lue, pour mdviewer_update_document et _delete_document.
                                  "etag": HistoriqueEdition.empreinte(texte)]
        let titre = entete["titre"] ?? entete["title"] ?? titres(corpsEntier).first?.titre
        if let titre { res["title"] = titre }
        let enTete = enteteJSON(entete)
        if !enTete.isEmpty { res["front_matter"] = enTete }
        if let sectionTrouvee { res["section"] = sectionTrouvee }
        if i1 < corps.endIndex { res["next_cursor"] = String(corps.distance(from: corps.startIndex, to: i1)) }
        return MCP.contenu(res)
    }

    // MARK: - Les entités

    private static func listerEntites(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> Data {
        let analyse = AnalyseCoffre.partage
        guard !analyse.entites.isEmpty else { return MCP.erreurOutil(await messageSansResultats(vault)) }
        let genre = a["kind"]?.texteOuNil?.lowercased()
        let requete = a["query"]?.texteOuNil.map(plier)
        let minimum = max(a["min_documents"]?.entierOuNil ?? 1, 1)
        let limite = min(max(a["limit"]?.entierOuNil ?? 50, 1), 200)
        let debut = max(Int(a["cursor"]?.texteOuNil ?? "") ?? 0, 0)
        let choisies = entitesVisibles().filter { e in
            (genre.map { e.entite.type.rawValue == $0 } ?? true)
                && (requete.map { plier(e.entite.nom).contains($0) } ?? true)
                && e.presences.count >= minimum
        }
        let page = choisies.dropFirst(debut).prefix(limite).map { e -> [String: Any] in
            var d: [String: Any] = ["name": e.entite.nom, "kind": e.entite.type.rawValue,
                                    "documents": e.presences.count, "mentions": e.mentions,
                                    "first": jour(e.premiere), "last": jour(e.derniere)]
            if let q = e.entite.qid { d["qid"] = q }
            if let desc = e.entite.description { d["description"] = desc }
            return d
        }
        var r: [String: Any] = ["entities": Array(page), "total": choisies.count]
        if debut + page.count < choisies.count { r["next_cursor"] = String(debut + page.count) }
        await avecEtat(&r, vault)
        return MCP.contenu(r)
    }

    private static func entite(_ a: [String: MCP.Valeur]) async -> Data {
        // Les arguments avant l'état de l'analyse : un appel sans name ni qid se dit tel quel.
        guard (a["name"]?.texteOuNil ?? "").isEmpty == false || (a["qid"]?.texteOuNil ?? "").isEmpty == false else {
            return MCP.erreurOutil("Donner « name » ou « qid ».")
        }
        let vault = VaultStore.partage
        let nom = a["name"]?.texteOuNil ?? ""
        // Les documents en attente d'analyse qui citent ce nom (1.6) : la fiche ne les compte pas encore.
        let enAttente = await mentionsNonAnalysees(nom, vault)
        guard !AnalyseCoffre.partage.entites.isEmpty else {
            guard !enAttente.isEmpty else { return MCP.erreurOutil(await messageSansResultats(vault)) }
            var r: [String: Any] = ["name": nom, "found": false, "unanalyzed_mentions": enAttente,
                                    "note": await messageSansResultats(vault) + " \(enAttente.count) document(s) en attente citent ce nom."]
            await avecEtat(&r, vault)
            return MCP.contenu(r)
        }
        let fiche = await ficheEntite(nom: a["name"]?.texteOuNil, qid: a["qid"]?.texteOuNil)
        guard var f = fiche.fiche else {
            guard !enAttente.isEmpty else { return MCP.erreurOutil(fiche.erreur ?? "Cette entité n'apparaît pas dans le coffre.") }
            let quand = AnalyseCoffre.partage.resultatsDu.map { " du \(jourEnLettres($0))" } ?? ""
            var r: [String: Any] = ["name": nom, "found": false, "unanalyzed_mentions": enAttente,
                                    "note": "Ce nom n'est dans aucun document de l'analyse\(quand) ; \(enAttente.count) document(s) plus récents, pas encore analysés, le citent."]
            await avecEtat(&r, vault)
            return MCP.contenu(r)
        }
        // Demandée par son qid seul, la fiche cherche les mentions en attente par son nom : la même
        // fiche par le nom et par le qid (recette MCP du 1/12/2026).
        let mentions = nom.isEmpty ? await mentionsNonAnalysees(f["name"] as? String ?? "", vault) : enAttente
        if !mentions.isEmpty { f["unanalyzed_mentions"] = mentions }
        await avecEtat(&f, vault)
        return MCP.contenu(f)
    }

    /// La fiche d'une entité du coffre (pour `mdviewer_get_entity` et `mdviewer://entite/…`), ou
    /// pourquoi il n'y en a pas.
    static func ficheEntite(nom: String?, qid: String?) async -> (fiche: [String: Any]?, erreur: String?) {
        let analyse = AnalyseCoffre.partage
        guard !analyse.entites.isEmpty else { return (nil, await messageSansResultats(VaultStore.partage)) }
        let trouvee: AnalyseCoffre.EntiteCoffre?
        if let q = qid, !q.isEmpty {
            trouvee = entitesVisibles().first { $0.entite.qid?.caseInsensitiveCompare(q) == .orderedSame }
        } else if let n = nom, !n.isEmpty {
            let visibles = entitesVisibles()
            trouvee = analyse.entite(nommee: n).flatMap { t in visibles.first { $0.id == t.id } }
                ?? visibles.first { plier($0.entite.nom) == plier(n) }
        } else {
            return (nil, "Donner « name » ou « qid ».")
        }
        guard let e = trouvee else { return (nil, "Cette entité n'apparaît pas dans le coffre.") }
        let parId = Dictionary(VaultStore.partage.reports.map { ($0.id, $0) }, uniquingKeysWith: { x, _ in x })
        let racine = await VaultStore.partage.racineHorsFil()
        var documents: [[String: Any]] = []
        for p in e.presences.prefix(100) {
            var d: [String: Any] = ["title": (p.nom as NSString).deletingPathExtension, "date": jour(p.date), "mentions": p.mentions]
            if let r = parId[p.document] {
                d["path"] = chemin(r)
                d["uri"] = uri(chemin(r))
                d["title"] = await titre(r, racine: racine)
            } else {
                d["note"] = "document analysé hors du coffre"
            }
            documents.append(d)
        }
        var r: [String: Any] = ["name": e.entite.nom, "kind": e.entite.type.rawValue,
                                "first": jour(e.premiere), "last": jour(e.derniere),
                                "documents": documents, "mentions": e.mentions,
                                "often_with": compagnonsVisibles(de: e).map { ["name": $0.0.entite.nom, "shared_documents": $0.1] }]
        if let q = e.entite.qid { r["qid"] = q }
        if let d = e.entite.description { r["description"] = d }
        if e.entite.aDesCoordonnees, let lat = e.entite.latitude, let lon = e.entite.longitude {
            // Cinq décimales (au mètre près), sans les chiffres parasites d'un Double en JSON.
            r["coordinates"] = ["lat": NSDecimalNumber(string: String(format: "%.5f", lat)),
                                "lon": NSDecimalNumber(string: String(format: "%.5f", lon))]
        }
        r["uri"] = RessourcesMCPCoffre.uriEntite(e.entite.qid ?? e.entite.nom)
        return (r, nil)
    }

    /// Les entités qu'un assistant peut voir : leurs présences dans les documents non exclus
    /// (`ProtectionAssistants`) ; une entité que seuls des documents exclus citent disparaît.
    static func entitesVisibles() -> [AnalyseCoffre.EntiteCoffre] {
        let toutes = AnalyseCoffre.partage.entites
        guard !ProtectionAssistants.dossiersExclus.isEmpty else { return toutes }
        return toutes.compactMap { e in
            var v = e
            v.presences = e.presences.filter { !ProtectionAssistants.exclu(id: $0.document) }
            return v.presences.isEmpty ? nil : v
        }
    }

    /// Les noms qui accompagnent une entité, d'après les documents visibles seulement.
    static func compagnonsVisibles(de e: AnalyseCoffre.EntiteCoffre, limite: Int = 10) -> [(AnalyseCoffre.EntiteCoffre, Int)] {
        let siens = Set(e.presences.map(\.document))
        return entitesVisibles().compactMap { autre -> (AnalyseCoffre.EntiteCoffre, Int)? in
            guard autre.id != e.id else { return nil }
            let communs = autre.presences.filter { siens.contains($0.document) }.count
            return communs > 0 ? (autre, communs) : nil
        }
        .sorted { ($0.1, $0.0.presences.count) > ($1.1, $1.0.presences.count) }
        .prefix(limite).map { $0 }
    }

    /// L'adresse MCP d'un document du coffre : `mdviewer://coffre/` et son chemin, chaque segment
    /// encodé.
    static func uri(_ chemin: String) -> String { RessourcesMCPCoffre.uriDocument(chemin) }
}

extension Notification.Name {
    /// 1.7 — Un assistant a écrit un document du coffre (userInfo `chemin`, voir `cheminComparable`),
    /// sans éditeur ouvert dessus : le lecteur qui le montre le relit.
    static let okiaDocumentEcrit = Notification.Name("okia.documentEcrit")
    /// 1.7 : un document du Mac renommé ; userInfo « de » (chemin comparable) et « vers » (URL).
    static let okiaDocumentRenomme = Notification.Name("okia.documentRenomme")
}

extension URL {
    /// Le chemin d'un fichier, pour comparer deux adresses du même document.
    var cheminComparable: String { standardizedFileURL.resolvingSymlinksInPath().path }
}
