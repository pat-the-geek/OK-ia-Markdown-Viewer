import Testing

/// 1.7 — La frappe Markdown de l'éditeur (`ListesMarkdown`), sans interface : un texte et la place
/// du curseur entrent, le texte modifié et le nouveau curseur sortent.
///
/// Notation : « | » marque le curseur. `"- un|"` puis Retour doit donner `"- un\n- |"`.
/// Les cas suivent les éditeurs de référence (CodeMirror, iA Writer) et ce que Patrick a validé à
/// la main sur le Duo (builds 259 et 260 : liste continuée au retour, puce / numéro / case
/// exclusifs).

// MARK: - Outils

/// « - un|deux » → (« - un deux », 4). Le curseur se compte en unités UTF-16, comme UITextView.
private func lire(_ s: String) -> (texte: String, pos: Int) {
    guard let r = s.range(of: "|") else { fatalError("pas de curseur « | » dans \(s)") }
    return (s.replacingCharacters(in: r, with: ""), s[..<r.lowerBound].utf16.count)
}

/// Le texte avec son curseur, dans la même notation.
private func ecrire(_ e: ListesMarkdown.Edition?) -> String? {
    guard let e else { return nil }
    let u = Array(e.texte.utf16)
    let avant = String(decoding: u[..<min(e.curseur, u.count)], as: UTF16.self)
    let apres = String(decoding: u[min(e.curseur, u.count)...], as: UTF16.self)
    return avant + "|" + apres
}

private func retour(_ s: String) -> String? { let (t, p) = lire(s); return ecrire(ListesMarkdown.retour(t, a: p)) }
private func effacer(_ s: String) -> String? { let (t, p) = lire(s); return ecrire(ListesMarkdown.effacer(t, a: p)) }
private func tab(_ s: String) -> String? { let (t, p) = lire(s); return ecrire(ListesMarkdown.niveau(t, a: p, sens: 1)) }
private func majTab(_ s: String) -> String? { let (t, p) = lire(s); return ecrire(ListesMarkdown.niveau(t, a: p, sens: -1)) }
private func renumeroter(_ s: String) -> String? {
    let (t, p) = lire(s); return ecrire(ListesMarkdown.renumeroter(.init(texte: t, curseur: p)))
}

// MARK: - Retour

@Suite("Retour")
struct Retour {
    @Test("reprend la marque", arguments: [
        ("- un|", "- un\n- |"),
        ("* un|", "* un\n* |"),
        ("+ un|", "+ un\n+ |"),
        ("1. un|", "1. un\n2. |"),
        ("1) un|", "1) un\n2) |"),
        ("9. neuf|", "9. neuf\n10. |"),
        ("- [ ] tâche|", "- [ ] tâche\n- [ ] |"),
        ("- [x] faite|", "- [x] faite\n- [ ] |"),
        ("> cité|", "> cité\n> |"),
        ("  - sous|", "  - sous\n  - |"),
    ])
    func marque(_ avant: String, _ apres: String) { #expect(retour(avant) == apres) }

    @Test("coupe la ligne au curseur, sans garder les blancs", arguments: [
        ("- un|deux", "- un\n- |deux"),
        ("- un  |deux", "- un\n- |deux"),
        ("1. un|deux", "1. un\n2. |deux"),
    ])
    func coupe(_ avant: String, _ apres: String) { #expect(retour(avant) == apres) }

    @Test("sur un élément vide : remonte d'un niveau ou ferme la liste", arguments: [
        ("- |", "\n|"),
        ("- un\n- |", "- un\n\n|"),
        ("- un\n  - |", "- un\n- |"),
        ("1. un\n   1. |", "1. un\n2. |"),
        ("> |", "\n|"),
    ])
    func vide(_ avant: String, _ apres: String) { #expect(retour(avant) == apres) }

    @Test("renumérote la suite")
    func renumerote() {
        #expect(retour("1. un|\n2. deux") == "1. un\n2. |\n3. deux")
    }

    @Test("laisse faire un Retour ordinaire", arguments: [
        "texte|",
        "-| un",          // le curseur dans la marque
        "```\n- un|",     // dans un bloc de code
        "-un|",           // pas d'espace : pas une liste
        "1.un|",
    ])
    func ordinaire(_ avant: String) { #expect(retour(avant) == nil) }
}

// MARK: - Effacer

@Suite("Effacer")
struct Effacer {
    @Test("juste après la marque, la marque part d'un coup", arguments: [
        ("- |", "|"),
        ("- [ ] |", "|"),
        ("1. |", "|"),
        ("> |", "|"),
        ("  - |", "  |"),
        ("- un\n- |", "- un\n|"),
    ])
    func marque(_ avant: String, _ apres: String) { #expect(effacer(avant) == apres) }

    @Test("renumérote après le retrait d'un numéro")
    func renumerote() {
        // « deux » prolonge l'élément 1 (continuation paresseuse) : « 3. » devient « 2. ».
        #expect(effacer("1. un\n2. |deux\n3. trois") == "1. un\n|deux\n2. trois")
    }

    @Test("laisse faire un effacement ordinaire", arguments: [
        "- u|n",
        "texte|",
        "```\n- |",
    ])
    func ordinaire(_ avant: String) { #expect(effacer(avant) == nil) }
}

// MARK: - Tab et Maj-Tab

@Suite("Niveaux")
struct Niveaux {
    @Test("Tab passe sous l'élément précédent")
    func tabPuce() {
        #expect(tab("- un\n- deux|") == "- un\n  - deux|")
    }

    @Test("Tab sur un numéro : repart de 1, aligné sur le contenu du parent")
    func tabNumero() {
        #expect(tab("1. un\n2. deux|") == "1. un\n   1. deux|")
    }

    @Test("Maj-Tab remonte d'un niveau")
    func majTabPuce() {
        #expect(majTab("- un\n  - deux|") == "- un\n- deux|")
    }

    @Test("rien à faire", arguments: [
        ("- un|", 1),          // le premier élément ne descend pas
        ("- un|", -1),         // déjà au premier niveau
        ("texte|", 1),
        ("> cité|", 1),
    ])
    func rien(_ avant: String, _ sens: Int) {
        #expect((sens > 0 ? tab(avant) : majTab(avant)) == nil)
    }
}

// MARK: - Renumérotation

@Suite("Renumérotation")
struct Renumerotation {
    @Test("chaque suite compte de un en un depuis son premier numéro", arguments: [
        ("|1. a\n5. b\n9. c", "|1. a\n2. b\n3. c"),
        ("|3. a\n1. b", "|3. a\n4. b"),
        ("|1. a\n   1. x\n   5. y\n2. b", "|1. a\n   1. x\n   2. y\n2. b"),
        ("|1. a\n\n5. b", "|1. a\n\n2. b"),      // liste aérée
    ])
    func suites(_ avant: String, _ apres: String) { #expect(renumeroter(avant) == apres) }

    @Test("ne touche ni aux puces ni au code", arguments: [
        "|- a\n- b",
        "|```\n1. a\n3. b\n```",
    ])
    func intact(_ avant: String) { #expect(renumeroter(avant) == avant) }
}

// MARK: - Les boutons de liste

@Suite("Boutons de liste")
struct Boutons {
    @Test("une seule sorte de liste par ligne (puce, numéro ou case)", arguments: [
        (["a", "b"], ListesMarkdown.Sorte.puce, ["- a", "- b"]),
        (["- a", "- b"], .puce, ["a", "b"]),                       // déjà toutes : retirée
        (["1. a", "2. b"], .tache, ["- [ ] a", "- [ ] b"]),        // remplacée, pas cumulée
        (["- [ ] a"], .numero, ["1. a"]),
        (["- [x] a"], .tache, ["a"]),
        (["a", "  b", "  c", "d"], .numero, ["1. a", "  1. b", "  2. c", "2. d"]),
        (["a", "", "b"], .puce, ["- a", "", "- b"]),
        ([""], .puce, ["- "]),
    ])
    func basculer(_ avant: [String], _ sorte: ListesMarkdown.Sorte, _ apres: [String]) {
        #expect(ListesMarkdown.basculer(avant, en: sorte) == apres)
    }
}

// MARK: - Coller une adresse

@Suite("Coller une adresse")
struct Coller {
    @Test("sur une sélection, l'adresse devient un lien")
    func lien() {
        #expect(ListesMarkdown.lienColle(selection: "md Viewer", colle: "https://ok-ia.ch")
                == "[md Viewer](https://ok-ia.ch)")
        #expect(ListesMarkdown.lienColle(selection: "ici", colle: "  https://ok-ia.ch/mdviewer/  ")
                == "[ici](https://ok-ia.ch/mdviewer/)")
    }

    @Test("collage ordinaire", arguments: [
        ("", "https://ok-ia.ch"),                       // pas de sélection
        ("deux\nlignes", "https://ok-ia.ch"),
        ("texte", "pas une adresse"),
        ("texte", "ftp://ok-ia.ch"),
        ("texte", "mailto:a@b.ch"),
        ("https://a.ch", "https://ok-ia.ch"),           // une adresse sur une adresse la remplace
    ])
    func ordinaire(_ selection: String, _ colle: String) {
        #expect(ListesMarkdown.lienColle(selection: selection, colle: colle) == nil)
    }
}

// MARK: - Reconnaître une ligne de liste

@Suite("Éléments")
struct Elements {
    @Test func numero() {
        let e = ListesMarkdown.element("12. douze")
        #expect(e?.numero == 12)
        #expect(e?.separateur == ".")
        #expect(e?.longueurMarque == 4)
    }

    @Test func caseACocher() {
        #expect(ListesMarkdown.element("- [X] faite")?.caseACocher == true)
        #expect(ListesMarkdown.element("> [ ] pas une case")?.caseACocher == false)
    }

    @Test("pas une liste", arguments: ["-x", "1.x", "texte", "", "#- titre"])
    func pasUneListe(_ l: String) { #expect(ListesMarkdown.element(l) == nil) }
}

// MARK: - Après la frappe (la feuille d'une pensée)

/// Le texte d'avant (avec « | ») et la touche : Retour (« \n ») ou Effacer (« ⌫ »).
private func frappe(_ s: String, _ touche: String) -> String? {
    let (t, p) = lire(s)
    let i = t.utf16.index(t.utf16.startIndex, offsetBy: p)
    let nouveau = touche == "⌫"
        ? String(t[..<t.utf16.index(before: i)]) + String(t[i...])
        : String(t[..<i]) + touche + String(t[i...])
    let curseur = touche == "⌫" ? p - 1 : p + 1
    return ecrire(ListesMarkdown.apresFrappe(t, nouveau, curseur: curseur))
}

@Suite("Après la frappe")
struct ApresFrappe {
    @Test("Retour reprend la marque", arguments: [
        ("- un|", "- un\n- |"),
        ("- [ ] tâche|", "- [ ] tâche\n- [ ] |"),
        ("- [x] faite|", "- [x] faite\n- [ ] |"),
        ("1. un|", "1. un\n2. |"),
        ("Courses\n- [ ] pain|\n- [ ] lait", "Courses\n- [ ] pain\n- [ ] |\n- [ ] lait"),
    ])
    func retour(_ avant: String, _ apres: String) { #expect(frappe(avant, "\n") == apres) }

    @Test("Retour sur un élément vide ferme la liste")
    func vide() { #expect(frappe("- [ ] pain\n- [ ] |", "\n") == "- [ ] pain\n\n|") }

    @Test("Effacer juste après la marque la retire", arguments: [
        ("- [ ] |", "|"),
        ("- |", "|"),
        ("texte\n- [ ] |suite", "texte\n|suite"),
    ])
    func effacer(_ avant: String, _ apres: String) { #expect(frappe(avant, "⌫") == apres) }

    @Test("sans le curseur : la fin de la ligne en cours")
    func sansCurseur() {
        let t = "Courses\n- [ ] pain\n- [ ] lait"
        let n = "Courses\n- [ ] pain\n\n- [ ] lait"
        #expect(ecrire(ListesMarkdown.apresFrappe(t, n)) == "Courses\n- [ ] pain\n- [ ] |\n- [ ] lait")
    }

    @Test("Retour au début d'un élément : un saut de ligne ordinaire")
    func debutElement() { #expect(frappe("- a\n|- b", "\n") == nil) }

    @Test("frappe ordinaire", arguments: ["texte|", "- un|deux"])
    func ordinaire(_ avant: String) {
        #expect(frappe(avant, "x") == nil)
        #expect(frappe("un|", "\n") == nil)
    }
}
