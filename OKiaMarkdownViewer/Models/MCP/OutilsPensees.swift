import Foundation

/// 1.7 — Les Pensées par MCP (TACHES-1.8.md, « Les Pensées » ; Patrick, 15/12/2026 : « on doit
/// pouvoir gérer les pensées par mcp », puis « Lire et créer », « On peut choisir la couleur par
/// mcp »).
///
/// **Lire et créer, jamais modifier** : un assistant lit, cherche et cite les pensées, et en crée
/// une quand l'utilisateur la lui dicte. Aucune ne se modifie ni ne part à la Corbeille par MCP,
/// même celle qu'un assistant a écrite : une fois écrite, la pensée est à soi. La création suit
/// l'autorisation « ajouter des documents » (`can_create_documents`) ; la pensée porte le nom de
/// l'assistant dans son en-tête (`auteur`).
extension OutilsMCPCoffre {

    static var descriptionPalette: String {
        PalettePensees.couleurs.map { "\($0.en) / \($0.fr) (\($0.code))" }.joined(separator: ", ")
    }

    static let outilsPensees: [MCP.Outil] = [
        MCP.Outil("mdviewer_list_thoughts", "Les pensées",
                  "Les pensées de l'utilisateur : de courtes notes, comme des post-it, chacune sur un papier de couleur, de la plus récente à la plus ancienne. Pour chacune : `path`, `date`, `color` (`name` et `code`), `text` (mini Markdown : gras, italique, listes, [[Titre]] d'un document, liens web), `author` si un assistant l'a écrite, `links`, les documents qu'elle cite, et `task` si l'utilisateur l'a marquée « tâche à effectuer par un agent » (`status` pending ou done ; voir mdviewer_list_tasks). `query` cherche dans le texte ; `color` filtre par couleur (un nom de la palette ou #RRGGBB). Ne modifie rien.",
                  proprietes: ["query": .texte("Ne garder que les pensées qui contiennent ces mots (sans casse ni accents)."),
                               "color": .texte("Ne garder que cette couleur : un nom de la palette ou #RRGGBB."),
                               "since": .texte("Ne garder que les pensées depuis cette date (AAAA-MM-JJ)."),
                               "limit": .entier("Nombre de pensées par page.", defaut: 50),
                               "cursor": .texte("La suite d'une page précédente (`next_cursor`).")]),
        MCP.Outil("mdviewer_get_thought", "Une pensée",
                  "Une pensée par son `path` (mdviewer_list_thoughts) : son texte, sa date, sa couleur, son auteur, et les documents du coffre qu'elle cite (`links`, avec leur `path` quand ils existent). Ne modifie rien.",
                  proprietes: ["path": .texte("Le chemin de la pensée depuis la racine du coffre.")], requis: ["path"]),
        MCP.Outil("mdviewer_create_thought", "Noter une pensée",
                  "Note une NOUVELLE pensée, quand l'utilisateur la dicte (« note cette pensée »), si md Viewer l'autorise (can_create_documents dans mdviewer_vault_info). Le texte de l'utilisateur, court, en mini Markdown seulement : **gras**, *italique*, listes à puces, liens web, et [[Titre]] pour citer un document du coffre — cases à cocher (- [ ] / - [x]) — ni titres, ni tableaux, ni images, ni diagrammes, ni blocs de code. Elle porte le nom de l'assistant. Une pensée ne se modifie ni ne se supprime jamais par MCP : elle appartient à l'utilisateur. Rend son `path`.",
                  proprietes: ["text": .texte("Le texte de la pensée (10 000 caractères au plus)."),
                               "color": .texte("La couleur du papier : un nom de la palette — yellow / jaune (#FCE79A), orange (#FFCF9E), pink / rose (#F9C0D3), coral / corail (#F6A9A3), green / vert (#C9E7A7), mint / menthe (#B8E6D9), blue / bleu (#B5D8F5), purple / violet (#D7C6F2), grey / gris (#E4E1DA) — ou un code #RRGGBB. Sans elle, la dernière couleur utilisée."),
                               "link_to": .texte("Facultatif : les documents du coffre que la pensée cite, par leur chemin (un par ligne) ; ajoutés à la fin du texte en [[Titre]].")],
                  requis: ["text"], ecrit: true, idempotent: false),
        MCP.Outil("mdviewer_list_tasks", "Les tâches laissées aux agents",
                  "Les pensées que l'utilisateur a marquées « tâche à effectuer par un agent » : ce qu'il demande à un assistant, la plus ancienne d'abord. Pour faire une tâche : la lire (`text`, et les documents qu'elle cite dans `links`), faire le travail, le rendre dans un NOUVEAU document du coffre (mdviewer_create_document), puis mdviewer_complete_task avec ce document. Sans `include_done`, seulement celles qui attendent. Ne modifie rien.",
                  proprietes: ["include_done": .booleen("Aussi les tâches déjà accomplies (qui, quand, quel document)."),
                               "limit": .entier("Nombre de tâches.", defaut: 50)]),
        MCP.Outil("mdviewer_complete_task", "Clore une tâche",
                  "Clôt la tâche d'une pensée, une fois le travail rendu dans un document du coffre (mdviewer_create_document). La pensée dit alors « Tâche accomplie par <l'assistant> le <date> à <heure> », et montre le lien et la vignette du document ; c'est la seule écriture permise dans une pensée, et le texte de l'utilisateur ne change pas. Refusé si la pensée n'est pas une tâche ou si elle est déjà accomplie. Demande can_create_documents (mdviewer_vault_info).",
                  proprietes: ["path": .texte("Le chemin de la pensée (mdviewer_list_tasks)."),
                               "document": .texte("Le chemin du document de réponse, dans le coffre.")],
                  requis: ["path", "document"], ecrit: true, idempotent: false),
    ]

    static let nomsPensees: Set<String> = ["mdviewer_create_thought", "mdviewer_complete_task"]

    /// Les pensées que voit un assistant : pas celles d'un dossier exclu.
    private static func penseesVisibles() async -> [Pensee] {
        let noms = PenseesStore.partage.noms
        let toutes = await Task.detached(priority: .userInitiated) { FichiersPensees.lireTout(noms: noms) }.value
        return toutes.filter { !ProtectionAssistants.exclu(chemin: $0.chemin) }
    }

    /// Une pensée en JSON, pour un assistant ou un appareil relié.
    static func json(_ p: Pensee, vault: VaultStore?) -> [String: Any] {
        var o: [String: Any] = [
            "path": p.chemin,
            "uri": uri(p.chemin),
            "date": ISO8601DateFormatter.string(from: p.date, timeZone: .current, formatOptions: [.withInternetDateTime]),
            "timestamp": p.date.timeIntervalSince1970,
            "color": ["code": p.couleur, "name": PalettePensees.nom(p.couleur, anglais: true),
                      "name_fr": PalettePensees.nom(p.couleur, anglais: false)],
            "text": p.texte,
        ]
        if let a = p.auteur { o["author"] = a }
        if let t = p.tache {
            var j: [String: Any] = ["status": t.faite ? "done" : "pending", "label": t.mention]
            if let a = t.agent { j["by"] = a }
            if let d = t.le {
                j["done_at"] = ISO8601DateFormatter.string(from: d, timeZone: .current, formatOptions: [.withInternetDateTime])
            }
            if let d = t.document { j["document"] = ["path": d, "title": t.titreDocument ?? d] }
            o["task"] = j
        }
        let liens = p.liens
        if !liens.isEmpty {
            o["links"] = liens.map { t -> [String: Any] in
                var l: [String: Any] = ["title": t]
                if let vault, let r = documentNomme(t, vault) { l["path"] = chemin(r) }
                return l
            }
        }
        return o
    }

    /// Le document que cite `[[Titre]]` : son nom de fichier, sans casse.
    static func documentNomme(_ titre: String, _ vault: VaultStore) -> VaultReport? {
        let t = titre.lowercased()
        return vault.reports.first {
            ($0.name as NSString).deletingPathExtension.lowercased() == t && !ProtectionAssistants.exclu($0)
        }
    }

    static func listerPensees(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> Data {
        var liste = await penseesVisibles()
        if let q = a["query"]?.texteOuNil?.trimmingCharacters(in: .whitespaces), !q.isEmpty {
            let mots = q.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
                .split(separator: " ").map(String.init)
            liste = liste.filter { p in
                let t = p.texte.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
                return mots.allSatisfy { t.contains($0) }
            }
        }
        if let c = a["color"]?.texteOuNil {
            guard let code = PalettePensees.code(c) else {
                return MCP.erreurOutil("Couleur inconnue : « \(c) ». La palette : \(descriptionPalette), ou un code #RRGGBB.")
            }
            liste = liste.filter { $0.couleur == code }
        }
        if let s = a["since"]?.texteOuNil, let d = FichiersPensees.lireDate(s) {
            liste = liste.filter { $0.date >= d }
        }
        let limite = max(1, min(a["limit"]?.entierOuNil ?? 50, 200))
        let debut = max(0, Int(a["cursor"]?.texteOuNil ?? "") ?? 0)
        let page = Array(liste.dropFirst(debut).prefix(limite))
        var r: [String: Any] = ["thoughts": page.map { json($0, vault: vault) }, "total": liste.count,
                                "palette": PalettePensees.couleurs.map { ["name": $0.en, "name_fr": $0.fr, "code": $0.code] }]
        if debut + page.count < liste.count { r["next_cursor"] = String(debut + page.count) }
        if liste.isEmpty { r["note"] = "Aucune pensée pour l'instant (ou aucune ne correspond)." }
        return MCP.contenu(r)
    }

    static func listerTaches(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> Data {
        let toutes = a["include_done"]?.booleenOuNil ?? false
        let liste = await penseesVisibles().filter { p in p.tache.map { toutes || !$0.faite } ?? false }
            .sorted { $0.date < $1.date }
        let limite = max(1, min(a["limit"]?.entierOuNil ?? 50, 200))
        var r: [String: Any] = ["tasks": liste.prefix(limite).map { json($0, vault: vault) },
                                "pending": liste.filter { $0.tache?.faite == false }.count]
        if liste.isEmpty {
            r["note"] = toutes ? "Aucune tâche pour un agent dans les pensées."
                               : "Aucune tâche n'attend : l'utilisateur n'a marqué aucune pensée « tâche à effectuer par un agent », ou elles sont toutes accomplies."
        } else {
            r["how"] = "Pour chaque tâche : faire le travail, le rendre dans un nouveau document du coffre (mdviewer_create_document), puis mdviewer_complete_task avec `path` (la pensée) et `document` (le chemin du document)."
        }
        return MCP.contenu(r)
    }

    static func cloreTache(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> (Data, String?) {
        guard ajoutAutorise else {
            if lectureSeule { return (MCP.erreurOutil(refusLectureSeule), nil) }
            return (MCP.erreurOutil("md Viewer n'autorise pas un assistant à ajouter des documents (ni à clore une tâche). L'utilisateur l'active dans md Viewer : Réglages › Assistants (MCP) › « Autoriser un assistant à ajouter des documents »."), nil)
        }
        guard let brut = a["path"]?.texteOuNil?.trimmingCharacters(in: CharacterSet(charactersIn: "/ ")),
              let doc = a["document"]?.texteOuNil?.trimmingCharacters(in: .whitespaces), !doc.isEmpty else {
            return (MCP.erreurOutil("Paramètres « path » (la pensée) et « document » (le document de réponse) requis."), nil)
        }
        guard let p = await penseesVisibles().first(where: { $0.chemin.precomposedStringWithCanonicalMapping == brut.precomposedStringWithCanonicalMapping }) else {
            return (MCP.erreurOutil("Aucune pensée à ce chemin : « \(brut) ». Voir mdviewer_list_tasks."), nil)
        }
        guard let r = resoudre(vault, doc), !FichiersPensees.estPensee(chemin(r), noms: PenseesStore.partage.noms) else {
            return (MCP.erreurOutil("Document de réponse introuvable dans le coffre : « \(doc) ». Le créer d'abord (mdviewer_create_document), puis passer son `path`. Rien n'a été écrit."), nil)
        }
        let agent = AuteurEcriture.nom ?? "assistant"
        let noms = PenseesStore.partage.noms, cheminPensee = p.chemin, cheminDoc = chemin(r)
        let fait = await Task.detached(priority: .userInitiated) { () -> Result<Pensee, Error> in
            Result { try FichiersPensees.clore(cheminPensee, agent: agent, document: cheminDoc, noms: noms) }
        }.value
        switch fait {
        case .failure(let e): return (MCP.erreurOutil(e.localizedDescription), nil)
        case .success(let q):
            relireLeCoffre(vault)
            Task { await PenseesStore.partage.charger() }
            var o = json(q, vault: vault)
            o["completed"] = true
            o["note"] = "Tâche close. Sur le mur des Pensées, la pensée dit « \(q.tache?.mention ?? "") » et montre le document."
            return (MCP.contenu(o), q.chemin)
        }
    }

    static func lirePensee(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> (Data, String?) {
        guard let chemin = a["path"]?.texteOuNil?.trimmingCharacters(in: CharacterSet(charactersIn: "/ ")) else {
            return (MCP.erreurOutil("Paramètre « path » manquant."), nil)
        }
        guard let p = await penseesVisibles().first(where: { $0.chemin == chemin || $0.chemin.precomposedStringWithCanonicalMapping == chemin.precomposedStringWithCanonicalMapping }) else {
            return (MCP.erreurOutil("Aucune pensée à ce chemin : « \(chemin) ». Voir mdviewer_list_thoughts."), nil)
        }
        return (MCP.contenu(json(p, vault: vault)), p.chemin)
    }

    static func creerPensee(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> (Data, String?) {
        guard ajoutAutorise else {
            if lectureSeule { return (MCP.erreurOutil(refusLectureSeule), nil) }
            return (MCP.erreurOutil("md Viewer n'autorise pas un assistant à ajouter des documents (ni des pensées). L'utilisateur l'active dans md Viewer : Réglages › Assistants (MCP) › « Autoriser un assistant à ajouter des documents »."), nil)
        }
        guard vault.hasFolder else { return (MCP.erreurOutil("Aucun coffre n'est choisi dans md Viewer."), nil) }
        var texte = (a["text"]?.texteOuNil ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !texte.isEmpty else { return (MCP.erreurOutil("Paramètre « text » manquant."), nil) }
        guard texte.count <= 10_000 else { return (MCP.erreurOutil("Une pensée tient en 10 000 caractères au plus : elle n'a pas été notée. Pour un texte long, mdviewer_create_document."), nil) }
        let store = PenseesStore.partage
        var couleur = store.derniereCouleur
        if let c = a["color"]?.texteOuNil, !c.trimmingCharacters(in: .whitespaces).isEmpty {
            guard let code = PalettePensees.code(c) else {
                return (MCP.erreurOutil("Couleur inconnue : « \(c) ». La palette : \(descriptionPalette), ou un code #RRGGBB."), nil)
            }
            couleur = code
        }
        // Les documents cités, par leur chemin : leur titre en [[…]], à la fin du texte.
        if let l = a["link_to"]?.texteOuNil {
            var titres: [String] = []
            for brut in l.split(whereSeparator: { $0 == "\n" || $0 == "," }) {
                let c = brut.trimmingCharacters(in: .whitespaces)
                guard !c.isEmpty else { continue }
                guard let r = resoudre(vault, c) else {
                    return (MCP.erreurOutil("Document introuvable pour link_to : « \(c) ». Rien n'a été noté."), nil)
                }
                // Le nom tel que le disque le donne peut être décomposé (NFD) : recomposé, comme on l'écrit.
                let t = (r.name as NSString).deletingPathExtension.precomposedStringWithCanonicalMapping
                if !texte.contains("[[\(t)]]"), !titres.contains(t) { titres.append(t) }
            }
            if !titres.isEmpty { texte += "\n\n" + titres.map { "[[\($0)]]" }.joined(separator: " ") }
        }
        let auteur = AuteurEcriture.nom ?? "assistant"
        let nomDossier = store.nomDossier
        let t = texte, c = couleur
        let r = await Task.detached(priority: .userInitiated) { () -> Result<Pensee, Error> in
            Result { try FichiersPensees.creer(texte: t, couleur: c, date: Date(), auteur: auteur, nomDossier: nomDossier) }
        }.value
        switch r {
        case .failure(let e): return (MCP.erreurOutil(e.localizedDescription), nil)
        case .success(let p):
            relireLeCoffre(vault)
            Task { await store.charger() }
            var o = json(p, vault: vault)
            o["created"] = true
            o["note"] = "Pensée notée. Elle apparaît sur le mur des Pensées de md Viewer ; elle appartient à l'utilisateur et ne se modifie pas par MCP."
            return (MCP.contenu(o), p.chemin)
        }
    }
}

/// Les pensées pour les appareils reliés au Mac du coffre : la liste entière (elles sont
/// minuscules, et restent lisibles sans réseau), une nouvelle, une réécrite. Réservés aux jetons
/// d'appareil, comme les autres outils `mdviewer_app_*`.
extension OutilsAppareils {

    static let outilsPensees: [MCP.Outil] = [
        MCP.Outil("mdviewer_app_thoughts", "Les pensées",
                  "Pour les appareils reliés : toutes les pensées du coffre du Mac, avec leur texte (1.7)."),
        MCP.Outil("mdviewer_app_new_thought", "Nouvelle pensée",
                  "Pour les appareils reliés : une nouvelle pensée dans le coffre du Mac (1.7). Jamais pour un assistant.",
                  proprietes: ["text": .texte("Le texte."), "color": .texte("#RRGGBB."),
                               "date": .entier("Le moment où elle a été écrite (secondes depuis 1970), si elle a attendu le réseau."),
                               "task": .booleen("Une tâche à effectuer par un agent.")],
                  requis: ["text"], ecrit: true),
        MCP.Outil("mdviewer_app_write_thought", "Réécrire une pensée",
                  "Pour les appareils reliés : le texte et la couleur d'une pensée, réécrits par l'utilisateur (1.7). Jamais pour un assistant.",
                  proprietes: ["path": .texte("Le chemin de la pensée."), "text": .texte("Le texte."), "color": .texte("#RRGGBB."),
                               "task": .booleen("true : une tâche à effectuer par un agent ; false : la retirer ; absent : inchangée.")],
                  requis: ["path", "text"], ecrit: true),
    ]

    static let nomsPensees: Set<String> = ["mdviewer_app_new_thought", "mdviewer_app_write_thought"]

    static func pensees() async -> Data {
        let noms = PenseesStore.partage.noms
        let toutes = await Task.detached(priority: .userInitiated) { FichiersPensees.lireTout(noms: noms) }.value
        return MCP.contenuAppareil(["thoughts": toutes.map { OutilsMCPCoffre.json($0, vault: nil) }])
    }

    static func nouvellePensee(_ a: [String: MCP.Valeur]) async -> Data {
        let texte = (a["text"]?.texteOuNil ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !texte.isEmpty else { return MCP.erreurOutil("Paramètre « text » manquant.") }
        let couleur = a["color"]?.texteOuNil.flatMap(PalettePensees.code) ?? PalettePensees.parDefaut
        let date = a["date"]?.entierOuNil.map { Date(timeIntervalSince1970: TimeInterval($0)) } ?? Date()
        let tache = a["task"]?.booleenOuNil ?? false
        let nomDossier = PenseesStore.partage.nomDossier
        let r = await Task.detached(priority: .userInitiated) { () -> Result<Pensee, Error> in
            Result { try FichiersPensees.creer(texte: texte, couleur: couleur, date: date, auteur: nil, nomDossier: nomDossier,
                                               tache: tache ? TachePensee() : nil) }
        }.value
        switch r {
        case .failure(let e): return MCP.erreurOutil(e.localizedDescription)
        case .success(let p):
            OutilsMCPCoffre.relireLeCoffre(VaultStore.partage)
            Task { await PenseesStore.partage.charger() }
            return MCP.contenuAppareil(OutilsMCPCoffre.json(p, vault: nil))
        }
    }

    static func reecrirePensee(_ a: [String: MCP.Valeur]) async -> Data {
        guard let chemin = a["path"]?.texteOuNil, let texte = a["text"]?.texteOuNil,
              !texte.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return MCP.erreurOutil("Paramètres « path » et « text » requis.")
        }
        let couleur = a["color"]?.texteOuNil.flatMap(PalettePensees.code) ?? ""
        let tache = a["task"]?.booleenOuNil
        let noms = PenseesStore.partage.noms
        let r = await Task.detached(priority: .userInitiated) { () -> Result<Pensee, Error> in
            Result { try FichiersPensees.modifier(chemin, texte: texte, couleur: couleur, noms: noms, tache: tache) }
        }.value
        switch r {
        case .failure(let e): return MCP.erreurOutil(e.localizedDescription)
        case .success(let p):
            OutilsMCPCoffre.relireLeCoffre(VaultStore.partage)
            Task { await PenseesStore.partage.charger() }
            return MCP.contenuAppareil(OutilsMCPCoffre.json(p, vault: nil))
        }
    }
}
