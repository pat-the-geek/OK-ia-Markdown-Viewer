import Testing

/// 1.7 — L'en-tête YAML d'un document, où sont gardées les couleurs des diagrammes
/// (`diagram-colors: ocean`). Le reste de l'en-tête et le texte qui suit ne bougent pas.
@Suite("En-tête YAML")
struct EnteteYAMLTests {
    @Test("lit une propriété, guillemets ôtés")
    func lire() {
        let e = "---\ntitle: \"Mon titre\"\ndiagram-colors: ocean\n---\n"
        #expect(EnteteYAML.propriete("diagram-colors", dans: e) == "ocean")
        #expect(EnteteYAML.propriete("title", dans: e) == "Mon titre")
        #expect(EnteteYAML.propriete("author", dans: e) == nil)
        #expect(EnteteYAML.propriete("diagram-colors", dans: nil) == nil)
        // « diagram » n'est pas « diagram-colors ».
        #expect(EnteteYAML.propriete("diagram", dans: e) == nil)
    }

    @Test("crée un en-tête suivi d'une ligne vide quand il n'y en a pas")
    func creer() {
        #expect(EnteteYAML.avec(nil, cle: "diagram-colors", valeur: "forest") == "---\ndiagram-colors: forest\n---\n\n")
        #expect(EnteteYAML.avec(nil, cle: "diagram-colors", valeur: nil) == nil)
    }

    @Test("remplace ou ajoute, en gardant les autres lignes et la ligne vide qui suit")
    func poser() {
        let e = "---\ntitle: x\ndiagram-colors: ocean\n---\n\n"
        #expect(EnteteYAML.avec(e, cle: "diagram-colors", valeur: "mono") == "---\ntitle: x\ndiagram-colors: mono\n---\n\n")
        #expect(EnteteYAML.avec("---\ntitle: x\n---\n", cle: "diagram-colors", valeur: "pastel")
                == "---\ntitle: x\ndiagram-colors: pastel\n---\n")
    }

    @Test("ôte la propriété ; un en-tête vide disparaît")
    func oter() {
        #expect(EnteteYAML.avec("---\ntitle: x\ndiagram-colors: ocean\n---\n", cle: "diagram-colors", valeur: nil)
                == "---\ntitle: x\n---\n")
        #expect(EnteteYAML.avec("---\ndiagram-colors: ocean\n---\n\n", cle: "diagram-colors", valeur: nil) == nil)
        #expect(EnteteYAML.avec("---\ntitle: x\n---\n", cle: "diagram-colors", valeur: nil) == "---\ntitle: x\n---\n")
    }
}
