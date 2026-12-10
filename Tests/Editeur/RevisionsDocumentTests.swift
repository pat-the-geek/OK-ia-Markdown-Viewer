import Foundation
import Testing

/// 1.7 (1 sexies) — Les révisions inscrites dans le fichier (`RevisionsDocument`) : le bloc caché se
/// lit et se retire, une écriture s'y note, une séance s'allonge, un changement fait ailleurs se voit,
/// un changement d'assistant s'annule.

private let plan = "# Plan de test\n\n## iPad\n\n- Ouvrir un document\n\n## Mac\n\n- Lancer l'app\n"

private func assistant(_ geste: RevisionsDocument.Geste = .retouche, raison: String? = nil) -> RevisionsDocument.Nouvelle {
    RevisionsDocument.Nouvelle(qui: .assistant, nom: "Claude", geste: geste, raison: raison, passages: true)
}

@Test func leBlocSeLitEtSeRetire() throws {
    let j = try #require(RevisionsDocument.noter(assistant(), dans: nil, avant: plan,
                                                 apres: plan.replacingOccurrences(of: "Lancer l'app", with: "Lancer l'app -- deux fois")))
    let bloc = try #require(RevisionsDocument.texteDuBloc(j))
    #expect(!bloc.dropFirst(4).dropLast(3).contains("--"), "pas de « -- » dans un commentaire HTML")
    let fichier = plan + "\n" + bloc + "\n"
    let (texte, relu) = RevisionsDocument.separer(fichier)
    #expect(texte == plan)
    #expect(relu == j)
    #expect(relu?.revisions.first?.apres == "- Lancer l'app -- deux fois")
    #expect(RevisionsDocument.brut(fichier) == bloc)
}

@Test func uneRetoucheGardeSesPassagesEtSaSection() throws {
    let apres = plan.replacingOccurrences(of: "- Ouvrir un document", with: "- Ouvrir un document long")
    let j = try #require(RevisionsDocument.noter(assistant(raison: "précision"), dans: nil, avant: plan, apres: apres))
    let r = try #require(j.revisions.first)
    #expect(r.qui == .assistant && r.nom == "Claude" && r.geste == .retouche)
    #expect(r.sections == ["iPad"])
    #expect(r.avant == "- Ouvrir un document" && r.apres == "- Ouvrir un document long")
    #expect(r.ajoutees == 1 && r.retirees == 1)
    #expect(r.raison == "précision")
    #expect(r.annulable)
}

@Test func unPassageRetireNEstPasGarde() throws {
    let apres = plan.replacingOccurrences(of: "- Lancer l'app\n", with: "")
    let r = try #require(RevisionsDocument.noter(assistant(), dans: nil, avant: plan, apres: apres)?.revisions.first)
    #expect(r.avant == nil)
    #expect(r.apres == "")
    #expect(!r.annulable)
}

@Test func uneImageIntegreeNEstPasGardee() throws {
    let apres = plan + "\n![x](data:image/png;base64,AAAA)\n"
    let r = try #require(RevisionsDocument.noter(assistant(.ajout), dans: nil, avant: plan, apres: apres)?.revisions.first)
    #expect(r.apres == nil && r.avant == nil)
}

@Test func unAjoutSAnnule() throws {
    let apres = plan.replacingOccurrences(of: "## Mac", with: "- Fermer\n\n## Mac")
    let j = try #require(RevisionsDocument.noter(assistant(.ajout), dans: nil, avant: plan, apres: apres))
    let r = try #require(j.revisions.first)
    #expect(try RevisionsDocument.annuler(r, dans: apres).get() == plan)
    // Le passage a changé depuis : refusé.
    let retouche = apres.replacingOccurrences(of: "- Fermer", with: "- Fermer tout")
    #expect(throws: RevisionsDocument.RefusAnnulation.self) { try RevisionsDocument.annuler(r, dans: retouche).get() }
}

@Test func uneRetoucheSAnnule() throws {
    let apres = plan.replacingOccurrences(of: "Lancer l'app", with: "Lancer md Viewer")
    let r = try #require(RevisionsDocument.noter(assistant(), dans: nil, avant: plan, apres: apres)?.revisions.first)
    #expect(try RevisionsDocument.annuler(r, dans: apres).get() == plan)
}

@Test func uneSeanceDeLEditeurSAllonge() throws {
    let t1 = plan + "\nUn\n", t2 = plan + "\nUn\nDeux\n"
    let n1 = RevisionsDocument.Nouvelle(qui: .vous, nom: "iPad", geste: .ecriture, seance: "s1", ajouteesSeance: 1, retireesSeance: 0)
    let j1 = try #require(RevisionsDocument.noter(n1, dans: nil, avant: plan, apres: t1, date: Date(timeIntervalSince1970: 1_000)))
    var n2 = n1
    n2.ajouteesSeance = 2
    let j2 = try #require(RevisionsDocument.noter(n2, dans: j1, avant: t1, apres: t2, date: Date(timeIntervalSince1970: 9_000)))
    #expect(j2.revisions.count == 1)
    let r = try #require(j2.revisions.first)
    #expect(r.debut == Date(timeIntervalSince1970: 1_000) && r.fin == Date(timeIntervalSince1970: 9_000))
    #expect(r.ajoutees == 2)
    #expect(r.avant == nil && r.apres == nil, "l'éditeur ne garde pas de passages")
    // Une autre séance : une autre révision.
    var n3 = n2
    n3.seance = "s2"
    let j3 = try #require(RevisionsDocument.noter(n3, dans: j2, avant: t2, apres: t2 + "Trois\n"))
    #expect(j3.revisions.count == 2)
}

@Test func unAppareilReliePrologeSaRevisionUneDemiHeure() throws {
    let n = RevisionsDocument.Nouvelle(qui: .appareil, nom: "Duo", geste: .ecriture)
    let t1 = plan + "A\n", t2 = t1 + "B\n", t3 = t2 + "C\n"
    let j1 = try #require(RevisionsDocument.noter(n, dans: nil, avant: plan, apres: t1, date: Date(timeIntervalSince1970: 0)))
    let j2 = try #require(RevisionsDocument.noter(n, dans: j1, avant: t1, apres: t2, date: Date(timeIntervalSince1970: 600)))
    #expect(j2.revisions.count == 1)
    #expect(j2.revisions[0].ajoutees == nil, "le compte d'une longue séance n'est pas connu")
    let j3 = try #require(RevisionsDocument.noter(n, dans: j2, avant: t2, apres: t3, date: Date(timeIntervalSince1970: 600 + 3_600)))
    #expect(j3.revisions.count == 2)
}

@Test func unChangementFaitAilleursSeNote() throws {
    let t1 = plan + "A\n"
    let j1 = try #require(RevisionsDocument.noter(assistant(.ajout), dans: nil, avant: plan, apres: t1))
    // Obsidian a écrit entre-temps.
    let ailleurs = t1 + "Écrit dans Obsidian\n"
    let j2 = try #require(RevisionsDocument.noter(assistant(.ajout), dans: j1, avant: ailleurs, apres: ailleurs + "B\n",
                                                  dateFichier: Date(timeIntervalSinceNow: -60)))
    #expect(j2.revisions.map(\.qui) == [.assistant, .externe, .assistant])
}

@Test func lesBlancsEtLesCommentairesNeComptentPas() {
    #expect(RevisionsDocument.empreinte("a\nb\n") == RevisionsDocument.empreinte("a\r\nb"))
    #expect(RevisionsDocument.empreinte("a\n\n<!--\nnote de l'orateur\n-->\n") == RevisionsDocument.empreinte("a\n"))
    // Une note de l'orateur seule : rien à noter.
    #expect(RevisionsDocument.noter(assistant(), dans: nil, avant: "a\n", apres: "a\n\n<!--\nnote\n-->\n") == nil)
}

@Test func auPlusCinquanteRevisions() throws {
    var j: RevisionsDocument.Journal?
    var t = plan
    for i in 0..<60 {
        let suivant = t + "ligne \(i)\n"
        j = RevisionsDocument.noter(assistant(.ajout), dans: j, avant: t, apres: suivant)
        t = suivant
    }
    let fin = try #require(j)
    #expect(fin.revisions.count == RevisionsDocument.maximum)
    #expect(fin.revisions.last?.apres == "ligne 59")
}

/// Un appareil relié reçoit du Mac le bloc seul (`brut`) : il se relit tel quel, une annulation
/// faite sur l'appareil comprise ; un bloc abîmé ne se lit pas.
@Test func leBlocRecuDuMacSeRelit() throws {
    let apres = plan + "\n| Build | OK |\n"
    let j1 = try #require(RevisionsDocument.noter(assistant(.ajout), dans: nil, avant: plan, apres: apres))
    let annule = try #require(j1.revisions.first?.id)
    let j2 = try #require(RevisionsDocument.noter(
        RevisionsDocument.Nouvelle(qui: .appareil, nom: "iPhone de test", geste: .annulation, annule: annule),
        dans: j1, avant: apres, apres: plan))
    let bloc = try #require(RevisionsDocument.brut(plan + "\n" + (RevisionsDocument.texteDuBloc(j2) ?? "") + "\n"))
    let relu = try #require(RevisionsDocument.lire("x\n\n" + bloc + "\n"))
    #expect(relu == j2)
    #expect(relu.revisions.last?.geste == .annulation && relu.revisions.last?.annule == annule)
    #expect(RevisionsDocument.lire("x\n\n" + bloc.replacingOccurrences(of: "\"revisions\"", with: "\"r\"") + "\n") == nil)
}
