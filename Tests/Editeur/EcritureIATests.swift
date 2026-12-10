import Foundation
import Testing

/// 1.7 (1 ter) — Ce que le code fait autour du modèle : consignes, formules, titres, relecture.
struct EcritureIATests {
    @Test func lesConsignesEtLeurSection() {
        let md = """
        # Rapport

        Intro.

        ## Ventes

        Les ventes ont monté de 12 %.
        <!-- ia: résumer la section en une phrase -->
        Fin des ventes.

        ```
        <!-- ia: pas une consigne -->
        ```

        ## Coûts

        Les coûts.
        <!-- IA :
        une liste des coûts
        -->
        """
        let l = ConsignesIA.toutes(dans: md)
        #expect(l.count == 2)
        #expect(l[0].demande == "résumer la section en une phrase")
        #expect(l[0].section.hasPrefix("## Ventes"))
        #expect(l[0].section.contains("12 %"))
        #expect(!l[0].section.contains("<!--"))
        #expect(!l[0].section.contains("Coûts"))
        #expect(l[1].demande == "une liste des coûts")
        #expect(l[1].section.hasPrefix("## Coûts"))
        let ns = md as NSString
        #expect(ns.substring(with: l[0].plage) == "<!-- ia: résumer la section en une phrase -->")
        // Le curseur dans la seconde, ou juste après elle : la seconde ; avant tout : la première ;
        // après la dernière : on repart de la première.
        #expect(ConsignesIA.trouver(dans: md, curseur: l[1].plage.location + 3) == l[1])
        #expect(ConsignesIA.trouver(dans: md, curseur: NSMaxRange(l[1].plage)) == l[1])
        #expect(ConsignesIA.trouver(dans: md, curseur: 0) == l[0])
        #expect(ConsignesIA.trouver(dans: md + "\n\nFin.", curseur: ns.length + 4) == l[0])
        #expect(ConsignesIA.trouver(dans: "Rien", curseur: 0) == nil)
    }

    @Test func uneFormule() {
        #expect(FormuleIA.nettoyer("```latex\n\\sqrt{x^2 + y^2}\n```") == "\\sqrt{x^2 + y^2}")
        #expect(FormuleIA.nettoyer("$\\sum_{i=1}^{n} i$") == "\\sum_{i=1}^{n} i")
        #expect(FormuleIA.nettoyer("\\[ a^2 \\]") == "a^2")
        #expect(FormuleIA.nettoyer("x^2\nThis is x squared.") == "x^2")
        #expect(FormuleIA.envelopper("a^2", bloc: false) == "$a^2$")
        #expect(FormuleIA.envelopper("a^2", bloc: true) == "$$\na^2\n$$")
        let t = "Avant\nla racine de x\nAprès la racine de y ici"
        let ns = t as NSString
        #expect(FormuleIA.estUnParagraphe(ns.range(of: "la racine de x"), dans: t))
        #expect(!FormuleIA.estUnParagraphe(ns.range(of: "la racine de y"), dans: t))
        #expect(FormuleIA.avecExplication("$a^2$", "Le carré de a.") == "$a^2$ — Le carré de a.")
        #expect(FormuleIA.avecExplication("$$\na^2\n$$", "Le carré de a.") == "$$\na^2\n$$\n\nLe carré de a.")
    }

    @Test func unTitreEtUnChapeau() {
        #expect(TitreIA.poser(sur: "Du texte.", titre: "« Le titre »", sousTitre: "Un sous-titre", chapeau: "Le résumé.")
                == "# Le titre\n\n*Un sous-titre*\n\n**Le résumé.**\n\nDu texte.")
        #expect(TitreIA.poser(sur: "## Ancien\n\nDu texte.", titre: "Nouveau", sousTitre: "", chapeau: "")
                == "## Nouveau\n\nDu texte.")
        let doc = "# Doc\n\n## Section\n\nUn passage.\n```\n# pas un titre\n```\nFin."
        #expect(TitreIA.niveau(a: 0, dans: doc) == 1)
        #expect(TitreIA.niveau(a: (doc as NSString).range(of: "Un passage").location, dans: doc) == 3)
        #expect(TitreIA.niveau(a: (doc as NSString).range(of: "Fin.").location, dans: doc) == 3)
        #expect(TitreIA.poser(sur: "Du texte.", titre: "T", sousTitre: "", chapeau: "", niveau: 3) == "### T\n\nDu texte.")
    }

    @Test func laRelecture() {
        let longue = (1...40).map { "mot\($0)" }.joined(separator: " ") + "."
        let md = """
        ---
        title: Essai très très
        ---
        # Le titre

        Le le texte commence.

        \(longue)

        Le document présente le projet. Ensuite le document décrit le budget.

        Il faut que que tout soit prêt.

        ```
        code code
        ```

        [un lien](https://exemple.ch/document/document)
        """
        let r = Relecture.remarques(md)
        #expect(r.filter { $0.genre == .phraseLongue }.count == 1)
        let doubles = r.filter { $0.genre == .motDouble }.map(\.extrait)
        #expect(doubles.contains("Le le"))
        #expect(doubles.contains("que que"))
        #expect(!doubles.contains("code code"))
        #expect(!doubles.contains("très très"))
        let reps = r.filter { $0.genre == .repetition }
        #expect(reps.count == 1)
        #expect((md as NSString).substring(with: reps[0].plage) == "document")
        // Le mot d'un titre repris dans la phrase qui suit n'est pas une répétition.
        #expect(Relecture.remarques("## Le chantier\n\nLe chantier du pont a commencé.").isEmpty)
        // Les positions sont celles du texte d'origine.
        for x in r where x.genre == .motDouble {
            #expect((md as NSString).substring(with: x.plage) == x.extrait)
        }
    }

    @Test func retrouverUnExtrait() {
        let t = "Le chantier du pont a commencé le 3 mars 2025. Le pont, ouvert le 3 mai 2025 au début des travaux, reliera les rives."
        let ns = t as NSString
        #expect(Relecture.retrouver("« le 3 mars 2025 »", dans: t).map(ns.substring) == "le 3 mars 2025")
        #expect(Relecture.retrouver("LE PONT, OUVERT", dans: t).map(ns.substring) == "Le pont, ouvert")
        // Les premiers mots, puis jusqu'à la fin de la phrase.
        #expect(Relecture.retrouver("Le pont, ouvert le 3 mai 2025 au début du chantier", dans: t).map(ns.substring)
                == "Le pont, ouvert le 3 mai 2025 au début des travaux, reliera les rives.")
        #expect(Relecture.retrouver("rien de tel ici", dans: t) == nil)
    }
}

/// 1.7 (1 ter) — Une diapositive : ses notes, un paragraphe qui en devient une, la coupe en deux.
struct DiapositiveIATests {
    @Test func lesNotesDUneDiapositive() {
        let d = "<!-- okia:masquee -->\n## Titre\n\n- a\n<!-- ia: une consigne -->\n\n<!--\nCe que je dis.\n-->"
        let (c, n) = DiapositiveIA.separer(d)
        #expect(n == "Ce que je dis.")
        #expect(c == "<!-- okia:masquee -->\n## Titre\n\n- a\n<!-- ia: une consigne -->")
        #expect(DiapositiveIA.avecNotes("## T", "un -- deux") == "## T\n\n<!--\nun — deux\n-->")
        #expect(DiapositiveIA.avecNotes("## T", " ") == "## T")
    }

    @Test func unParagrapheDevientUneDiapositive() {
        let t = "## Avant\n\nUn paragraphe.\n\nUn autre."
        let ns = t as NSString
        let b = DiapositiveIA.bords(ns.range(of: "Un paragraphe."), dans: t)
        #expect(b.avant && b.apres)
        let seul = "Intro\n\n---\n\nLe paragraphe."
        let b2 = DiapositiveIA.bords((seul as NSString).range(of: "Le paragraphe."), dans: seul)
        #expect(!b2.avant && !b2.apres)
        #expect(DiapositiveIA.depuisParagraphe(titre: "« Le pont »", puces: ["- Début en mars", " "], paragraphe: "Le texte.",
                                               avant: true, apres: false)
                == "---\n\n## Le pont\n\n- Début en mars\n\n<!--\nLe texte.\n-->")
    }

    @Test func couperUneDiapositive() {
        let d = "<!-- okia:masquee -->\n## Les villes\n\n- Genève\n- Paris\n- Rome\n- Berne\n\n<!--\nLa note.\n-->"
        let r = DiapositiveIA.couper(d)
        #expect(r == "<!-- okia:masquee -->\n## Les villes\n\n- Genève\n- Paris\n\n<!--\nLa note.\n-->\n\n---\n\n<!-- okia:masquee -->\n## Les villes (suite)\n\n- Rome\n- Berne")
        // Un bloc de code n'est jamais coupé ; un seul bloc : rien à couper.
        #expect(DiapositiveIA.couper("## T\n\n```\na\n\nb\n```") == nil)
        let p = DiapositiveIA.couper("Premier paragraphe assez long.\n\nSecond paragraphe assez long.")
        #expect(p == "Premier paragraphe assez long.\n\n---\n\nSecond paragraphe assez long.")
    }
}
