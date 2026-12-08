import Foundation

/// 1.7 — Les sortes de diagrammes Mermaid que l'éditeur propose d'insérer (Patrick, 8/12/2026 :
/// « Lorsqu'on choisit Mermaid on doit proposer une liste des diagrammes possibles, mais sous
/// forme visuelle agréable à lire »). Chacun est un petit exemple complet, dans la langue de l'app,
/// que la galerie (`GalerieMermaidView`) dessine tel que le lecteur le montrera.
struct ModeleMermaid: Identifiable, Hashable, Encodable {
    let id: String
    let nom: String
    let resume: String
    let code: String

    /// Le bloc à insérer dans le document.
    var bloc: String { "```mermaid\n\(code)\n```" }

    /// Un libellé de l'exemple, dans la langue de l'app, sans accents ni signes (Patrick,
    /// 8/12/2026 : « pas d'accents ou caractères spéciaux ») : le fichier se lit aussi ailleurs.
    private static func t(_ cle: String) -> String { InsertionIA.mermaidSur(tr(cle)) }

    /// La phrase d'exemple de la page « Vos données » : ce qu'on peut dire pour cette sorte.
    var exemplePhrase: String {
        switch id {
        case "flowchart": tr("De la commande à la livraison : commande, paiement, préparation, envoi")
        case "sequence": tr("Le client demande un devis au vendeur, qui le lui envoie ; le client accepte")
        case "mindmap": tr("Mes vacances : transport, logement, activités, budget")
        case "timeline": tr("Ma carrière : 2015 diplôme, 2018 premier emploi, 2023 ma société")
        case "gantt": tr("Déménagement dès le 5 janvier : cartons 5 jours, transport 1 jour, installation 3 jours")
        case "pie": tr("Mon budget : loyer 1200, nourriture 600, loisirs 300, épargne 400")
        case "xychart": tr("Ventes : 2022 120, 2023 150, 2024 140, 2025 190")
        case "quadrant": tr("Classer : site web, application, salon, newsletter, selon l’effort et l’impact")
        case "kanban": tr("À faire : devis, maquette ; en cours : textes ; fait : logo")
        case "journey": tr("Un client au restaurant : réserver 4, attendre 2, manger 5, payer 3")
        case "state": tr("Une commande : reçue, payée, expédiée, livrée, ou annulée")
        case "class": tr("Une bibliothèque : livres (titre, auteur), lecteurs (nom), un lecteur emprunte des livres")
        case "er": tr("Clients, commandes et produits : un client passe des commandes, une commande contient des produits")
        case "sankey": tr("Salaire 5000 : loyer 1500, impôts 1000, courses 800, épargne 1700")
        case "radar": tr("Comparer deux voitures selon prix, confort, consommation et coffre")
        default: ""
        }
    }

    /// Dans l'ordre de la galerie : les plus courants d'abord.
    static func tous() -> [ModeleMermaid] {
        [
            ModeleMermaid(id: "flowchart", nom: tr("Processus"),
                          resume: tr("Des étapes reliées par des flèches, avec des choix."),
                          code: """
                          flowchart LR
                            A[\(t("Idée"))] --> B{\(t("Validée ?"))}
                            B -- \(t("Oui")) --> C[\(t("Réalisation"))]
                            B -- \(t("Non")) --> D[\(t("Révision"))]
                            D --> B
                          """),
            ModeleMermaid(id: "sequence", nom: tr("Séquence"),
                          resume: tr("Les échanges entre personnes ou systèmes, dans l’ordre."),
                          code: """
                          sequenceDiagram
                            participant C as \(t("Client"))
                            participant S as \(t("Serveur"))
                            C->>S: \(t("Demande"))
                            S-->>C: \(t("Réponse"))
                          """),
            ModeleMermaid(id: "mindmap", nom: tr("Carte mentale"),
                          resume: tr("Une idée centrale et ses ramifications."),
                          code: """
                          mindmap
                            \(t("Projet"))
                              \(t("Équipe"))
                              \(t("Budget"))
                              \(t("Calendrier"))
                                \(t("Lancement"))
                          """),
            ModeleMermaid(id: "timeline", nom: tr("Chronologie"),
                          resume: tr("Des dates et ce qui s’y passe."),
                          code: """
                          timeline
                            2024 : \(t("Idée"))
                            2025 : \(t("Prototype"))
                            2026 : \(t("Lancement"))
                          """),
            ModeleMermaid(id: "gantt", nom: tr("Planning (Gantt)"),
                          resume: tr("Des tâches sur un calendrier."),
                          code: """
                          gantt
                            dateFormat YYYY-MM-DD
                            section \(t("Projet"))
                            \(t("Conception")) :a1, 2026-01-05, 10d
                            \(t("Réalisation")) :a2, after a1, 15d
                            \(t("Essais")) :after a2, 5d
                          """),
            ModeleMermaid(id: "pie", nom: tr("Camembert"),
                          resume: tr("Les parts d’un tout."),
                          code: """
                          pie
                            "\(t("Logement"))" : 45
                            "\(t("Nourriture"))" : 30
                            "\(t("Loisirs"))" : 25
                          """),
            ModeleMermaid(id: "xychart", nom: tr("Barres et courbe"),
                          resume: tr("Des valeurs qui évoluent d’une année à l’autre."),
                          code: """
                          xychart-beta
                            x-axis [2023, 2024, 2025, 2026]
                            y-axis "\(t("Ventes"))" 0 --> 100
                            bar [30, 55, 70, 90]
                            line [30, 55, 70, 90]
                          """),
            ModeleMermaid(id: "quadrant", nom: tr("Matrice à quatre cases"),
                          resume: tr("Placer des idées selon deux critères."),
                          code: """
                          quadrantChart
                            x-axis \(t("Effort faible")) --> \(t("Effort fort"))
                            y-axis \(t("Impact faible")) --> \(t("Impact fort"))
                            quadrant-1 \(t("Grands projets"))
                            quadrant-2 \(t("Gains rapides"))
                            quadrant-3 \(t("Petites tâches"))
                            quadrant-4 \(t("À éviter"))
                            \(t("Idée")) A: [0.25, 0.8]
                            \(t("Idée")) B: [0.7, 0.35]
                          """),
            ModeleMermaid(id: "kanban", nom: tr("Kanban"),
                          resume: tr("Des tâches en colonnes, de « à faire » à « fait »."),
                          code: """
                          kanban
                            todo[\(t("À faire"))]
                              t1[\(t("Écrire le texte"))]
                            doing[\(t("En cours"))]
                              t2[\(t("Relire"))]
                            done[\(t("Fait"))]
                              t3[\(t("Publier"))]
                          """),
            ModeleMermaid(id: "journey", nom: tr("Parcours"),
                          resume: tr("Les étapes vécues par quelqu’un, et sa satisfaction."),
                          code: """
                          journey
                            section \(t("Choisir"))
                              \(t("Chercher")): 4: \(t("Client"))
                              \(t("Comparer")): 3: \(t("Client"))
                            section \(t("Payer"))
                              \(t("Commander")): 5: \(t("Client"))
                          """),
            ModeleMermaid(id: "state", nom: tr("États"),
                          resume: tr("Les états d’un objet et ce qui le fait changer."),
                          code: """
                          stateDiagram-v2
                            state "\(t("Brouillon"))" as s1
                            state "\(t("Relu"))" as s2
                            state "\(t("Publié"))" as s3
                            [*] --> s1
                            s1 --> s2 : \(t("relire"))
                            s2 --> s3 : \(t("publier"))
                            s3 --> [*]
                          """),
            ModeleMermaid(id: "class", nom: tr("Classes"),
                          resume: tr("Des objets, leurs attributs et leurs liens."),
                          code: """
                          classDiagram
                            class L["\(t("Livre"))"] {
                              \(t("titre"))
                              \(t("auteur"))
                            }
                            class P["\(t("Lecteur"))"] {
                              \(t("nom"))
                            }
                            P --> L : \(t("emprunte"))
                          """),
            ModeleMermaid(id: "er", nom: tr("Entités-relations"),
                          resume: tr("Les tables d’une base de données et leurs liens."),
                          code: """
                          erDiagram
                            "\(t("Client"))" ||--o{ "\(t("Commande"))" : "\(t("passe"))"
                            "\(t("Commande"))" ||--|{ "\(t("Article"))" : "\(t("contient"))"
                          """),
            ModeleMermaid(id: "sankey", nom: tr("Flux (Sankey)"),
                          resume: tr("Une quantité qui se répartit."),
                          code: """
                          sankey-beta
                          \(t("Budget")),\(t("Logement")),40
                          \(t("Budget")),\(t("Nourriture")),30
                          \(t("Budget")),\(t("Loisirs")),30
                          """),
            ModeleMermaid(id: "radar", nom: tr("Radar"),
                          resume: tr("Comparer selon plusieurs critères."),
                          code: """
                          radar-beta
                            axis a["\(t("Prix"))"], b["\(t("Qualité"))"], c["\(t("Délai"))"], d["\(t("Service"))"]
                            curve x["\(t("Offre")) A"]{4, 3, 5, 2}
                            curve y["\(t("Offre")) B"]{2, 5, 3, 4}
                            max 5
                          """),
            ModeleMermaid(id: "git", nom: tr("Branches Git"),
                          resume: tr("Les branches et les fusions d’un projet."),
                          code: """
                          gitGraph
                            commit
                            branch develop
                            commit
                            checkout main
                            commit
                            merge develop
                          """),
        ]
    }
}

/// 1.7 — Les couleurs des diagrammes d'un document (Patrick, 8/12/2026 : des thèmes de couleur
/// pour les diagrammes, gardés dans le fichier). L'en-tête du document dit
/// `diagram-colors: ocean` ; le lecteur, l'aperçu de l'éditeur et le diaporama le suivent
/// (`Web/mermaid-okia-theme.js`). Sans la ligne : OK-ia.
enum PaletteDiagrammes: String, CaseIterable, Identifiable {
    case okia, ocean, forest, pastel, mono

    static let cle = "diagram-colors"
    var id: String { rawValue }

    var nom: String {
        switch self {
        case .okia: "OK-ia"
        case .ocean: tr("Océan")
        case .forest: tr("Forêt")
        case .pastel: tr("Pastel")
        case .mono: tr("Noir et blanc")
        }
    }

    /// Les trois premières couleurs de séries, pour la pastille du choix (comme dans le JS).
    var pastille: [UInt32] {
        switch self {
        case .okia: [0xE8972E, 0x111111, 0x9A9A90]
        case .ocean: [0x2B6CB0, 0x16324F, 0x7C98B3]
        case .forest: [0x3A7D44, 0x1F3D24, 0xA0522D]
        case .pastel: [0xF4A6B8, 0xA7C7E7, 0xA8D5BA]
        case .mono: [0x222222, 0x777777, 0xAAAAAA]
        }
    }

    /// Celle que dit l'en-tête YAML (avec ses `---`), OK-ia sinon.
    static func lue(_ entete: String?) -> PaletteDiagrammes {
        guard let v = EnteteYAML.propriete(cle, dans: entete) else { return .okia }
        return PaletteDiagrammes(rawValue: v.lowercased()) ?? .okia
    }
}
