import Foundation

/// 1.7 — Les sortes de diagrammes Mermaid que l'éditeur propose d'insérer (Patrick, 8/12/2026 :
/// « Lorsqu'on choisit Mermaid on doit proposer une liste des diagrammes possibles, mais sous
/// forme visuelle agréable à lire »). Chacun est un petit exemple complet, dans la langue de l'app,
/// que la galerie (`GalerieMermaidView`) dessine tel que le lecteur le montrera.
struct ModeleMermaid: Identifiable, Equatable, Encodable {
    let id: String
    let nom: String
    let resume: String
    let code: String

    /// Le bloc à insérer dans le document.
    var bloc: String { "```mermaid\n\(code)\n```" }

    /// Dans l'ordre de la galerie : les plus courants d'abord.
    static func tous() -> [ModeleMermaid] {
        [
            ModeleMermaid(id: "flowchart", nom: tr("Processus"),
                          resume: tr("Des étapes reliées par des flèches, avec des choix."),
                          code: """
                          flowchart LR
                            A[\(tr("Idée"))] --> B{\(tr("Validée ?"))}
                            B -- \(tr("Oui")) --> C[\(tr("Réalisation"))]
                            B -- \(tr("Non")) --> D[\(tr("Révision"))]
                            D --> B
                          """),
            ModeleMermaid(id: "sequence", nom: tr("Séquence"),
                          resume: tr("Les échanges entre personnes ou systèmes, dans l’ordre."),
                          code: """
                          sequenceDiagram
                            participant C as \(tr("Client"))
                            participant S as \(tr("Serveur"))
                            C->>S: \(tr("Demande"))
                            S-->>C: \(tr("Réponse"))
                          """),
            ModeleMermaid(id: "mindmap", nom: tr("Carte mentale"),
                          resume: tr("Une idée centrale et ses ramifications."),
                          code: """
                          mindmap
                            \(tr("Projet"))
                              \(tr("Équipe"))
                              \(tr("Budget"))
                              \(tr("Calendrier"))
                                \(tr("Lancement"))
                          """),
            ModeleMermaid(id: "timeline", nom: tr("Chronologie"),
                          resume: tr("Des dates et ce qui s’y passe."),
                          code: """
                          timeline
                            2024 : \(tr("Idée"))
                            2025 : \(tr("Prototype"))
                            2026 : \(tr("Lancement"))
                          """),
            ModeleMermaid(id: "gantt", nom: tr("Planning (Gantt)"),
                          resume: tr("Des tâches sur un calendrier."),
                          code: """
                          gantt
                            dateFormat YYYY-MM-DD
                            section \(tr("Projet"))
                            \(tr("Conception")) :a1, 2026-01-05, 10d
                            \(tr("Réalisation")) :a2, after a1, 15d
                            \(tr("Essais")) :after a2, 5d
                          """),
            ModeleMermaid(id: "pie", nom: tr("Camembert"),
                          resume: tr("Les parts d’un tout."),
                          code: """
                          pie
                            "\(tr("Logement"))" : 45
                            "\(tr("Nourriture"))" : 30
                            "\(tr("Loisirs"))" : 25
                          """),
            ModeleMermaid(id: "xychart", nom: tr("Barres et courbe"),
                          resume: tr("Des valeurs qui évoluent d’une année à l’autre."),
                          code: """
                          xychart-beta
                            x-axis [2023, 2024, 2025, 2026]
                            y-axis "\(tr("Ventes"))" 0 --> 100
                            bar [30, 55, 70, 90]
                            line [30, 55, 70, 90]
                          """),
            ModeleMermaid(id: "quadrant", nom: tr("Matrice à quatre cases"),
                          resume: tr("Placer des idées selon deux critères."),
                          code: """
                          quadrantChart
                            x-axis \(tr("Effort faible")) --> \(tr("Effort fort"))
                            y-axis \(tr("Impact faible")) --> \(tr("Impact fort"))
                            quadrant-1 \(tr("Grands projets"))
                            quadrant-2 \(tr("Gains rapides"))
                            quadrant-3 \(tr("Petites tâches"))
                            quadrant-4 \(tr("À éviter"))
                            \(tr("Idée")) A: [0.25, 0.8]
                            \(tr("Idée")) B: [0.7, 0.35]
                          """),
            ModeleMermaid(id: "kanban", nom: tr("Kanban"),
                          resume: tr("Des tâches en colonnes, de « à faire » à « fait »."),
                          code: """
                          kanban
                            todo[\(tr("À faire"))]
                              t1[\(tr("Écrire le texte"))]
                            doing[\(tr("En cours"))]
                              t2[\(tr("Relire"))]
                            done[\(tr("Fait"))]
                              t3[\(tr("Publier"))]
                          """),
            ModeleMermaid(id: "journey", nom: tr("Parcours"),
                          resume: tr("Les étapes vécues par quelqu’un, et sa satisfaction."),
                          code: """
                          journey
                            section \(tr("Choisir"))
                              \(tr("Chercher")): 4: \(tr("Client"))
                              \(tr("Comparer")): 3: \(tr("Client"))
                            section \(tr("Payer"))
                              \(tr("Commander")): 5: \(tr("Client"))
                          """),
            ModeleMermaid(id: "state", nom: tr("États"),
                          resume: tr("Les états d’un objet et ce qui le fait changer."),
                          code: """
                          stateDiagram-v2
                            state "\(tr("Brouillon"))" as s1
                            state "\(tr("Relu"))" as s2
                            state "\(tr("Publié"))" as s3
                            [*] --> s1
                            s1 --> s2 : \(tr("relire"))
                            s2 --> s3 : \(tr("publier"))
                            s3 --> [*]
                          """),
            ModeleMermaid(id: "class", nom: tr("Classes"),
                          resume: tr("Des objets, leurs attributs et leurs liens."),
                          code: """
                          classDiagram
                            class L["\(tr("Livre"))"] {
                              \(tr("titre"))
                              \(tr("auteur"))
                            }
                            class P["\(tr("Lecteur"))"] {
                              \(tr("nom"))
                            }
                            P --> L : \(tr("emprunte"))
                          """),
            ModeleMermaid(id: "er", nom: tr("Entités-relations"),
                          resume: tr("Les tables d’une base de données et leurs liens."),
                          code: """
                          erDiagram
                            "\(tr("Client"))" ||--o{ "\(tr("Commande"))" : "\(tr("passe"))"
                            "\(tr("Commande"))" ||--|{ "\(tr("Article"))" : "\(tr("contient"))"
                          """),
            ModeleMermaid(id: "sankey", nom: tr("Flux (Sankey)"),
                          resume: tr("Une quantité qui se répartit."),
                          code: """
                          sankey-beta
                          \(tr("Budget")),\(tr("Logement")),40
                          \(tr("Budget")),\(tr("Nourriture")),30
                          \(tr("Budget")),\(tr("Loisirs")),30
                          """),
            ModeleMermaid(id: "radar", nom: tr("Radar"),
                          resume: tr("Comparer selon plusieurs critères."),
                          code: """
                          radar-beta
                            axis a["\(tr("Prix"))"], b["\(tr("Qualité"))"], c["\(tr("Délai"))"], d["\(tr("Service"))"]
                            curve x["\(tr("Offre")) A"]{4, 3, 5, 2}
                            curve y["\(tr("Offre")) B"]{2, 5, 3, 4}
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
