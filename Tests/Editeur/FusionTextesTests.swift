import Testing

/// 1.7, build 313 — La fusion de deux versions d'un document écrites sur deux appareils (`FusionTextes`).

private let base = "# Titre\n\nUn.\n\nDeux.\n\nTrois.\n\nQuatre.\n"

@Test func deuxParagraphesDifferentsSeFusionnent() {
    let ici = base.replacingOccurrences(of: "Un.", with: "Un, modifié ici.")
    let la = base.replacingOccurrences(of: "Quatre.", with: "Quatre, modifié là-bas.")
    #expect(FusionTextes.fusionner(base: base, mien: ici, autre: la)
            == base.replacingOccurrences(of: "Un.", with: "Un, modifié ici.").replacingOccurrences(of: "Quatre.", with: "Quatre, modifié là-bas."))
}

@Test func leMemeParagrapheNeSeFusionnePas() {
    let ici = base.replacingOccurrences(of: "Un.", with: "Un A.")
    let la = base.replacingOccurrences(of: "Un.", with: "Un B.")
    #expect(FusionTextes.fusionner(base: base, mien: ici, autre: la) == nil)
}

@Test func leMemeChangementDesDeuxCotes() {
    let ici = base.replacingOccurrences(of: "Un.", with: "Un A.")
    #expect(FusionTextes.fusionner(base: base, mien: ici, autre: ici) == ici)
}

@Test func deuxLignesVoisinesNeSeFusionnentPas() {
    #expect(FusionTextes.fusionner(base: "a\nb\nc\nd", mien: "a\nB\nc\nd", autre: "a\nb\nC\nd") == nil)
}

@Test func deuxAjoutsALaFinNeSeFusionnentPas() {
    #expect(FusionTextes.fusionner(base: base, mien: base + "Cinq.\n", autre: base + "Six.\n") == nil)
}

@Test func unRetraitEtUneModificationAilleurs() {
    let ici = base.replacingOccurrences(of: "Deux.\n\n", with: "")
    let la = base.replacingOccurrences(of: "Quatre.", with: "Quatre bis.")
    #expect(FusionTextes.fusionner(base: base, mien: ici, autre: la) == ici.replacingOccurrences(of: "Quatre.", with: "Quatre bis."))
}

@Test func unCoteInchangeDonneLAutre() {
    #expect(FusionTextes.fusionner(base: base, mien: base, autre: base + "x") == base + "x")
    #expect(FusionTextes.fusionner(base: base, mien: base + "x", autre: base) == base + "x")
}

@Test func leCurseurSuitSonParagraphe() {
    let ancien = "Un.\n\nDeux.\n\nTrois."
    let nouveau = "Un, plus long.\n\nDeux.\n\nTrois, aussi."
    // Le curseur après « De » de « Deux » : décalé de la longueur ajoutée au premier paragraphe.
    let place = ("Un.\n\nDe" as String).utf16.count
    #expect(FusionTextes.deplacer(place, de: ancien, vers: nouveau) == ("Un, plus long.\n\nDe" as String).utf16.count)
}

@Test func leCurseurDansUneLigneChangee() {
    let ancien = "Un.\n\nDeux.\n\nTrois."
    let nouveau = "Un.\n\nDeux, réécrit.\n\nTrois."
    #expect(FusionTextes.deplacer(("Un.\n\nDeu" as String).utf16.count, de: ancien, vers: nouveau) == ("Un.\n\n" as String).utf16.count)
}

/// Patrick, 14/12/2026 — seul à écrire, sur un Mac relié : le Mac rend le texte sans son dernier
/// retour à la ligne (il retire le journal des révisions avec les blancs qui le précèdent). Une frappe
/// dans le dernier paragraphe n'est pas un conflit.
@Test func unRetourALaLigneEnMoinsNEstPasUnConflit() {
    let ici = base.replacingOccurrences(of: "Quatre.", with: "Quatre, et la suite tapée ici.")
    let duMac = String(base.dropLast())
    #expect(FusionTextes.fusionner(base: base, mien: ici, autre: duMac) == ici)
}
