import Testing

/// 1.7 — Le haut d'un document pour sa vignette (`HautDocument`).

private let diagramme = "```mermaid\npie\n  \"A\" : 1\n```"

@Test func unCourtDocumentResteEntier() {
    let t = "# Titre\n\nUn paragraphe.\n\n" + diagramme + "\n\nFin."
    #expect(HautDocument.texte(t) == t)
}

@Test func pasPlusDeDeuxDiagrammes() {
    let t = ["# T", diagramme, diagramme, diagramme, "fin"].joined(separator: "\n\n")
    let h = HautDocument.texte(t)
    #expect(h.components(separatedBy: "```mermaid").count - 1 == 2)
    #expect(!h.contains("fin"))
}

@Test func unLongDocumentEstCoupe() {
    let t = (1...400).map { "Ligne numéro \($0) du document." }.joined(separator: "\n")
    let h = HautDocument.texte(t)
    #expect(h.count < 3_000)
    #expect(h.hasPrefix("Ligne numéro 1 "))
}

@Test func unBlocOuvertEstReferme() {
    let code = (1...2_000).map { "print(\($0))" }.joined(separator: "\n")
    let t = "# T\n\n```python\n" + code + "\n```\n\nAprès."
    let h = HautDocument.texte(t)
    #expect(h.hasSuffix("```"))
    #expect(h.count < 12_000)
    #expect(!h.contains("Après."))
}

@Test func lEnTeteResteEntier() {
    let entete = "---\n" + (1...200).map { "cle\($0): valeur assez longue \($0)" }.joined(separator: "\n") + "\n---"
    let h = HautDocument.texte(entete + "\n\n# Titre\n\nTexte.")
    #expect(h.hasPrefix(entete))
}

@Test func lesImagesEmbarqueesSontGardees() {
    let corps = (1...300).map { "Paragraphe \($0)." }.joined(separator: "\n\n")
    let t = "# T\n\n![figure][img1]\n\n" + corps + "\n\n[img1]: data:image/png;base64,AAAA"
    let h = HautDocument.texte(t)
    #expect(h.contains("![figure][img1]"))
    #expect(h.hasSuffix("[img1]: data:image/png;base64,AAAA"))
    #expect(!h.contains("Paragraphe 300."))
}
