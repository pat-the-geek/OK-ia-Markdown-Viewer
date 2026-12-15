import Foundation
import CryptoKit
import UIKit

/// 1.6 — Les outils du Mac fournisseur pour ses appareils reliés (PLAN-FOURNISSEUR-CLIENT.md,
/// étape 3). Réservés aux jetons d'appareil : un assistant ne les voit pas dans `tools/list`, et
/// un jeton d'assistant est refusé. Le client n'a pas d'autre accès au coffre : la liste, les
/// textes, les aperçus, l'analyse, les fichiers et « Interroger le coffre » passent tous par ici.
///
/// Les identifiants sont ceux de la recherche et de la base locale : « coffre:<dossier>/<nom> » et
/// « analyse:<chemin> ». Les réponses ne sont pas masquées (`MCP.contenuAppareil`) : ce sont les
/// appareils de l'utilisateur.
@MainActor
enum OutilsAppareils {

    /// La version du protocole entre le Mac et ses appareils : un client d'une autre version le
    /// voit dans `mdviewer_app_info`.
    static let versionProtocole = 1

    static let catalogue: [MCP.Outil] = [
        MCP.Outil("mdviewer_app_info", "Le Mac fournisseur",
                  "Pour les appareils reliés : la version du protocole et de l'analyseur, le nom du Mac, le nombre de documents."),
        MCP.Outil("mdviewer_app_changes", "Ce qui a changé",
                  "Pour les appareils reliés : l'état du coffre (`state`), la date de sa dernière mise à jour (`updated_at`) et l'empreinte de ses identifiants (`ids_hash`) ; s'il a changé, les documents modifiés ou analysés depuis `since`.",
                  proprietes: ["state": .texte("L'état reçu la dernière fois."),
                               "since": .entier("La dernière mise à jour reçue (`updated_at`, secondes depuis 1970)."),
                               "all_ids": .booleen("Rendre tous les identifiants (`ids`)."),
                               "refresh": .booleen("Relire d'abord le coffre sur le disque, sans attendre la relecture suivante."),
                               "ids": .texte("Rendre les fiches de ces documents (un identifiant par ligne).")]),
        MCP.Outil("mdviewer_app_texts", "Les textes",
                  "Pour les appareils reliés : le texte prêt à chercher de ces documents (100 au plus).",
                  proprietes: ["ids": .texte("Les identifiants, séparés par des retours à la ligne.")], requis: ["ids"]),
        MCP.Outil("mdviewer_app_previews", "Les aperçus",
                  "Pour les appareils reliés : l'aperçu de l'accueil de ces documents, vignette comprise (HEIC en base64 ; 50 au plus).",
                  proprietes: ["ids": .texte("Les identifiants, séparés par des retours à la ligne.")], requis: ["ids"]),
        MCP.Outil("mdviewer_app_analysis", "L'analyse",
                  "Pour les appareils reliés : l'analyse des entités de ces documents (200 au plus).",
                  proprietes: ["ids": .texte("Les identifiants, séparés par des retours à la ligne.")], requis: ["ids"]),
        MCP.Outil("mdviewer_app_file", "Un fichier",
                  "Pour les appareils reliés : le fichier Markdown d'un document, et les images posées à côté de lui qu'il cite (base64).",
                  proprietes: ["id": .texte("L'identifiant du document.")], requis: ["id"]),
        // 1.7 : la question légère de l'appareil qui montre un document pendant qu'on l'écrit ailleurs.
        MCP.Outil("mdviewer_app_watch", "Suivre un document",
                  "Pour les appareils reliés : la date de modification du fichier d'un document, lue sur le disque à l'instant — l'appareil qui le montre la relève souvent pendant qu'on l'écrit ailleurs.",
                  proprietes: ["id": .texte("L'identifiant du document.")], requis: ["id"]),
        MCP.Outil("mdviewer_app_set_annotations", "Écrire des annotations",
                  "Pour les appareils reliés : les annotations faites sur l'appareil, écrites dans le fichier du Mac — si son texte est celui que l'appareil a annoté (`key`). Le seul outil qui écrit ; jamais pour un assistant.",
                  proprietes: ["id": .texte("L'identifiant du document."),
                               "key": .texte("La clé du document annoté (IdentiteDocument)."),
                               "block": .texte("Le bloc d'annotations (commentaire md-viewer-annotations).")],
                  requis: ["id", "key", "block"], ecrit: true),
        // 1.7 (Patrick, 8/12/2026 : « On doit pouvoir créer un fichier dans le coffre ») : un
        // appareil relié crée un document dans le coffre du Mac et l'écrit dans son éditeur.
        MCP.Outil("mdviewer_app_new_document", "Nouveau document",
                  "Pour les appareils reliés : un nouveau document dans le coffre du Mac, au mois en cours, avec l'en-tête titre et date (1.7) ; rend son identifiant, son texte et sa date. Jamais pour un assistant.",
                  proprietes: ["title": .texte("Le titre."),
                               "text": .texte("Le texte du document, tiré d'un modèle (facultatif ; sans lui, l'en-tête et le titre)."),
                               "template": .texte("Un modèle du coffre du Mac, par son chemin sous la racine du coffre (facultatif, 1.7, build 266) : le Mac le lit et le remplit ; il passe avant `text`.")],
                  requis: ["title"], ecrit: true),
        // 1.7, build 266 (Patrick, 8/12/2026 : « Je ne vois pas l'option enregistrer comme modèle »
        // — l'appareil client d'un Mac) : un document de l'appareil devient un modèle du coffre du Mac.
        MCP.Outil("mdviewer_app_save_template", "Enregistrer comme modèle",
                  "Pour les appareils reliés : le texte, sans annotations, enregistré dans le dossier « Modèles » du coffre du Mac ; il se propose ensuite dans « Nouveau document », sous « Mes modèles », sur le Mac et sur les appareils reliés (1.7). Rend le nom du modèle. Jamais pour un assistant.",
                  proprietes: ["name": .texte("Le nom du modèle (le nom du document, sans extension)."),
                               "text": .texte("Le texte du document.")],
                  requis: ["name", "text"], ecrit: true),
        MCP.Outil("mdviewer_app_write_document", "Écrire un document",
                  "Pour les appareils reliés : le texte de l'éditeur de l'appareil, à la place de celui d'un document du coffre du Mac, son bloc d'annotations gardé (1.7). Si le fichier a changé depuis la version que l'appareil connaissait (`base`), le texte qu'il remplace est d'abord gardé dans l'historique des versions du Mac. Jamais pour un assistant.",
                  proprietes: ["id": .texte("L'identifiant du document (« coffre:… »)."),
                               "base": .texte("L'empreinte SHA-256 du texte, sans annotations, de la version du Mac que l'appareil connaissait."),
                               "text": .texte("Le texte, sans le bloc d'annotations."),
                               "undo": .texte("Facultatif : l'identifiant de la révision que ce texte annule (« Annuler ce changement » sur l'appareil)."),
                               "assistant": .texte("Facultatif (1.7) : le texte vient d'un assistant de l'Atelier de l'appareil ; son nom, pour la révision. Refusé si ce Mac n'autorise pas ses assistants à modifier les documents."),
                               "reason": .texte("Facultatif, avec `assistant` : la raison qu'il a donnée."),
                               "merge": .booleen("Facultatif (1.7, build 313) : si le fichier a changé depuis `base`, ne rien écrire et rendre `changed: true` avec le texte du Mac (`current`) — l'appareil fusionne les deux versions et renvoie le résultat."),
                               "assistant_undo": .booleen("Facultatif, avec `assistant` : vrai quand ce texte annule la dernière modification de cet assistant (`mdviewer_editor_undo`) ; la révision est alors une annulation.")],
                  requis: ["id", "text"], ecrit: true),
        MCP.Outil("mdviewer_app_rename_by_title", "Nommer un document d'après son titre",
                  "Pour les appareils reliés : un document du coffre du Mac encore nommé « Sans titre » (ou « Untitled ») prend le nom de son titre, comme à la fermeture de l'éditeur du Mac (1.7). Rend son nouvel identifiant. Jamais pour un assistant.",
                  proprietes: ["id": .texte("L'identifiant du document (« coffre:… »).")],
                  requis: ["id"], ecrit: true),
        MCP.Outil("mdviewer_app_trash_document", "Mettre un document à la Corbeille",
                  "Pour les appareils reliés : un document du coffre du Mac, ou un document analysé, mis à la Corbeille du Mac, d'où l'utilisateur peut le reprendre (1.7). Jamais effacé. Jamais pour un assistant.",
                  proprietes: ["id": .texte("L'identifiant du document (« coffre:… » ou « analyse:… »).")],
                  requis: ["id"], ecrit: true),
        MCP.Outil("mdviewer_app_set_entities_tag", "Garder le diagramme des entités",
                  "Pour les appareils reliés : la balise du diagramme des entités (`<!-- okia:entites -->`, 1.6), écrite sous le titre des entités du fichier du Mac. Jamais pour un assistant.",
                  proprietes: ["id": .texte("L'identifiant du document."),
                               "json": .texte("Le contenu de la balise, en JSON.")],
                  requis: ["id", "json"], ecrit: true),
        MCP.Outil("mdviewer_app_set_corrections", "Les corrections d'entités",
                  "Pour les appareils reliés : les corrections d'entités faites sur l'appareil (une autre fiche, un genre, « aucune fiche »…), appliquées à l'analyse du Mac (1.6, build 230). Jamais pour un assistant.",
                  proprietes: ["changes": .texte("Les corrections, en JSON : [{nom, correction}] ; sans correction, elle est oubliée."),
                               "fill": .texte("Vrai : seulement les noms que le Mac n'a pas corrigés.")],
                  requis: ["changes"], ecrit: true),
        MCP.Outil("mdviewer_app_followed", "Les noms suivis",
                  "Pour les appareils reliés : applique leurs demandes (suivre, ne plus suivre) et rend les noms suivis du Mac, avec leurs documents arrivés (1.6, build 223).",
                  proprietes: ["changes": .texte("Les demandes, en JSON : [{id, nom, type, suivre}].")]),
        MCP.Outil("mdviewer_app_ask", "Interroger le coffre",
                  "Pour les appareils reliés : « Interroger le coffre » sur le Mac, avec son modèle ; la réponse et ses sources.",
                  proprietes: ["question": .texte("La question.")], requis: ["question"]),
    ] + outilsPensees

    static func contient(_ nom: String) -> Bool { catalogue.contains { $0.nom == nom } }

    /// Les outils qui écrivent dans le coffre du Mac : refusés quand il est en lecture seule (1.7).
    static let ecrivent: Set<String> = Set(["mdviewer_app_set_annotations", "mdviewer_app_new_document",
                                         "mdviewer_app_save_template", "mdviewer_app_write_document",
                                         "mdviewer_app_rename_by_title", "mdviewer_app_set_entities_tag",
                                         "mdviewer_app_trash_document"]).union(nomsPensees)

    static func executer(_ nom: String, _ a: [String: MCP.Valeur]) async -> (Data, String?) {
        if ecrivent.contains(nom), OutilsMCPCoffre.lectureSeule {
            return (MCP.erreurOutil(OutilsMCPCoffre.refusLectureSeule), nil)
        }
        // 1.7 : un document renommé sur ce Mac (un « Sans titre » qui a pris son titre) : l'appareil
        // qui le connaît sous l'ancien nom écrit, lit ou suit le nouveau (`RenommagesCoffre`). Pas si
        // l'ancien nom désigne de nouveau un document (un nouveau « Sans titre »).
        var a = a
        var demande: String?
        if let id = a["id"]?.texteOuNil, id.hasPrefix("coffre:"), let nouvel = RenommagesCoffre.actuel(id),
           !VaultStore.partage.reports.contains(where: { "coffre:" + $0.id == id }) {
            a["id"] = .texte(nouvel)
            demande = id
        }
        switch nom {
        case "mdviewer_app_info": return (info(), nil)
        case "mdviewer_app_changes": return (await changements(a), nil)
        case "mdviewer_app_texts": return (await textes(ids(a, max: 100)), nil)
        case "mdviewer_app_previews": return (await apercus(ids(a, max: 50)), nil)
        case "mdviewer_app_analysis": return (analyses(ids(a, max: 200)), nil)
        case "mdviewer_app_file":
            guard let id = a["id"]?.texteOuNil else { return (MCP.erreurOutil("Paramètre « id » manquant."), nil) }
            return (await fichier(id), id)
        case "mdviewer_app_watch":
            guard let id = a["id"]?.texteOuNil else { return (MCP.erreurOutil("Paramètre « id » manquant."), nil) }
            return (await dateDuFichier(id), nil)
        case "mdviewer_app_set_annotations":
            guard let id = a["id"]?.texteOuNil, let cle = a["key"]?.texteOuNil, let bloc = a["block"]?.texteOuNil else {
                return (MCP.erreurOutil("Paramètres « id », « key » et « block » requis."), nil)
            }
            return (await ecrireAnnotations(id, cle: cle, bloc: bloc), id)
        case "mdviewer_app_new_document":
            return (await nouveauDocument(a["title"]?.texteOuNil ?? tr("Sans titre"), texte: a["text"]?.texteOuNil,
                                          modele: a["template"]?.texteOuNil), nil)
        case "mdviewer_app_save_template":
            guard let nom = a["name"]?.texteOuNil, let texte = a["text"]?.texteOuNil else {
                return (MCP.erreurOutil("Paramètres « name » et « text » requis."), nil)
            }
            return (await enregistrerModele(nom, texte: texte), nil)
        case "mdviewer_app_write_document":
            guard let id = a["id"]?.texteOuNil, let texte = a["text"]?.texteOuNil else {
                return (MCP.erreurOutil("Paramètres « id » et « text » requis."), nil)
            }
            return (await ecrireDocument(id, base: a["base"]?.texteOuNil, texte: texte, fusion: a["merge"]?.booleenOuNil == true,
                                         annule: a["undo"]?.texteOuNil,
                                         assistant: a["assistant"]?.texteOuNil.map { String($0.prefix(80)) },
                                         raison: a["reason"]?.texteOuNil.map { String($0.prefix(300)) },
                                         annulationAssistant: a["assistant_undo"]?.booleenOuNil == true), id)
        case "mdviewer_app_rename_by_title":
            guard let id = a["id"]?.texteOuNil else { return (MCP.erreurOutil("Paramètre « id » manquant."), nil) }
            return (await renommerSelonTitre(id, demande: demande), id)
        case "mdviewer_app_trash_document":
            guard let id = a["id"]?.texteOuNil else { return (MCP.erreurOutil("Paramètre « id » manquant."), nil) }
            return (await mettreALaCorbeille(id), id)
        case "mdviewer_app_set_entities_tag":
            guard let id = a["id"]?.texteOuNil, let json = a["json"]?.texteOuNil else {
                return (MCP.erreurOutil("Paramètres « id » et « json » requis."), nil)
            }
            return (await ecrireBalise(id, json: json), id)
        // 1.7 : les Pensées du coffre du Mac.
        #if DEBUG
        // Essai : un Mac d'avant les Pensées (`OKIA_ESSAI_MAC_SANS_PENSEES=1`), pour voir l'appareil
        // relié garder ses pensées en attente au lieu de les perdre.
        // (Un seul motif : le `where` d'un `case a, b, c where …` ne garde que le dernier.)
        case let n where n.hasPrefix("mdviewer_app_") && n.contains("thought")
            && ProcessInfo.processInfo.environment["OKIA_ESSAI_MAC_SANS_PENSEES"] == "1":
            return (MCP.erreurOutil("Outil inconnu : \(nom)"), nil)
        #endif
        case "mdviewer_app_thoughts": return (await pensees(), nil)
        case "mdviewer_app_new_thought": return (await nouvellePensee(a), nil)
        case "mdviewer_app_write_thought": return (await reecrirePensee(a), a["path"]?.texteOuNil)
        case "mdviewer_app_followed": return (nomsSuivis(a), nil)
        case "mdviewer_app_set_corrections": return (corrections(a), nil)
        case "mdviewer_app_ask":
            guard let q = a["question"]?.texteOuNil, !q.trimmingCharacters(in: .whitespaces).isEmpty else {
                return (MCP.erreurOutil("Paramètre « question » manquant."), nil)
            }
            return (await interroger(q), nil)
        default: return (MCP.erreurOutil("Outil inconnu : \(nom)"), nil)
        }
    }

    private static func ids(_ a: [String: MCP.Valeur], max: Int) -> [String] {
        let brut = a["ids"]?.texteOuNil ?? ""
        return Array(brut.split(whereSeparator: \.isNewline).map(String.init).filter { !$0.isEmpty }.prefix(max))
    }

    /// L'identifiant de l'analyse des entités : celui du rapport (« <dossier>/<nom> »), sans le
    /// préfixe de la recherche.
    static func idAnalyse(_ id: String) -> String {
        id.hasPrefix("coffre:") ? String(id.dropFirst("coffre:".count)) : id
    }

    // MARK: - Les outils

    /// Les noms suivis vivent sur le Mac : les demandes de l'appareil, puis la liste.
    private static func nomsSuivis(_ a: [String: MCP.Valeur]) -> Data {
        let suivis = NomsSuivis.partage
        var ignores: [String] = []
        if let brut = a["changes"]?.texteOuNil, let d = brut.data(using: .utf8),
           let demandes = try? JSONDecoder().decode([NomsSuivis.Demande].self, from: d), !demandes.isEmpty {
            ignores = suivis.appliquer(demandes, analyse: AnalyseCoffre.partage)
        }
        let liste = (try? JSONEncoder().encode(suivis.suivis)).flatMap { try? JSONSerialization.jsonObject(with: $0) } ?? []
        var r: [String: Any] = ["followed": liste]
        if !ignores.isEmpty { r["ignored"] = ignores }
        return MCP.contenuAppareil(r)
    }

    /// Les corrections d'un appareil relié : posées, puis l'analyse du coffre se refait avec elles.
    private static func corrections(_ a: [String: MCP.Valeur]) -> Data {
        guard let brut = a["changes"]?.texteOuNil, let d = brut.data(using: .utf8),
              let liste = try? JSONDecoder().decode([CorrectionTransmise].self, from: d) else {
            return MCP.erreurOutil("Paramètre « changes » illisible.")
        }
        let completer = a["fill"]?.booleenOuNil == true || a["fill"]?.texteOuNil == "true" || a["fill"]?.entierOuNil == 1
        CorrectionsEntites.partage.poser(liste, completer: completer)
        AnalyseCoffre.partage.rassembler()
        return MCP.contenuAppareil(["applied": liste.count])
    }

    private static func info() -> Data {
        MCP.contenuAppareil([
            "protocol": versionProtocole,
            "analyzer": AnalyseCoffre.versionAnalyseur,
            "app_version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
            "mac": AppareilsRelies.nomDeCeMac,
            "documents": RechercheCoffre.partage.documents.count,
        ])
    }

    /// Ce qui a changé depuis la dernière mise à jour que l'appareil connaît (Patrick, 30/11/2026 :
    /// « renseigner le client de la dernière date et heure de mise à jour dans le serveur pour aller
    /// prendre les dernières modifications »).
    ///
    /// - `state` : l'empreinte des identifiants et de leurs dates ; la même, rien n'a changé.
    /// - `updated_at` : la date et l'heure de la dernière mise à jour du coffre sur le Mac (la plus
    ///   récente modification ou analyse) ; avec `since`, seuls les documents modifiés ou analysés
    ///   après cette heure sont rendus.
    /// - `ids_hash` : l'empreinte de la liste des identifiants ; différente de celle de l'appareil,
    ///   il demande `all_ids` (des documents ont disparu, ou un fichier copié garde une date
    ///   ancienne), puis les fiches qui lui manquent par `ids`.
    private static func changements(_ a: [String: MCP.Valeur]) async -> Data {
        let recherche = RechercheCoffre.partage
        // La liste du coffre au rythme du veilleur (5 s, 60 s sur un partage réseau), puis ce qui
        // vient de changer, sans faire attendre l'appareil.
        // 1.7, `refresh` — le bouton ↻ de l'appareil (Patrick, 12/12/2026 : « forcer le
        // rafraîchissement du coffre sur le serveur et ensuite sur le client ») : le Mac relit son
        // coffre tout de suite, même un partage réseau relu il y a peu, et laisse à sa base le
        // temps de lire ce qui a changé avant de répondre. Un Mac d'avant ignore l'option.
        let force = a["refresh"]?.booleenOuNil == true
        await listeAJour(force: force)
        if force {
            // Une lecture déjà en cours : la relecture forcée la suit (`rafraichirEnArrierePlan`),
            // sans qu'on l'attende — on attend donc la fin des deux, 20 s au plus.
            let limite = Date().addingTimeInterval(20)
            while VaultStore.partage.enLecture, Date() < limite { try? await Task.sleep(for: .milliseconds(100)) }
        }
        await recherche.aJour(secondes: force ? 20 : 2)
        let index = AnalyseCoffre.partage.index
        let fiches = recherche.documents.values.sorted { $0.id < $1.id }
        // ⛔ **Un coffre qui ne se lit pas n'est pas un coffre vide.** Le Mac qui vient de se
        //    lancer (sa liste pas encore chargée), un disque externe absent, un partage
        //    déconnecté : rendre zéro document faisait tout effacer à l'appareil (Patrick,
        //    30/11/2026 : « je ne vois plus les fichiers du serveur »). On dit « pas prêt », et
        //    l'appareil garde ce qu'il a.
        let vault = VaultStore.partage
        if vault.injoignable || (fiches.isEmpty && (!vault.hasFolder || recherche.etat != .pret || vault.enLecture)) {
            return MCP.contenuAppareil(["state": "unavailable", "mac": AppareilsRelies.nomDeCeMac,
                                        "app_version": ServeurMCPCoffre.versionApp,
                                        "reason": vault.injoignable ? "unreachable" : (vault.hasFolder ? "loading" : "no_vault")])
        }
        var lignes = ""
        var majLe = 0.0
        var tous: [(fiche: RechercheCoffre.Fiche, analyse: Double)] = []
        for f in fiches {
            let analyse = index[idAnalyse(f.id)]?.analyseLe?.timeIntervalSince1970 ?? 0
            lignes += "\(f.id)|\(f.modifie.timeIntervalSince1970)|\(analyse)\n"
            majLe = max(majLe, f.modifie.timeIntervalSince1970, analyse)
            tous.append((f, analyse))
        }
        func fiche(_ x: (fiche: RechercheCoffre.Fiche, analyse: Double)) -> [String: Any] {
            ["id": x.fiche.id, "source": x.fiche.source.rawValue, "title": x.fiche.titre,
             "date": x.fiche.date.timeIntervalSince1970, "modified": x.fiche.modifie.timeIntervalSince1970,
             "analyzed": x.analyse]
        }
        let etat = empreinte(lignes)
        // 1.7 : `assistants_edit` — l'Atelier d'un Mac client s'y tient (les assistants peuvent-ils écrire ?).
        var r: [String: Any] = ["state": etat, "updated_at": majLe, "read_only": OutilsMCPCoffre.lectureSeule,
                                "assistants_edit": UserDefaults.standard.bool(forKey: OutilsMCPCoffre.cleModificationDocuments), "protection": ProtectionAssistants.reglagesPourAppareils, "ids_hash": empreinte(ids: fiches.map(\.id)),
                                "mac": AppareilsRelies.nomDeCeMac,
                                // 1.6 (build 238) : « 1.6 (238) », montré sur l'appareil relié.
                                "app_version": ServeurMCPCoffre.versionApp,
                                // 1.6 : le coffre auquel l'appareil rattache ses marques de lecture.
                                "reading_spaces": LecturesCoffre.partage.espacesPourLesAppareils(),
                                // 1.7 : la datation des documents par leur en-tête, faite sur tout le
                                // coffre — l'appareil reprend alors toutes les fiches (`dateDuDocument`).
                                "dates": UserDefaults.standard.integer(forKey: RechercheCoffre.cleDates)]
        // 1.7 : les documents renommés depuis 30 jours (ancien → nouvel identifiant).
        let renommes = RenommagesCoffre.pourLesAppareils(existants: Set(fiches.map(\.id)))
        if !renommes.isEmpty { r["renamed"] = renommes }
        if a["all_ids"]?.booleenOuNil == true {
            r["ids"] = fiches.map(\.id)
        } else if let demandes = a["ids"]?.texteOuNil {
            let voulus = Set(demandes.split(whereSeparator: \.isNewline).map(String.init))
            r["documents"] = tous.filter { voulus.contains($0.fiche.id) }.map(fiche)
        } else if a["state"]?.texteOuNil == etat {
            r["unchanged"] = true
        } else {
            let depuis = a["since"].flatMap { v -> Double? in if case .nombre(let n) = v { return n }; return nil } ?? 0
            // Une seconde de marge : deux modifications dans la même seconde ne se perdent pas.
            r["documents"] = tous.filter { max($0.fiche.modifie.timeIntervalSince1970, $0.analyse) > depuis - 1 }.map(fiche)
        }
        if case .lecture(let fait, let total) = recherche.etat { r["reading"] = ["done": fait, "total": total] }
        return MCP.contenuAppareil(r)
    }

    nonisolated static func empreinte(_ texte: String) -> String {
        SHA256.hash(data: Data(texte.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    /// L'empreinte d'une liste d'identifiants (triés), la même sur le Mac et l'appareil.
    nonisolated static func empreinte(ids: [String]) -> String {
        empreinte(ids.sorted().joined(separator: "\n"))
    }

    /// La liste du coffre relue si elle date (comme `AnalyseCoffre.bilan`).
    private static func listeAJour(force: Bool = false) async {
        let vault = VaultStore.partage
        let age = Date().timeIntervalSince(vault.derniereLecture)
        if force || age > (vault.reseau ? 60 : 5) { await vault.rafraichirEnArrierePlan(forcee: force) }
    }

    private static func textes(_ ids: [String]) async -> Data {
        let docs = await RechercheCoffre.partage.charger(ids)
        return MCP.contenuAppareil(["texts": docs.map { ["id": $0.id, "text": $0.texte, "modified": $0.modifie.timeIntervalSince1970] }])
    }

    private static func apercus(_ ids: [String]) async -> Data {
        let lignes = await Task.detached(priority: .userInitiated) { () -> [[String: Any]] in
            ids.compactMap { id -> [String: Any]? in
                guard let a = BaseCoffre.partage.apercu(id: id) else { return nil }
                var o: [String: Any] = ["id": id, "modified": a.modif, "title": a.titre, "excerpt": a.extrait]
                if let v = a.origine { o["origin"] = v }
                if let v = a.cle { o["key"] = v }
                if let v = a.cleAncienne { o["old_key"] = v }
                if let c = a.cadre { o["focus"] = [Double(c.x), Double(c.y)] }
                if let f = a.forme { o["form"] = f }
                if let i = a.image { o["image"] = i.base64EncodedString() }
                return o
            }
        }.value
        return MCP.contenuAppareil(["previews": lignes])
    }

    private static func analyses(_ ids: [String]) -> Data {
        let index = AnalyseCoffre.partage.index
        let enc = JSONEncoder()
        let lignes: [[String: Any]] = ids.compactMap { id in
            guard let d = index[idAnalyse(id)], let data = try? enc.encode(d),
                  let objet = try? JSONSerialization.jsonObject(with: data) else { return nil }
            return ["id": id, "analysis": objet]
        }
        return MCP.contenuAppareil(["analyses": lignes])
    }

    /// Le fichier d'un document que le coffre liste, et le dossier qui en détient l'accès. Un
    /// document tout juste arrivé : la liste du coffre est relue une fois.
    private static func emplacement(_ id: String) async -> (url: URL, racine: URL)? {
        let vault = VaultStore.partage
        if id.hasPrefix("analyse:") {
            guard let u = RechercheCoffre.urlAnalyse(id) else { return nil }
            return (u, RangementDocuments.dossierAnalyses())
        }
        if !vault.reports.contains(where: { "coffre:" + $0.id == id }) { await listeAJour(force: true) }
        guard let r = vault.reports.first(where: { "coffre:" + $0.id == id }), let base = await vault.racineHorsFil() else { return nil }
        return (r.url(dans: base), base)
    }

    /// Les annotations d'un appareil client (Patrick, 30/11/2026 : « Envoyées au Mac ») : écrites
    /// dans le fichier si son texte est celui que l'appareil a annoté ; sinon rien, et l'appareil
    /// reçoit la nouvelle version à sa prochaine ouverture. Le bloc est relu puis réécrit par l'app.
    private static func ecrireAnnotations(_ id: String, cle: String, bloc texteBloc: String) async -> Data {
        guard let bloc = AnnotationsIntegrees.blocRecu(texteBloc) else { return MCP.erreurOutil("Bloc d'annotations illisible.") }
        guard let (url, racine) = await emplacement(id) else { return MCP.erreurOutil("Document inconnu.") }
        let r = await Task.detached(priority: .userInitiated) { () -> [String: Any] in
            let acces = racine.startAccessingSecurityScopedResource()
            defer { if acces { racine.stopAccessingSecurityScopedResource() } }
            var resultat: [String: Any] = ["written": false]
            var erreur: NSError?
            NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &erreur) { cible in
                guard let donnees = try? Data(contentsOf: cible), let texte = String(data: donnees, encoding: .utf8) else {
                    resultat["reason"] = "unreadable"; return
                }
                guard IdentiteDocument.cle(fichier: url, octets: donnees) == cle else { resultat["reason"] = "changed"; return }
                guard let nouveau = AnnotationsIntegrees.remplacer(texte, par: bloc) else { resultat["reason"] = "unreadable"; return }
                if nouveau != texte {
                    do { try nouveau.write(to: cible, atomically: true, encoding: .utf8) } catch { resultat["reason"] = "write"; return }
                }
                resultat["written"] = true
            }
            // La date lue sur le disque : `resourceValues` rendait celle d'avant l'écriture (mise en
            // cache par l'URL), et l'appareil retéléchargeait le document pour rien.
            if resultat["written"] as? Bool == true,
               let m = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date {
                resultat["modified"] = m.timeIntervalSince1970
            }
            return resultat
        }.value
        return MCP.contenuAppareil(r)
    }

    /// 1.7 : un nouveau document dans le coffre, pour un appareil relié — comme « Nouveau document »
    /// sur le Mac (`EditionDocument.creerDansCoffre`). Son identifiant est celui que la liste lui
    /// donnera (« coffre:<dossier>/<nom> ») : la liste est relue tout de suite.
    private static func nouveauDocument(_ titre: String, texte: String? = nil, modele: String? = nil) async -> Data {
        let r = await Task.detached(priority: .userInitiated) { () -> Result<[String: Any], Error> in
            Result {
                // Un modèle du coffre du Mac (build 266) : lu et rempli ici, comme « Nouveau document »
                // sur le Mac ; illisible, le texte que l'appareil a envoyé.
                var contenu = texte
                if let modele, let lu = try? ModeleDocument.texteDuCoffre(modele, titre: titre) { contenu = lu }
                let u = try EditionDocument.creerDansCoffre(titre: titre, texte: contenu)
                guard let racine = RangementDocuments.racineCoffre() else { throw RangementDocuments.ErreurCoffre.aucun }
                let acces = racine.startAccessingSecurityScopedResource()
                defer { if acces { racine.stopAccessingSecurityScopedResource() } }
                let base = racine.standardizedFileURL.resolvingSymlinksInPath().path
                let chemin = u.standardizedFileURL.resolvingSymlinksInPath().path
                guard chemin.hasPrefix(base + "/") else { throw RangementDocuments.ErreurCoffre.injoignable }
                let relatif = String(chemin.dropFirst(base.count + 1))
                let dossier = (relatif as NSString).deletingLastPathComponent
                var reponse: [String: Any] = ["id": "coffre:" + dossier + "/" + u.lastPathComponent,
                                              "markdown": try String(contentsOf: u, encoding: .utf8)]
                if let m = (try? FileManager.default.attributesOfItem(atPath: u.path))?[.modificationDate] as? Date {
                    reponse["modified"] = m.timeIntervalSince1970
                }
                return reponse
            }
        }.value
        switch r {
        case .failure(let e): return MCP.erreurOutil(e.localizedDescription)
        case .success(let reponse):
            await listeAJour(force: true)
            return MCP.contenuAppareil(reponse)
        }
    }

    /// 1.7, build 266 : « Enregistrer comme modèle » depuis un appareil relié — le modèle va dans le
    /// dossier « Modèles » du coffre du Mac (`EditionDocument.enregistrerCommeModele`), et la liste
    /// est relue : il revient aux appareils avec les autres documents.
    private static func enregistrerModele(_ nom: String, texte: String) async -> Data {
        let dossier = tr("Modèles")
        let r = await Task.detached(priority: .userInitiated) { () -> Result<URL, Error> in
            Result { try EditionDocument.enregistrerCommeModele(texte: texte, nom: nom, dossierModeles: dossier) }
        }.value
        switch r {
        case .failure(let e): return MCP.erreurOutil(e.localizedDescription)
        case .success(let u):
            VaultStore.partage.refresh()
            await listeAJour(force: true)
            return MCP.contenuAppareil(["name": u.deletingPathExtension().lastPathComponent, "folder": dossier])
        }
    }

    /// 1.7 : le texte écrit dans l'éditeur d'un appareil relié, à la place de celui du fichier — son
    /// bloc d'annotations gardé, comme l'éditeur du Mac (`SessionEdition`). Le dernier qui écrit
    /// l'emporte ; si le fichier avait changé depuis la version que l'appareil connaissait (`base`),
    /// le texte remplacé est gardé dans l'historique des versions du Mac : rien ne se perd.
    private static func ecrireDocument(_ id: String, base: String?, texte: String, fusion: Bool = false, annule: String? = nil,
                                       assistant: String? = nil, raison: String? = nil, annulationAssistant: Bool = false) async -> Data {
        guard id.hasPrefix("coffre:") else { return MCP.erreurOutil("Seul un document du coffre s'écrit.") }
        // 1.7 — l'écriture d'un assistant, par l'Atelier d'un Mac client : les règles des assistants
        // de CE Mac valent, pas les droits de l'appareil (le jeton d'un appareil en a davantage).
        if assistant != nil, !OutilsMCPCoffre.modificationAutorisee {
            return MCP.erreurOutil("Les assistants n'ont pas le droit de modifier les documents de ce Mac : rien n'a été écrit.")
        }
        guard let (url, racine) = await emplacement(id) else { return MCP.erreurOutil("Document inconnu.") }
        // « Claude (MacBook de Patrick) » : l'assistant, et l'appareil par lequel il a écrit.
        let appareil = AuteurEcriture.nom
        let auteur = assistant.map { a in appareil.map { "\(SessionEdition.nomCourt(a)) (\($0))" } ?? SessionEdition.nomCourt(a) } ?? appareil
        // 1.7 (Atelier) : le document est ouvert dans l'éditeur du Mac — ce qui vient d'y être tapé
        // s'enregistre d'abord, puis l'éditeur reprend le texte de l'appareil, en direct.
        let ouverte = SessionEdition.ouverte(pour: url)
        if let ouverte { await ouverte.enregistrer() }
        let r = await Task.detached(priority: .userInitiated) { () -> [String: Any] in
            let acces = racine.startAccessingSecurityScopedResource()
            defer { if acces { racine.stopAccessingSecurityScopedResource() } }
            var resultat: [String: Any] = ["written": false]
            var erreur: NSError?
            NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &erreur) { cible in
                if let octets = try? Data(contentsOf: cible) {
                    let actuel = AnnotationsIntegrees.sans(MarkdownLoader.decode(octets))
                    if SessionEdition.memeTexte(actuel, texte) {
                        resultat["written"] = true
                        if let j = RevisionsDocument.brut(MarkdownLoader.decode(octets)) { resultat["revisions"] = j }
                        return
                    }
                    // 1.7, build 313 — Le fichier a changé depuis la version que l'appareil connaissait
                    // (écrit ici, ou par un autre appareil) : l'appareil qui sait fusionner reçoit le
                    // texte du Mac, garde les changements des deux côtés, et renvoie le résultat
                    // (Patrick, 14/12/2026 : le même document modifié depuis le Mac, l'iPhone et l'iPad).
                    // L'écriture d'un assistant de l'Atelier aussi (15/12/2026, essai « course-atelier-
                    // client ») : elle partait d'une version dépassée et remplaçait celle du Mac — ses
                    // changements écrits entre-temps ne restaient que dans l'historique des versions.
                    if fusion, let base, !HistoriqueEdition.correspond(base, actuel) {
                        resultat["changed"] = true
                        resultat["current"] = actuel
                        return
                    }
                    if let base, !HistoriqueEdition.correspond(base, actuel) {
                        HistoriqueEdition.garder(actuel, pour: url, sorte: .remplacee, auteur: auteur)
                        resultat["replaced"] = true
                    } else if assistant != nil {
                        // L'écriture d'un assistant : toujours gardée, comme sur ce Mac.
                        HistoriqueEdition.garder(actuel, pour: url, sorte: .assistant, auteur: auteur)
                    } else {
                        // 1.7 : le texte d'avant l'écriture d'un appareil, avec son nom — au plus
                        // une version toutes les cinq minutes par appareil (il écrit à chaque frappe).
                        HistoriqueEdition.garderSiEcart(actuel, pour: url, sorte: .appareil, auteur: auteur)
                    }
                }
                // 1.7 : une séance d'écriture de l'appareil (ou son annulation d'un changement), dans
                // les révisions du document ; le journal repart à l'appareil, pour sa copie.
                let revision = annule.map { RevisionsDocument.Nouvelle(qui: .appareil, nom: auteur, geste: .annulation, annule: $0) }
                    // L'annulation d'un assistant de l'Atelier se nomme comme celle d'un assistant d'ici.
                    ?? (assistant != nil ? RevisionsDocument.Nouvelle(qui: .assistant, nom: auteur, geste: annulationAssistant ? .annulation : .retouche,
                                                                      raison: raison, passages: true)
                                         : RevisionsDocument.Nouvelle(qui: .appareil, nom: auteur, geste: .ecriture))
                let avecBloc = AnnotationsIntegrees.reporter(texte, depuis: cible, revision: revision)
                do { try avecBloc.write(to: cible, atomically: true, encoding: .utf8) } catch { resultat["reason"] = "write"; return }
                resultat["written"] = true
                if let j = RevisionsDocument.brut(avecBloc) { resultat["revisions"] = j }
            }
            if resultat["written"] as? Bool == true,
               let m = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date {
                resultat["modified"] = m.timeIntervalSince1970
            }
            return resultat
        }.value
        if let ouverte, r["written"] as? Bool == true {
            ouverte.reprendreEcritureAssistant(AnnotationsIntegrees.sans(texte), numero: OrdreEcritures.suivant(), auteur: auteur)
        }
        return MCP.contenuAppareil(r)
    }

    /// 1.7 : un « Sans titre » écrit depuis un appareil relié prend le nom de son titre, sur le Mac
    /// qui garde le fichier (Patrick, 8/12/2026 : « Je vois toujours sans titre alors qu'il y en a
    /// un » — le renommage ne se faisait qu'à la fermeture de l'éditeur du Mac). Même règle
    /// (`EditionDocument.renommerSelonTitre`) : un nom choisi n'est jamais touché.
    private static func renommerSelonTitre(_ id: String, demande: String? = nil) async -> Data {
        guard id.hasPrefix("coffre:") else { return MCP.erreurOutil("Seul un document du coffre se renomme.") }
        guard let (url, racine) = await emplacement(id) else { return MCP.erreurOutil("Document inconnu.") }
        let defaut = tr("Sans titre")
        let r = await Task.detached(priority: .userInitiated) { () -> [String: Any] in
            let acces = racine.startAccessingSecurityScopedResource()
            defer { if acces { racine.stopAccessingSecurityScopedResource() } }
            guard let octets = try? Data(contentsOf: url),
                  let cible = EditionDocument.renommerSelonTitre(url, texte: MarkdownLoader.decode(octets), defaut: defaut)
            else { return ["renamed": false] }
            let dossier = (String(id.dropFirst("coffre:".count)) as NSString).deletingLastPathComponent
            var reponse: [String: Any] = ["renamed": true,
                                          "id": "coffre:" + (dossier.hasSuffix("/") ? dossier : dossier + "/") + cible.lastPathComponent]
            if let m = (try? FileManager.default.attributesOfItem(atPath: cible.path))?[.modificationDate] as? Date {
                reponse["modified"] = m.timeIntervalSince1970
            }
            reponse["from"] = url.path
            reponse["to"] = cible.path
            return reponse
        }.value
        if r["renamed"] as? Bool == true, let de = r["from"] as? String, let a = r["to"] as? String {
            if let nouvel = r["id"] as? String { RenommagesCoffre.noter(de: id, vers: nouvel) }
            // Les récents du Mac suivent, s'il l'avait ouvert.
            let avant = URL(fileURLWithPath: de)
            if RecentFilesStore.partage.contient(url: avant) {
                RecentFilesStore.partage.retirer(url: avant)
                RecentFilesStore.partage.add(url: URL(fileURLWithPath: a))
            }
            VaultStore.partage.refresh()
            await listeAJour(force: true)
        }
        var reponse = r
        reponse["from"] = nil; reponse["to"] = nil
        // 1.7 : demandé sous l'ancien nom d'un document déjà renommé : l'appareil apprend le nouveau.
        if r["renamed"] as? Bool != true, let demande, demande != id {
            reponse = ["renamed": true, "id": id]
            if let (url, _) = await emplacement(id),
               let m = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date {
                reponse["modified"] = m.timeIntervalSince1970
            }
        }
        return MCP.contenuAppareil(reponse)
    }

    /// Un document supprimé depuis un appareil relié (1.7, Patrick, 12/12/2026 : « depuis un client
    /// on peut effacer un fichier sur un serveur : il ira dans la corbeille du serveur »). La
    /// Corbeille du Mac, jamais un effacement ; puis la liste relue, que les appareils reprennent.
    private static func mettreALaCorbeille(_ id: String) async -> Data {
        guard let (url, racine) = await emplacement(id) else { return MCP.erreurOutil("Document inconnu.") }
        let echec = await Task.detached(priority: .userInitiated) { () -> String? in
            let acces = racine.startAccessingSecurityScopedResource()
            defer { if acces { racine.stopAccessingSecurityScopedResource() } }
            do { try SuppressionDocument.mettreALaCorbeille(url); return nil } catch { return error.localizedDescription }
        }.value
        if let echec {
            return MCP.erreurOutil("Le document n'a pas pu être mis à la Corbeille du Mac (\(echec)) : il est toujours là.")
        }
        RecentFilesStore.partage.retirer(url: url)
        VaultStore.partage.refresh()
        if id.hasPrefix("analyse:") { RechercheCoffre.partage.indexerSpotlight() }
        await listeAJour(force: true)
        return MCP.contenuAppareil(["trashed": true, "id": id])
    }

    /// La balise du diagramme des entités d'un appareil client (Patrick, 6/12/2026 : « il ne faudra
    /// pas oublier de sauvegarder le document aussi depuis le client en mode client serveur ») :
    /// écrite sous le titre des entités du fichier, comme le ferait le Mac lui-même (`BaliseEntites`).
    /// Rien à changer — la même balise, pas de section des entités — : rien n'est écrit.
    private static func ecrireBalise(_ id: String, json: String) async -> Data {
        guard let d = json.data(using: .utf8), (try? JSONSerialization.jsonObject(with: d)) is [String: Any] else {
            return MCP.erreurOutil("Balise illisible.")
        }
        guard let (url, racine) = await emplacement(id) else { return MCP.erreurOutil("Document inconnu.") }
        let r = await Task.detached(priority: .userInitiated) { () -> [String: Any] in
            let acces = racine.startAccessingSecurityScopedResource()
            defer { if acces { racine.stopAccessingSecurityScopedResource() } }
            var resultat: [String: Any] = ["written": false]
            var erreur: NSError?
            NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &erreur) { cible in
                guard let donnees = try? Data(contentsOf: cible), let texte = String(data: donnees, encoding: .utf8) else {
                    resultat["reason"] = "unreadable"; return
                }
                guard let nouveau = BaliseEntites.avec(json, dans: texte) else { resultat["reason"] = "unchanged"; return }
                do { try nouveau.write(to: cible, atomically: true, encoding: .utf8) } catch { resultat["reason"] = "write"; return }
                resultat["written"] = true
            }
            if resultat["written"] as? Bool == true,
               let m = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date {
                resultat["modified"] = m.timeIntervalSince1970
            }
            return resultat
        }.value
        return MCP.contenuAppareil(r)
    }

    /// Le fichier et ses images voisines. Seuls les documents que le coffre liste se lisent, et une
    /// image ne sort pas du dossier du coffre (ni `..`, ni chemin absolu).
    private static func fichier(_ id: String) async -> Data {
        guard let (url, racine) = await emplacement(id) else { return MCP.erreurOutil("Document inconnu.") }
        let lu = await Task.detached(priority: .userInitiated) { () -> [String: Any]? in
            let acces = racine.startAccessingSecurityScopedResource()
            defer { if acces { racine.stopAccessingSecurityScopedResource() } }
            guard let donnees = try? Data(contentsOf: url), let texte = String(data: donnees, encoding: .utf8) else { return nil }
            let modifie = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
            var images: [[String: Any]] = []
            var total = 0
            let dossier = url.deletingLastPathComponent().standardizedFileURL
            let racinePath = racine.standardizedFileURL.path
            for chemin in imagesVoisines(texte) {
                let cible = dossier.appendingPathComponent(chemin).standardizedFileURL
                guard cible.path.hasPrefix(racinePath + "/"),
                      let d = try? Data(contentsOf: cible), total + d.count <= 25_000_000 else { continue }
                total += d.count
                images.append(["path": chemin, "data": d.base64EncodedString()])
            }
            return ["id": id, "markdown": texte, "modified": modifie.timeIntervalSince1970, "images": images]
        }.value
        guard let lu else { return MCP.erreurOutil("Le fichier ne se lit pas sur le Mac.") }
        return MCP.contenuAppareil(lu)
    }

    /// 1.7 — La date du fichier, lue sur le disque à chaque question : la liste du coffre ne se relit
    /// qu'au rythme du veilleur (5 s), trop lent pour suivre quelqu'un qui écrit (Patrick,
    /// 14/12/2026 : « tu intensifies le refresh »).
    private static func dateDuFichier(_ id: String) async -> Data {
        guard let (url, racine) = await emplacement(id) else { return MCP.erreurOutil("Document inconnu.") }
        let modifie = await Task.detached(priority: .userInitiated) { () -> Double? in
            let acces = racine.startAccessingSecurityScopedResource()
            defer { if acces { racine.stopAccessingSecurityScopedResource() } }
            var u = url
            u.removeAllCachedResourceValues()
            return (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate?.timeIntervalSince1970
        }.value
        guard let modifie else { return MCP.erreurOutil("Le fichier ne se lit pas sur le Mac.") }
        return MCP.contenuAppareil(["id": id, "modified": modifie])
    }

    /// Les images que le document cite par un chemin relatif : `![](…)`, `<img src="…">`, et les
    /// définitions `[ref]: …`. Ni les adresses web, ni les images embarquées.
    nonisolated static func imagesVoisines(_ texte: String) -> [String] {
        let motifs = [#"!\[[^\]\n]*\]\(\s*<?([^)\s>]+)>?"#, #"<img\b[^>]*\bsrc="([^"]+)""#,
                      #"(?m)^\s{0,3}\[[^\]\n]+\]:\s*<?([^\s>]+)>?"#]
        let ns = texte as NSString
        var vus = Set<String>()
        var r: [String] = []
        for m in motifs {
            guard let re = try? NSRegularExpression(pattern: m) else { continue }
            for x in re.matches(in: texte, range: NSRange(location: 0, length: ns.length)) {
                var v = ns.substring(with: x.range(at: 1))
                let bas = v.lowercased()
                guard !bas.hasPrefix("http:"), !bas.hasPrefix("https:"), !bas.hasPrefix("data:"),
                      !bas.hasPrefix("/"), !v.contains("..") else { continue }
                v = v.removingPercentEncoding ?? v
                let ext = (v as NSString).pathExtension.lowercased()
                guard ["png", "jpg", "jpeg", "gif", "webp", "heic", "svg", "tif", "tiff", "bmp"].contains(ext) else { continue }
                if vus.insert(v).inserted { r.append(v) }
            }
        }
        return r
    }

    private static func interroger(_ question: String) async -> Data {
        let moteur = InterrogerCoffre()
        await moteur.executer(question.trimmingCharacters(in: .whitespacesAndNewlines))
        let sources: [[String: Any]] = moteur.sources.map {
            ["number": $0.numero, "id": $0.id, "title": $0.titre,
             "date": $0.date.timeIntervalSince1970, "find": $0.aChercher, "passage": $0.passage]
        }
        switch moteur.etat {
        case .reponse: return MCP.contenuAppareil(["state": "answer", "answer": moteur.reponse ?? "", "sources": sources])
        case .rien: return MCP.contenuAppareil(["state": "nothing"])
        case .echec(let m): return MCP.contenuAppareil(["state": "failed", "message": m])
        default: return MCP.contenuAppareil(["state": "failed", "message": "La réponse n'a pas pu être générée."])
        }
    }
}
