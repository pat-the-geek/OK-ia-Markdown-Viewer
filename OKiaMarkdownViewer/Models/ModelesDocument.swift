import Foundation

// 1.7 — Partir d'un modèle (TACHES-1.7.md, point 2 ; Patrick, 8/12/2026 : « Les modèles »).
// « Nouveau document » propose un document vide et cinq modèles livrés avec l'app (compte rendu de
// réunion, contact (16/12/2026), fiche de lecture, note de veille à la manière de fornews, diaporama, diaporama de
// rapport), écrits dans la langue de l'app ; puis les modèles de l'utilisateur : tout document rangé
// dans un dossier « Modèles » du coffre (ou « Templates », celui d'Obsidian). Le document créé est
// un fichier Markdown ordinaire, rangé comme avant : au mois en cours du coffre, ou ailleurs.
//
// Un modèle à soi peut porter les variables du module Modèles d'Obsidian : {{title}}, {{date}},
// {{time}} (et {{titre}}, {{heure}}) ; son en-tête `titre` / `date` prend le titre et le jour du
// nouveau document.

struct ModeleDocument: Identifiable, Hashable, Sendable {
    enum Sorte: Hashable, Sendable {
        case vide, compteRendu, ficheLecture, veille, diaporama, rapport
        /// Une personne : des champs de formulaire à remplir (Patrick, 16/12/2026).
        case contact
        /// Un prompt bâti sur les conseils publiés par Anthropic et OpenAI (`PromptDocument`).
        case prompt
        /// Un document du dossier « Modèles » du coffre, par son chemin sous la racine du coffre.
        case coffre(String)
    }
    let sorte: Sorte
    let nom: String
    let icone: String

    var id: String {
        if case .coffre(let chemin) = sorte { return "coffre:" + chemin }
        return nom
    }

    static var vide: ModeleDocument { ModeleDocument(sorte: .vide, nom: tr("Document vide"), icone: "doc") }

    /// Le document vide et les cinq modèles livrés, dans la langue de l'app.
    static var livres: [ModeleDocument] {
        [vide,
         ModeleDocument(sorte: .compteRendu, nom: tr("Compte rendu de réunion"), icone: "person.3"),
         ModeleDocument(sorte: .contact, nom: tr("Contact"), icone: "person.crop.circle"),
         ModeleDocument(sorte: .ficheLecture, nom: tr("Fiche de lecture"), icone: "book"),
         ModeleDocument(sorte: .veille, nom: tr("Note de veille"), icone: "newspaper"),
         ModeleDocument(sorte: .diaporama, nom: tr("Diaporama"), icone: "rectangle.on.rectangle"),
         ModeleDocument(sorte: .rapport, nom: tr("Diaporama de rapport"), icone: "chart.bar.doc.horizontal"),
         ModeleDocument(sorte: .prompt, nom: tr("Prompt"), icone: "text.bubble")]
    }

    /// Les dossiers reconnus comme dossiers de modèles, à n'importe quel niveau du coffre.
    static func estDossierDeModeles(_ nom: String) -> Bool {
        let n = nom.lowercased()
        return n == "modèles" || n == "modeles" || n == "templates" || n == tr("Modèles").lowercased()
    }

    /// Les modèles de l'utilisateur, d'après la liste du coffre déjà lue (aucun accès au disque) :
    /// les documents Markdown d'un dossier « Modèles », par nom.
    static func duCoffre(_ rapports: [VaultReport]) -> [ModeleDocument] {
        rapports.filter { r in
            ["md", "markdown"].contains((r.name as NSString).pathExtension.lowercased())
                && r.subfolder.split(separator: "/").contains { estDossierDeModeles(String($0)) }
        }
        .map { r in
            ModeleDocument(sorte: .coffre(r.subfolder + "/" + r.name),
                           nom: (r.name as NSString).deletingPathExtension, icone: "doc.badge.gearshape")
        }
        .sorted { $0.nom.localizedStandardCompare($1.nom) == .orderedAscending }
    }

    /// Build 266 : les modèles du coffre du Mac, pour un appareil client — d'après les identifiants
    /// (« coffre:<chemin> ») des documents que le Mac lui a donnés.
    static func duMac(_ ids: [String]) -> [ModeleDocument] {
        ids.compactMap { id -> ModeleDocument? in
            guard id.hasPrefix("coffre:") else { return nil }
            let chemin = String(id.dropFirst("coffre:".count))
            let n = chemin as NSString
            guard ["md", "markdown"].contains(n.pathExtension.lowercased()),
                  n.deletingLastPathComponent.split(separator: "/").contains(where: { estDossierDeModeles(String($0)) })
            else { return nil }
            return ModeleDocument(sorte: .coffre(chemin), nom: (n.lastPathComponent as NSString).deletingPathExtension,
                                  icone: "doc.badge.gearshape")
        }
        .sorted { $0.nom.localizedStandardCompare($1.nom) == .orderedAscending }
    }

    /// Le titre du nouveau document : celui du modèle, daté pour une réunion ou une veille.
    func titre(le jour: Date = Date()) -> String {
        switch sorte {
        case .vide: return tr("Sans titre")
        case .compteRendu: return tr("Réunion du %@", Self.jourLong(jour))
        case .contact: return tr("Nouveau contact")
        case .ficheLecture: return tr("Fiche de lecture")
        case .veille: return tr("Veille du %@", Self.jourLong(jour))
        case .diaporama: return tr("Présentation")
        case .rapport: return tr("Rapport")
        case .prompt: return tr("Prompt")
        case .coffre: return nom
        }
    }

    /// Le texte d'un modèle livré, avec son en-tête (`titre`, `date`, comme le décrit `AGENTS.md`).
    /// Nil pour un modèle du coffre : il se lit hors du fil principal (`texteDuCoffre`).
    func texte(titre: String, le jour: Date = Date()) -> String? {
        let iso = Self.jourISO(jour)
        let long = Self.jourLong(jour)
        let entete = "---\ntitre: \(titre)\ndate: \(iso)\n---\n\n"
        func champ(_ cle: String) -> String { "- **" + tr(cle) + "** " }
        switch sorte {
        case .vide:
            return entete + "# \(titre)\n\n"
        case .compteRendu:
            return entete + """
            # \(titre)

            \(champ("Date :"))\(long)
            \(champ("Lieu :"))
            \(champ("Participants :"))

            ## \(tr("Ordre du jour"))

            1.

            ## \(tr("Discussion"))

            ## \(tr("Décisions"))

            -

            ## \(tr("Actions"))

            - [ ] \(tr("Quoi — qui, pour quand"))

            ## \(tr("Prochaine réunion"))

            """
        case .contact:
            // Les champs de formulaire de la 1.7 (`ChampsFormulaire`) : `Libellé:: valeur`, l'écriture
            // des champs de Dataview, qu'Obsidian lit aussi. `type: contact` range le document parmi
            // les contacts (le classement par modèle, TACHES-1.8). Des libellés à part — « Nom de
            // famille », « Fonction », « Clientèle » — : « Nom », « Rôle » et « Client » ont déjà un
            // autre sens dans l'app (l'appareil client, le rôle d'un outil), et leurs traductions aussi.
            // 1.7 : le nom du fichier se forme avec le prénom et le nom (`NomDepuisChamps`) : les liens
            // `[[Prénom Nom]]` des autres documents y mènent.
            let nomDepuis = "\"{{" + tr("Prénom") + "}} {{" + tr("Nom de famille") + "}}\""
            let enTete = "---\ntitre: \(titre)\ndate: \(iso)\ntype: contact\n\(NomDepuisChamps.cle): \(nomDepuis)\n---\n\n"
            func ligne(_ cle: String, _ valeur: String) -> String { "- **" + tr(cle) + "**:: " + valeur + "\n" }
            let jj = tr("AAAA-MM-JJ")
            let relations = ["Travail", "Clientèle", "Fournisseurs", "Amitié", "Famille", "Voisinage", "Autre"]
                .map { tr($0) }.joined(separator: ", ")
            return enTete + "# \(titre)\n\n"
                + "<!-- \(tr("Ce document prend le nom de la personne dès que son prénom et son nom sont remplis : les liens [[Prénom Nom]] des autres documents y mèneront, et « Cité par » montrera où elle apparaît.")) -->\n\n"
                + ligne("Prénom", "___") + ligne("Nom de famille", "___")
                + ligne("Organisation", "___") + ligne("Fonction", "___")
                + ligne("Relation", "{" + relations + "}")
                + ligne("Rencontré le", jj) + ligne("Rencontré où", "___") + ligne("Présenté par", "___")
                + ligne("Téléphone", "___") + ligne("E-mail", "___")
                + ligne("Anniversaire", jj) + ligne("Prochain contact", jj) + ligne("À recontacter", "[ ]")
                + "\n## \(tr("Qui est-ce"))\n\n"
                + "## \(tr("Ce qui compte pour cette personne"))\n\n"
                + "## \(tr("À faire"))\n\n- [ ] \n"
        case .ficheLecture:
            return entete + """
            # \(titre)

            \(champ("Titre :"))
            \(champ("Auteur :"))
            \(champ("Année :"))
            \(champ("Lu le :"))\(long)

            ## \(tr("En une phrase"))

            ## \(tr("Résumé"))

            ## \(tr("Idées clés"))

            1.

            ## \(tr("Citations"))

            > \(tr("« … » (p. )"))

            ## \(tr("Ce que j’en retiens"))

            ## \(tr("Pour aller plus loin"))

            -

            """
        case .veille:
            return entete + """
            # \(titre)

            ## \(tr("Synthèse exécutive"))

            *\(tr("Ce qu’il faut retenir, en trois phrases."))*

            ## \(tr("Acteurs clés"))

            | \(tr("Acteur")) | \(tr("Rôle")) | \(tr("Pourquoi c’est important")) |
            |---|---|---|
            |  |  |  |

            ## \(tr("Chronologie"))

            - **\(long)** —

            ## \(tr("Points clés"))

            ### 1.

            ### 2.

            ## \(tr("Perspectives"))

            *\(tr("Ce qui vient ensuite, et quand."))*

            ## \(tr("Sources"))

            - [\(tr("Titre de l’article"))](https://)

            """
        case .diaporama:
            let parties = [tr("Première partie"), tr("Deuxième partie"), tr("Troisième partie")]
            var s = entete + """
            # \(titre)

            \(tr("Votre nom")) · \(long)

            <!-- \(tr("Accueillir, puis dire en une phrase de quoi on va parler.")) -->

            ---

            ## \(tr("Plan"))

            1. \(parties[0])
            2. \(parties[1])
            3. \(parties[2])

            """
            for (k, p) in parties.enumerated() {
                s += """

                ---

                ## \(k + 1). \(p)

                - \(tr("Une idée par point"))
                - \(tr("Trois points au plus"))

                <!-- \(tr("Ce que je dis sur cette diapositive.")) -->

                """
            }
            s += """

            ---

            ## \(tr("Conclusion"))

            - \(tr("Ce qu’il faut retenir"))
            - \(tr("La suite"))

            ---

            ## \(tr("Merci"))

            \(tr("Des questions ?"))

            """
            return s
        case .rapport:
            return entete + """
            # \(titre)

            \(tr("Rapport")) · \(long)

            ---

            ## \(tr("L’essentiel"))

            > [!info] \(tr("En une phrase"))
            > \(tr("Le message principal du rapport."))

            ---

            ## \(tr("Les chiffres"))

            | \(tr("Indicateur")) | \(tr("Avant")) | \(tr("Maintenant")) |
            |---|---:|---:|
            |  |  |  |

            <!-- \(tr("D’où viennent ces chiffres.")) -->

            ---

            ## \(tr("Constats"))

            1.
            2.
            3.

            ---

            ## \(tr("Recommandations"))

            - [ ]
            - [ ]

            ---

            ## \(tr("Prochaines étapes"))

            | \(tr("Quoi")) | \(tr("Qui")) | \(tr("Quand")) |
            |---|---|---|
            |  |  |  |

            ---

            ## \(tr("Sources"))

            -

            """
        case .prompt:
            // `type: prompt` ouvre les outils du prompt dans l'éditeur ; `limite` (en caractères)
            // est vérifiée ; les commentaires sont des notes pour soi, ôtées par « Copier le prompt ».
            let enTete = "---\ntitre: \(titre)\ndate: \(iso)\ntype: prompt\nmodele: \nlimite: \nversion: 1\n---\n\n"
            let doc = tr("document"), ex = tr("exemple")
            func rubrique(_ nom: String, _ conseil: String) -> String {
                "## \(tr(nom))\n\n<!-- \(tr(conseil)) -->\n\n"
            }
            return enTete + "# \(titre)\n\n"
                + "<!-- \(tr("Les commentaires comme celui-ci sont des notes pour vous : « Copier le prompt » les retire, avec l’en-tête. Les variables {{…}} se remplissent au moment de copier.")) -->\n\n"
                + rubrique("Rôle et contexte", "Qui répond, pour qui, et pourquoi la tâche existe : le pourquoi aide le modèle à bien juger.")
                + rubrique("Objectif", "Une phrase : ce que vous attendez.")
                + rubrique("Données", "Les documents entre balises, en tête quand ils sont longs.")
                + "<\(doc)>\n{{\(doc)}}\n</\(doc)>\n\n"
                + rubrique("Consignes", "Des étapes numérotées. Dites ce qu’il faut faire plutôt que ce qu’il faut éviter, et pourquoi.")
                + "1. \n\n"
                + rubrique("Contraintes", "Longueur, langue, ton ; ce qui est exclu, avec sa raison.")
                + "- \n\n"
                + rubrique("Format de sortie", "La forme exacte de la réponse : titres, liste, tableau, JSON…")
                + rubrique("Exemples", "Un à trois exemples variés de ce que vous attendez.")
                + "<\(ex)>\n\n</\(ex)>\n\n"
                + rubrique("Vérification", "Ce que le modèle relit avant de répondre.")
                + "- \n"
        case .coffre:
            return nil
        }
    }

    /// Le texte d'un modèle du coffre, lu dans son fichier : ses variables remplacées, son en-tête
    /// `titre` / `date` mis au nouveau document (ajouté s'il n'en a pas). Hors du fil principal.
    nonisolated static func texteDuCoffre(_ chemin: String, titre: String, le jour: Date = Date()) throws -> String {
        guard let racine = RangementDocuments.racineCoffre() else { throw RangementDocuments.ErreurCoffre.aucun }
        let ouvert = racine.startAccessingSecurityScopedResource()
        defer { if ouvert { racine.stopAccessingSecurityScopedResource() } }
        let u = racine.appendingPathComponent(chemin, isDirectory: false)
        var lu: Data?
        var erreur: NSError?
        NSFileCoordinator().coordinate(readingItemAt: u, options: [], error: &erreur) { c in lu = try? Data(contentsOf: c) }
        if let erreur { throw erreur }
        guard let lu else { throw CocoaError(.fileReadUnknown) }
        return remplir(MarkdownLoader.decode(lu), titre: titre, le: jour)
    }

    /// Les variables d'Obsidian remplacées, l'en-tête mis au nouveau document, et le bloc
    /// d'annotations du modèle retiré : le nouveau document n'a encore rien de surligné.
    nonisolated static func remplir(_ modele: String, titre: String, le jour: Date) -> String {
        let iso = jourISO(jour)
        let heure = String(format: "%02d:%02d", Calendar.current.component(.hour, from: jour),
                           Calendar.current.component(.minute, from: jour))
        var s = modele
        for (cles, valeur) in [(["title", "titre"], titre), (["date"], iso), (["time", "heure"], heure)] {
            for c in cles { s = s.replacingOccurrences(of: "{{\(c)}}", with: valeur) }
        }
        s = AnnotationsIntegrees.sans(s)
        // L'en-tête : titre et date remplacés s'ils y sont, ajoutés sinon.
        var lignes = s.components(separatedBy: "\n")
        if lignes.first?.trimmingCharacters(in: .whitespaces) == "---",
           let fin = lignes.dropFirst().firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" }) {
            var aTitre = false, aDate = false
            for k in 1..<fin {
                let l = lignes[k]
                if l.hasPrefix("titre:") || l.hasPrefix("title:") {
                    lignes[k] = String(l.prefix(while: { $0 != ":" })) + ": " + titre; aTitre = true
                } else if l.hasPrefix("date:") {
                    lignes[k] = "date: " + iso; aDate = true
                }
            }
            var ajout: [String] = []
            if !aTitre { ajout.append("titre: " + titre) }
            if !aDate { ajout.append("date: " + iso) }
            lignes.insert(contentsOf: ajout, at: 1)
            return lignes.joined(separator: "\n")
        }
        return "---\ntitre: \(titre)\ndate: \(iso)\n---\n\n" + s
    }

    nonisolated static func jourISO(_ jour: Date) -> String {
        ISO8601DateFormatter.string(from: jour, timeZone: .current, formatOptions: [.withFullDate])
    }

    static func jourLong(_ jour: Date) -> String {
        let f = DateFormatter()
        f.locale = Localization.shared.locale
        f.dateStyle = .long
        f.timeStyle = .none
        return f.string(from: jour)
    }
}
