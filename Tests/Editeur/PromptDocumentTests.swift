import Foundation
import Testing

/// 1.7 — Le document prompt : la vérification d'après les conseils publiés par Anthropic et OpenAI,
/// le texte à copier, les variables, les jetons. Sans modèle : le code seul.
@Suite("Document prompt")
struct PromptDocumentTests {
    @Test("un prompt se reconnaît à type: prompt, et sa limite se lit")
    func entete() {
        let e = "---\ntitre: Veille\ntype: prompt\nlimite: 3 650\n---\n\n"
        #expect(PromptDocument.estUnPrompt(entete: e))
        #expect(PromptDocument.limite(entete: e) == 3650)
        #expect(!PromptDocument.estUnPrompt(entete: "---\ntype: note\n---\n"))
        #expect(!PromptDocument.estUnPrompt(entete: nil))
        #expect(PromptDocument.limite(entete: "---\nlimit: 2000\n---\n") == 2000)
        #expect(PromptDocument.limite(entete: "---\nlimite: \n---\n") == nil)
    }

    @Test("le texte à copier n'a ni l'en-tête ni les commentaires, ni lignes vides en série")
    func copier() {
        let t = "---\ntype: prompt\n---\n\n# Titre\n\n<!-- note pour moi -->\n\n## Objectif\n\nRésumer. <!-- en ligne -->\n\n\n\nFin"
        #expect(PromptDocument.texteACopier(t) == "# Titre\n\n## Objectif\n\nRésumer.\n\nFin")
    }

    @Test("l'illustration d'un document prompt ne part pas avec le prompt copié")
    func copierSansImage() {
        let t = "---\ntype: prompt\n---\n\n# Titre\n\n![Le prompt et le document][svg-illustration]\n\n## Objectif\n\n"
            + "Dessine une image : `![description][svg-nom]` dans le texte.\n\n![photo](images/a.png)\n\nFin\n\n"
            + "[svg-illustration]: data:image/svg+xml;base64,PHN2Zz48L3N2Zz4="
        #expect(PromptDocument.texteACopier(t)
                == "# Titre\n\n## Objectif\n\nDessine une image : `![description][svg-nom]` dans le texte.\n\nFin")
    }

    @Test("le mode d'emploi, visible dans le lecteur, ne part pas avec le prompt copié")
    func copierSansModeDEmploi() {
        let t = "---\ntype: prompt\n---\n\n# Titre\n\n> [!howto] Mode d'emploi\n> 1. Remplissez les variables.\n>\n> 2. Copiez.\n\n"
            + "## Objectif\n\n> [!tip] Un conseil qui part\n> Oui.\n\nFin"
        #expect(PromptDocument.texteACopier(t) == "# Titre\n\n## Objectif\n\n> [!tip] Un conseil qui part\n> Oui.\n\nFin")
    }

    @Test("des blocs prompt : le prompt copié est leur contenu, le mode d'emploi reste au lecteur")
    func copierLesBlocsPrompt() {
        let t = "---\ntype: prompt\n---\n\n# Titre\n\n## Mode d'emploi\n\nCollez-le.\n\n"
            + "````prompt\nSystem:\n## Objectif\n\nÉcris.\n\n```mermaid\nflowchart\n```\n````\n\nEntre les deux.\n\n"
            + "```prompt\nUser:\n<sujet>\n{{sujet}}\n</sujet>\n```\n"
        #expect(PromptDocument.texteACopier(t)
                == "System:\n## Objectif\n\nÉcris.\n\n```mermaid\nflowchart\n```\n\nUser:\n<sujet>\n{{sujet}}\n</sujet>")
        #expect(PromptDocument.variables(t) == ["sujet"])
        // Rien hors des blocs n'est vérifié : « Collez-le » n'a pas de rubrique à réclamer.
        #expect(PromptDocument.titresDeRubrique(PromptDocument.masquer(t)) == ["Objectif"])
    }

    @Test("les variables, dans l'ordre et sans doublon, se remplissent dans le texte copié")
    func variables() {
        let t = "Lis {{document}} pour {{ public }}. Encore {{document}}. <!-- {{cachee}} -->"
        #expect(PromptDocument.variables(t) == ["document", "public"])
        #expect(PromptDocument.remplir(t, ["document": "le rapport", "public": ""]) ==
                "Lis le rapport pour {{ public }}. Encore le rapport. <!-- {{cachee}} -->")
    }

    @Test("environ quatre caractères par jeton en latin, un par caractère en japonais")
    func jetons() {
        #expect(PromptDocument.jetonsEstimes(String(repeating: "a", count: 400)) == 100)
        #expect(PromptDocument.jetonsEstimes("日本語のテキスト") == 8)
    }

    @Test("une rubrique essentielle manque : objectif, format de sortie, exemples")
    func rubriques() {
        let t = "# P\n\n## Objectif\n\nRésumer.\n\n## Consignes\n\n1. Lire.\n"
        let r = PromptDocument.verifier(t)
        #expect(r.filter { $0.genre == .rubrique }.count == 2)
        // Un prompt d'un seul bloc n'a pas besoin de rubriques.
        #expect(PromptDocument.verifier("Résume ce texte en trois phrases.").isEmpty)
        // Les titres anglais comptent aussi.
        let en = "## Goal\n\nx\n\n## Output format\n\ny\n\n## Examples\n\nz\n"
        #expect(PromptDocument.verifier(en).filter { $0.genre == .rubrique }.isEmpty)
    }

    @Test("une balise jamais fermée, une fermeture sans ouverture ; <br> et le code ne comptent pas")
    func balises() {
        let t = "<document>\ntexte\n<exemple>\nun\n</faux>\nligne<br>\n`<code>`\n```\n<bloc>\n```\n</document>"
        let r = PromptDocument.verifier(t).filter { $0.genre == .balise }
        #expect(r.count == 2)
        #expect(r.map(\.extrait).contains("</faux>"))
        #expect(r.map(\.extrait).contains("<exemple>"))
        #expect(PromptDocument.verifier("<a>\n<b>x</b>\n</a>").filter { $0.genre == .balise }.isEmpty)
    }

    @Test("des mots qui crient, au-delà de deux ; des consignes en négatif ; une consigne en double")
    func style() {
        let cris = "IMPORTANT : lis tout.\nNe JAMAIS inventer.\nTOUJOURS citer. Le JSON reste."
        #expect(PromptDocument.verifier(cris).filter { $0.genre == .emphase }.count == 3)
        #expect(PromptDocument.verifier("IMPORTANT : lis tout.").filter { $0.genre == .emphase }.isEmpty)
        let neg = "- Ne mets pas de listes.\n- Do not invent numbers.\n- Écris en paragraphes."
        #expect(PromptDocument.verifier(neg).filter { $0.genre == .negation }.count == 2)
        let deux = "- Cite chaque source avec son lien.\n- Écris court.\n- Cite chaque source avec son lien."
        #expect(PromptDocument.verifier(deux).filter { $0.genre == .doublon }.count == 1)
    }

    @Test("la longueur dépasse la limite : la remarque vient en tête")
    func longueur() {
        let t = String(repeating: "mot ", count: 30) + "<!-- " + String(repeating: "x", count: 500) + " -->"
        let r = PromptDocument.verifier(t, limite: 100)
        #expect(r.first?.genre == .longueur)
        #expect(PromptDocument.verifier(t, limite: 1000).isEmpty)
    }

    @Test("la fin de la rubrique Exemples, avant la suivante")
    func finDeRubrique() {
        let t = "## Exemples\n\n<exemple>\nun\n</exemple>\n\n## Vérification\n\n- relire\n"
        let fin = PromptDocument.finDeRubrique("Exemples", dans: t)
        #expect(fin == ("## Exemples\n\n<exemple>\nun\n</exemple>" as NSString).length)
        #expect(PromptDocument.finDeRubrique("Exemples", dans: "## Objectif\n\nx") == nil)
    }

    @Test("le bloc d'exemple vide du modèle, à remplacer ; pas un exemple écrit")
    func exempleVide() {
        let t = "## Exemples\n\n<!-- <exemple></exemple> -->\n<exemple>\n\n</exemple>\n"
        let r = PromptDocument.exempleVide(dans: t)
        #expect(r.map { (t as NSString).substring(with: $0) } == "<exemple>\n\n</exemple>")
        #expect(PromptDocument.exempleVide(dans: "<example>\nUn texte.\n</example>") == nil)
    }
}
