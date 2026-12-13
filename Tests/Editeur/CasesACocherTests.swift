import Foundation
import Testing

/// 1.7 — Une case touchée dans le lecteur se coche dans le fichier : la case du même rang, si son
/// texte commence comme celui de la page.
@Suite("Cases à cocher")
struct CasesACocherTests {
    let doc = """
    ---
    titre: Courses
    tags: [- [ ] pas une case]
    ---
    # Courses

    - [ ] **Pain** complet
    - [x] Lait
      - [ ] Écrémé
    1. [ ] [Fromage](https://exemple.ch/fromage)

    ```markdown
    - [ ] dans du code
    ```

    <!--
    - [ ] dans un commentaire
    -->

    > - [ ] Dans une citation
    """

    @Test("la case du rang touché se coche, les autres restent")
    func cocher() throws {
        let t = try #require(CasesACocher.basculer(doc, rang: 0, coche: true, indice: "Pain complet"))
        #expect(t.contains("- [x] **Pain** complet"))
        #expect(t.contains("- [x] Lait"))
        #expect(t.contains("tags: [- [ ] pas une case]"))
        let u = try #require(CasesACocher.basculer(doc, rang: 1, coche: false, indice: "Lait"))
        #expect(u.contains("- [ ] Lait"))
        #expect(u.components(separatedBy: "\n").count == doc.components(separatedBy: "\n").count)
    }

    @Test("une sous-liste, un lien et une citation comptent ; le code et les commentaires non")
    func ordre() throws {
        #expect(CasesACocher.basculer(doc, rang: 2, coche: true, indice: "Écrémé")?.contains("  - [x] Écrémé") == true)
        #expect(CasesACocher.basculer(doc, rang: 3, coche: true, indice: "Fromage")?.contains("1. [x] [Fromage]") == true)
        let c = try #require(CasesACocher.basculer(doc, rang: 4, coche: true, indice: "Dans une citation"))
        #expect(c.contains("> - [x] Dans une citation"))
        #expect(c.contains("- [ ] dans du code"))
        #expect(c.contains("- [ ] dans un commentaire"))
        #expect(CasesACocher.basculer(doc, rang: 5, coche: true, indice: "") == nil)
    }

    @Test("un fichier qui ne correspond plus à la page n'est pas touché")
    func autreTexte() {
        #expect(CasesACocher.basculer(doc, rang: 1, coche: true, indice: "Beurre") == nil)
        #expect(CasesACocher.basculer(doc, rang: -1, coche: true, indice: "") == nil)
    }
}
