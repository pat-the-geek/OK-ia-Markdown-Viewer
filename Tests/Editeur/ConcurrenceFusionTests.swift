import Testing

/// 1.7 — Les accès simultanés, côté fusion (Patrick, 15/12/2026 : « une série de tests automatisés
/// pour vérifier les problèmes d'accès simultané que nous avons rencontrés »). Le même document écrit
/// à plusieurs endroits à la fois : le Mac, l'iPhone, l'iPad, un assistant. Ce qu'on a vu :
///   • build 313 — deux appareils écrivaient le même document : le dernier écrasait l'autre ;
///   • build 318 — seul à écrire, sur un appareil relié : « Ce document a changé ailleurs », parce
///     que le Mac rendait le texte sans son dernier retour à la ligne.
/// Ici, la logique pure (`FusionTextes`), sur beaucoup de cas tirés au sort (graine fixe : un échec
/// se rejoue à l'identique). Le reste — le Mac, l'appareil relié, l'éditeur ouvert, en vrai et en
/// même temps — est dans les essais MCP (Tests/MCP/essais.py, « course »).

/// Un tirage au sort qui se rejoue : la même graine, les mêmes cas.
private struct Tirage {
    var etat: UInt64
    init(_ graine: UInt64) { etat = graine &* 0x9E37_79B9_7F4A_7C15 | 1 }
    mutating func suivant() -> UInt64 {
        etat ^= etat << 13; etat ^= etat >> 7; etat ^= etat << 17
        return etat
    }
    mutating func entier(_ n: Int) -> Int { Int(suivant() % UInt64(n)) }
    /// Des indices distincts, mélangés.
    mutating func melange(_ n: Int) -> [Int] {
        var t = Array(0..<n)
        for i in stride(from: n - 1, to: 0, by: -1) { t.swapAt(i, entier(i + 1)) }
        return t
    }
}

/// Un document de `n` paragraphes, un par ligne, séparés par une ligne vide (le Markdown de l'éditeur).
private func document(_ n: Int, fin: String = "\n") -> String {
    "# Titre\n\n" + (0..<n).map { "Paragraphe \($0)." }.joined(separator: "\n\n") + fin
}

/// Le document où les paragraphes `indices` sont réécrits par `qui`.
private func reecrit(_ texte: String, _ indices: [Int], par qui: String) -> String {
    var t = texte
    for i in indices {
        t = t.replacingOccurrences(of: "Paragraphe \(i).\n", with: "Paragraphe \(i), réécrit par \(qui).\n")
        if t.hasSuffix("Paragraphe \(i).") {
            t = String(t.dropLast("Paragraphe \(i).".count)) + "Paragraphe \(i), réécrit par \(qui)."
        }
    }
    return t
}

// MARK: - Deux appareils, des paragraphes différents (build 313)

/// 300 tirages : deux appareils réécrivent chacun des paragraphes différents (voisins compris) ; la
/// fusion garde tout, et ne dépend pas de l'ordre des deux côtés.
@Test func deuxAppareilsDesParagraphesDifferentsTirageAuSort() {
    var tirage = Tirage(313)
    for cas in 0..<300 {
        let n = 3 + tirage.entier(14)
        let base = document(n)
        let ordre = tirage.melange(n)
        let coupe = 1 + tirage.entier(n - 1)
        let a = Array(ordre[..<coupe].prefix(1 + tirage.entier(coupe)))
        let b = Array(ordre[coupe...].prefix(1 + tirage.entier(n - coupe)))
        let mien = reecrit(base, a, par: "l'iPhone")
        let autre = reecrit(base, b, par: "le Mac")
        let attendu = reecrit(reecrit(base, a, par: "l'iPhone"), b, par: "le Mac")
        let f = FusionTextes.fusionner(base: base, mien: mien, autre: autre)
        #expect(f == attendu, "cas \(cas) : n=\(n), iPhone \(a), Mac \(b)")
        #expect(FusionTextes.fusionner(base: base, mien: autre, autre: mien) == attendu,
                "cas \(cas) : la fusion dépend de l'ordre")
    }
}

/// 200 tirages : le même paragraphe réécrit différemment des deux côtés n'est jamais fusionné en
/// silence — l'utilisateur choisit (nil), quoi qu'il y ait d'autre autour.
@Test func leMemeParagrapheDesDeuxCotesTirageAuSort() {
    var tirage = Tirage(314)
    for cas in 0..<200 {
        let n = 2 + tirage.entier(14)
        let base = document(n)
        let commun = tirage.entier(n)
        let autres = tirage.melange(n).filter { $0 != commun }
        let a = [commun] + autres.prefix(tirage.entier(3))
        let mien = reecrit(base, a, par: "l'iPad")
        let autre = reecrit(base, [commun], par: "le Mac")
        #expect(FusionTextes.fusionner(base: base, mien: mien, autre: autre) == nil, "cas \(cas) : n=\(n), commun \(commun)")
    }
}

/// Trois appareils partis de la même version, chacun son paragraphe : fusionnés deux à deux, dans
/// n'importe quel ordre, ils arrivent au même texte, qui garde les trois (le Mac, l'iPhone, l'iPad).
@Test func troisAppareilsConvergentDansToutOrdre() {
    let base = document(9)
    let ecrits = [("le Mac", 1), ("l'iPhone", 4), ("l'iPad", 8)].map { reecrit(base, [$0.1], par: $0.0) }
    let attendu = reecrit(reecrit(reecrit(base, [1], par: "le Mac"), [4], par: "l'iPhone"), [8], par: "l'iPad")
    let ordres = [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]]
    for o in ordres {
        // Le premier arrive sur le Mac ; les suivants fusionnent avec ce qui y est, depuis la base.
        var surLeMac = ecrits[o[0]]
        for k in o.dropFirst() {
            guard let f = FusionTextes.fusionner(base: base, mien: ecrits[k], autre: surLeMac) else {
                Issue.record("ordre \(o) : pas de fusion"); return
            }
            surLeMac = f
        }
        #expect(surLeMac == attendu, "ordre \(o)")
    }
}

/// Un appareil écrit plusieurs fois de suite pendant que le Mac change ailleurs : à chaque tour,
/// l'appareil fusionne depuis la dernière version connue, et rien ne se perd d'un tour à l'autre
/// (ce que fait `ClientMac` quand le Mac répond « changed »).
@Test func desToursDeFusionSuccessifsNePerdentRien() {
    var surLeMac = document(12)
    var connu = surLeMac
    var ici = connu
    for tour in 0..<6 {
        ici = reecrit(ici, [2 * tour], par: "l'iPhone")
        surLeMac = reecrit(surLeMac, [2 * tour + 1], par: "le Mac")
        guard let f = FusionTextes.fusionner(base: connu, mien: ici, autre: surLeMac) else {
            Issue.record("tour \(tour) : pas de fusion"); return
        }
        surLeMac = f; connu = f; ici = f
    }
    for i in 0..<12 {
        #expect(surLeMac.contains("Paragraphe \(i), réécrit par \(i % 2 == 0 ? "l'iPhone" : "le Mac")."), "paragraphe \(i) perdu")
    }
}

/// Des paragraphes ajoutés à deux endroits différents, des deux côtés : les deux restent.
@Test func desAjoutsADeuxEndroitsDifferents() {
    let base = document(8)
    let mien = base.replacingOccurrences(of: "Paragraphe 1.\n", with: "Paragraphe 1.\n\nAjouté sur l'iPhone.\n")
    let autre = base.replacingOccurrences(of: "Paragraphe 6.\n", with: "Paragraphe 6.\n\nAjouté sur le Mac.\n")
    let f = FusionTextes.fusionner(base: base, mien: mien, autre: autre)
    #expect(f == mien.replacingOccurrences(of: "Paragraphe 6.\n", with: "Paragraphe 6.\n\nAjouté sur le Mac.\n"))
}

/// Un paragraphe retiré d'un côté, un autre loin de là réécrit de l'autre : les deux comptent.
@Test func unRetraitEtUneReecritureLoinDeLa() {
    let base = document(10)
    let mien = base.replacingOccurrences(of: "Paragraphe 2.\n\n", with: "")
    let autre = reecrit(base, [8], par: "le Mac")
    #expect(FusionTextes.fusionner(base: base, mien: mien, autre: autre) == reecrit(mien, [8], par: "le Mac"))
}

// MARK: - Les blancs de la fin (build 318)

/// Les fins que le Mac peut rendre (journal des révisions retiré avec les blancs qui le précèdent,
/// un éditeur qui ajoute un retour) : aucune n'est un changement venu d'ailleurs.
private let fins = ["", "\n", "\n\n", "\n\n\n", " \n", "\t\n", "\n \n", "  "]

@Test func lesBlancsDeLaFinNeSontJamaisUnConflit() {
    let base = document(5)
    let tape = base.replacingOccurrences(of: "Paragraphe 4.", with: "Paragraphe 4, et la suite tapée ici.")
    let corps = String(FusionTextes.sansFin(base))
    for f in fins {
        // Le Mac rend la base avec une autre fin ; une frappe dans le dernier paragraphe passe.
        #expect(FusionTextes.fusionner(base: base, mien: tape, autre: corps + f) == tape, "fin du Mac \(f.debugDescription)")
        // Et dans l'autre sens : l'appareil n'a touché qu'aux blancs, le Mac a écrit.
        #expect(FusionTextes.fusionner(base: base, mien: corps + f, autre: tape) == tape, "fin d'ici \(f.debugDescription)")
    }
}

/// La même frappe, mais la base elle-même sans retour final (un document créé sur le Mac) : pareil.
@Test func lesBlancsDeLaFinQuandLaBaseNEnAPas() {
    let base = document(5, fin: "")
    let tape = base + " Et la suite."
    for f in fins {
        #expect(FusionTextes.fusionner(base: base, mien: tape, autre: base + f) == tape, "fin \(f.debugDescription)")
    }
}

/// Une vraie écriture au milieu, plus une fin différente : la fusion garde la vraie écriture et la
/// frappe d'ici ; la fin n'empêche rien.
@Test func uneVraieEcritureEtUneFinDifferente() {
    let base = document(8)
    let ici = reecrit(base, [7], par: "l'iPhone")
    let mac = String(FusionTextes.sansFin(reecrit(base, [2], par: "le Mac")))
    let f = FusionTextes.fusionner(base: base, mien: ici, autre: mac)
    #expect(f != nil)
    #expect(f?.contains("Paragraphe 2, réécrit par le Mac.") == true)
    #expect(f?.contains("Paragraphe 7, réécrit par l'iPhone.") == true)
}

/// `sansFin` ne retire que des blancs : jamais un mot, une ponctuation, un caractère accentué.
@Test func sansFinNeRetireQueDesBlancs() {
    #expect(FusionTextes.sansFin("Fin.\n \t\n") == "Fin.")
    #expect(FusionTextes.sansFin("Café") == "Café")
    #expect(FusionTextes.sansFin("Émoji 👍🏽\n") == "Émoji 👍🏽")
    #expect(FusionTextes.sansFin("\n\n") == "")
    #expect(FusionTextes.sansFin("") == "")
}

// MARK: - Le curseur quand le texte d'un autre appareil entre (build 313)

/// Des accents et des émojis avant le curseur (plusieurs unités UTF-16) : il reste au même endroit
/// de son paragraphe quand un paragraphe d'avant s'allonge.
@Test func leCurseurSuitMalgreLesEmojis() {
    let ancien = "Été 🌞.\n\nDeux 👨‍👩‍👧 ici.\n\nTrois."
    let nouveau = "Été 🌞, et l'iPad a écrit 🎉.\n\nDeux 👨‍👩‍👧 ici.\n\nTrois."
    let avant = "Été 🌞.\n\nDeux 👨‍👩‍👧 i"
    let apres = "Été 🌞, et l'iPad a écrit 🎉.\n\nDeux 👨‍👩‍👧 i"
    #expect(FusionTextes.deplacer(avant.utf16.count, de: ancien, vers: nouveau) == apres.utf16.count)
}

/// Le curseur ne sort jamais du texte, même quand l'autre appareil en a retiré la plus grande part.
@Test func leCurseurResteDansLeTexte() {
    var tirage = Tirage(320)
    for _ in 0..<200 {
        let ancien = document(2 + tirage.entier(10))
        let nouveau = document(1 + tirage.entier(3))
        let place = tirage.entier(ancien.utf16.count + 1)
        let r = FusionTextes.deplacer(place, de: ancien, vers: nouveau)
        #expect(r >= 0 && r <= nouveau.utf16.count, "place \(place) → \(r) sur \(nouveau.utf16.count)")
    }
}

// MARK: - Des paragraphes supprimés (Patrick, 15/12/2026 : « Vérifie la suppression de paragraphe »)

/// Le document sans les paragraphes `indices` (le paragraphe et la ligne vide qui le suit ; le
/// dernier, avec la ligne vide qui le précède).
private func supprime(_ texte: String, _ indices: [Int]) -> String {
    var t = texte
    for i in indices {
        if t.contains("Paragraphe \(i).\n\n") {
            t = t.replacingOccurrences(of: "Paragraphe \(i).\n\n", with: "")
        } else {
            t = t.replacingOccurrences(of: "\n\nParagraphe \(i).", with: "")
        }
    }
    return t
}

/// Un paragraphe supprimé d'un côté, un autre réécrit de l'autre, avec au moins un paragraphe
/// intact entre eux : la suppression tient, la réécriture aussi, dans les deux sens.
@Test func uneSuppressionEtUneReecritureSepareesSeFusionnent() {
    let base = document(10)
    for (sup, ecr) in [(2, 5), (5, 2), (0, 9), (9, 0), (4, 7)] {
        let mien = supprime(base, [sup])
        let autre = reecrit(base, [ecr], par: "le Mac")
        let attendu = reecrit(supprime(base, [sup]), [ecr], par: "le Mac")
        #expect(FusionTextes.fusionner(base: base, mien: mien, autre: autre) == attendu, "supprimé \(sup), réécrit \(ecr)")
        #expect(FusionTextes.fusionner(base: base, mien: autre, autre: mien) == attendu, "supprimé \(sup), réécrit \(ecr), à l'envers")
    }
}

/// Un paragraphe supprimé d'un côté et réécrit de l'autre : jamais de choix en silence — ni la
/// réécriture perdue, ni le paragraphe ressuscité. L'utilisateur choisit (nil).
@Test func supprimeIciReecritLaBasNeSeFusionnePas() {
    let base = document(8)
    for i in 0..<8 {
        #expect(FusionTextes.fusionner(base: base, mien: supprime(base, [i]), autre: reecrit(base, [i], par: "le Mac")) == nil, "paragraphe \(i)")
        #expect(FusionTextes.fusionner(base: base, mien: reecrit(base, [i], par: "l'iPad"), autre: supprime(base, [i])) == nil, "paragraphe \(i), à l'envers")
    }
}

/// Le même paragraphe supprimé des deux côtés : supprimé une fois, rien d'autre ne bouge.
@Test func laMemeSuppressionDesDeuxCotes() {
    let base = document(8)
    for i in 0..<8 {
        let s = supprime(base, [i])
        #expect(FusionTextes.fusionner(base: base, mien: s, autre: s) == s, "paragraphe \(i)")
    }
}

/// Deux paragraphes différents supprimés, un de chaque côté, loin l'un de l'autre : les deux partent.
@Test func deuxSuppressionsDifferentes() {
    let base = document(10)
    #expect(FusionTextes.fusionner(base: base, mien: supprime(base, [1]), autre: supprime(base, [7])) == supprime(base, [1, 7]))
    #expect(FusionTextes.fusionner(base: base, mien: supprime(base, [0, 3]), autre: supprime(base, [6, 9])) == supprime(base, [0, 3, 6, 9]))
}

/// Supprimer le dernier paragraphe pendant que le Mac rend une autre fin de texte : la suppression
/// tient, ce n'est pas un conflit (le build 318 et la suppression ensemble).
@Test func supprimerLeDernierParagrapheAvecUneAutreFin() {
    let base = document(5)
    let mien = supprime(base, [4]) + "\n"
    for f in fins {
        let autre = String(FusionTextes.sansFin(base)) + f
        let r = FusionTextes.fusionner(base: base, mien: mien, autre: autre)
        #expect(r.map { FusionTextes.sansFin($0) } == FusionTextes.sansFin(mien), "fin du Mac \(f.debugDescription)")
    }
}

/// Tirage au sort de 400 cas mêlant réécritures, suppressions et ajouts, des deux côtés, sur des
/// paragraphes différents. La fusion a deux réponses permises : le texte exact qui garde tout, ou nil
/// (l'utilisateur choisit). Jamais un troisième texte — un paragraphe supprimé qui revient, une
/// écriture perdue. Et quand les changements sont séparés par un paragraphe intact, elle fusionne.
@Test func suppressionsReecrituresEtAjoutsTirageAuSort() {
    var tirage = Tirage(321)
    var fusionnes = 0, separes = 0
    for cas in 0..<400 {
        let n = 4 + tirage.entier(12)
        let base = document(n)
        let ordre = tirage.melange(n)
        let coupe = 1 + tirage.entier(n - 1)
        let a = Array(ordre[..<coupe].prefix(1 + tirage.entier(min(3, coupe))))
        let b = Array(ordre[coupe...].prefix(1 + tirage.entier(min(3, n - coupe))))
        // Chaque côté : une seule sorte de geste (réécrire, supprimer, ajouter après).
        func geste(_ t: String, _ ix: [Int], _ sorte: Int, _ qui: String) -> String {
            switch sorte {
            case 0: return reecrit(t, ix, par: qui)
            case 1: return supprime(t, ix)
            default:
                var r = t
                for i in ix {
                    r = r.replacingOccurrences(of: "Paragraphe \(i).\n", with: "Paragraphe \(i).\n\nAjouté par \(qui) après \(i).\n")
                }
                return r
            }
        }
        let sa = tirage.entier(3), sb = tirage.entier(3)
        let mien = geste(base, a, sa, "l'iPhone")
        let autre = geste(base, b, sb, "le Mac")
        let attendu = geste(geste(base, a, sa, "l'iPhone"), b, sb, "le Mac")
        let f = FusionTextes.fusionner(base: base, mien: mien, autre: autre)
        #expect(f == nil || f == attendu, "cas \(cas) : n=\(n), iPhone \(sa) \(a), Mac \(sb) \(b)")
        if f != nil { fusionnes += 1 }
        // Séparés par au moins un paragraphe intact : la fusion doit se faire.
        let touches = Set(a + b)
        let colles = a.contains { i in b.contains { abs($0 - i) <= 1 } }
        if !colles && touches.count == a.count + b.count {
            separes += 1
            #expect(f == attendu, "cas \(cas) : changements séparés, pas de fusion — iPhone \(sa) \(a), Mac \(sb) \(b)")
        }
    }
    #expect(fusionnes > 100 && separes > 50, "trop peu de cas utiles : \(fusionnes) fusionnés, \(separes) séparés")
}
