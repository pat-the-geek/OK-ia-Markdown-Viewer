import Foundation
import Testing

/// 1.7 (1 bis) — Une mise en page prête se pose en diapositive neuve après celle du curseur
/// (`MiseEnPageDiapositive.insertion`), jamais au milieu d'une diapositive ni d'un bloc de code.

/// `tr` vient de l'app ; ici, la clé française suffit.
func tr(_ key: String, _ args: CVarArg...) -> String { args.isEmpty ? key : String(format: key, arguments: args) }

private func poser(_ md: String, dans texte: String, apres passage: String) -> String {
    let c = (texte as NSString).range(of: passage).location
    let i = MiseEnPageDiapositive.insertion(md, dans: texte, curseur: c)
    let r = (texte as NSString).replacingCharacters(in: NSRange(location: i.position, length: 0), with: i.texte)
    #expect((r as NSString).substring(from: i.debut).hasPrefix(md), "le début rendu est celui de la neuve")
    return r
}

@Test func laDiapositiveNeuveVaApresCelleDuCurseur() {
    let t = "# Un\n\nTexte\n\n---\n\n# Deux\n"
    #expect(poser("# Neuve", dans: t, apres: "Texte") == "# Un\n\nTexte\n\n---\n\n# Neuve\n\n---\n\n# Deux\n")
}

@Test func aLaFinDuTexte() {
    #expect(poser("# Neuve", dans: "# Un\n\n---\n\n# Deux", apres: "Deux") == "# Un\n\n---\n\n# Deux\n\n---\n\n# Neuve\n")
}

@Test func unSeparateurDansUnBlocDeCodeNeCoupePas() {
    let t = "# Un\n\n```\n---\n```\n\nFin\n\n---\n\n# Deux"
    #expect(poser("# Neuve", dans: t, apres: "# Un") == "# Un\n\n```\n---\n```\n\nFin\n\n---\n\n# Neuve\n\n---\n\n# Deux")
}

@Test func lesMisesEnPageOntLeurForme() {
    #expect(MiseEnPageDiapositive.deuxColonnes.markdown.texte.contains(MiseEnPageDiapositive.repereColonne))
    #expect(MiseEnPageDiapositive.chiffreCle.markdown.texte.hasPrefix("# 42 %"))
    #expect(MiseEnPageDiapositive.citation.markdown.texte.hasPrefix("> "))
    #expect(MiseEnPageDiapositive.grandeImage.markdown.aSelectionner == nil)
}

@Test func laDiapositiveDuCurseur() {
    let t = "# Un\n\nTexte\n\n---\n\n## Deux\n\n```\n---\n```\n\n---\n\n# Trois\n"
    func plage(_ p: String, decalage: Int = 0) -> String {
        let c = (t as NSString).range(of: p).location + decalage
        return (t as NSString).substring(with: MiseEnPageDiapositive.plageDiapositive(dans: t, curseur: c))
    }
    #expect(plage("Texte") == "# Un\n\nTexte")
    #expect(plage("## Deux") == "## Deux\n\n```\n---\n```", "un --- de code ne coupe pas")
    #expect(plage("# Trois") == "# Trois")
    #expect(plage("---\n\n## Deux") == "## Deux\n\n```\n---\n```", "sur le séparateur : celle qui suit")
    let vide = "# A\n\n---\n\n---\n\n# B"
    let r = MiseEnPageDiapositive.plageDiapositive(dans: vide, curseur: 9)
    #expect(r.length == 0)
}
