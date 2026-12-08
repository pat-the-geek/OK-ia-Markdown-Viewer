import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

// 1.7 — Dessiner le diagramme choisi dans la galerie à partir de ses données, dites en une phrase
// (Patrick, 8/12/2026 : « demander des données à utiliser pour dessiner le diagramme […] il faut
// que cela soit facile et instinctif » ; données par une phrase et Apple Intelligence seulement).
//
// Comme pour l'insertion : le modèle remplit une structure, le code écrit le Mermaid. Le diagramme
// est donc toujours de la sorte choisie et se dessine toujours. Les libellés passent par
// `mermaidSur` (sans accents ni signes, décision du 8/12/2026) : le fichier se lit aussi ailleurs.

extension InsertionIA {
    /// Le code Mermaid (sans les ``` ) d'un diagramme de la sorte `id` (celle de `ModeleMermaid`),
    /// dessiné d'après `phrase`. `contexte` : le passage du curseur.
    /// Un diagramme dessiné, et par qui.
    struct Dessin: Sendable {
        var code: String
        /// Rédigé par Private Cloud Compute (faux s'il a fallu se replier sur l'appareil).
        var parPCC = false
        /// Écrit librement par le modèle (Mermaid direct) : à faire dessiner avant de le garder.
        var libre = false
    }

    /// 1.7 — On parle au modèle jusqu'à ce que le diagramme soit juste (Patrick, 8/12/2026 :
    /// « on devrait pouvoir chatter avec le LLM jusqu'à ce que le diagramme soit ok »).
    ///
    /// `demandes` : tout ce que la personne a dit, dans l'ordre, la dernière étant la nouvelle.
    /// `actuel` : le diagramme tel qu'il est (nil au premier tour). Avec Private Cloud Compute
    /// (« ça doit pouvoir aider »), le modèle corrige le Mermaid lui-même : toute retouche est
    /// possible (sens d'une flèche, un nœud de plus…), et la page le fait dessiner avant de le
    /// garder. Sur l'appareil, ou si `libre` est faux, il remplit la structure de la sorte avec le
    /// diagramme actuel et la retouche, et le code écrit le Mermaid.
    static func diagramme(_ id: String, demandes: [String], actuel: String?, contexte: String,
                          pcc: Bool = false, libre: Bool = true) async throws -> Dessin {
        let liste = demandes.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard let derniere = liste.last else { throw Erreur.vide }
        #if canImport(FoundationModels) && !os(tvOS)
        let nuageVoulu = pcc && OptionPCC.disponible
        guard disponible || nuageVoulu else { throw Erreur.indisponible }
        let enNuage = nuageVoulu && !OptionPCC.quotaAtteint
        let trace = Suivi()
        if nuageVoulu && !enNuage { trace.replier() }
        let c = String(contexte.prefix(enNuage ? 6000 : 1500))
        let d: String
        if let actuel, !actuel.isEmpty {
            d = retouche(actuel, avant: Array(liste.dropLast().suffix(6)), maintenant: derniere)
        } else {
            d = derniere
        }
        let ecrireLibre = libre && enNuage && actuel != nil
        // Le modèle répond dans la langue des phrases de la personne, pas dans celle de la consigne.
        let code = await $nuage.withValue(enNuage) {
            await $langueDesDemandes.withValue(liste.joined(separator: " ")) { await $suivi.withValue(trace) {
                ecrireLibre ? await mermaidLibre(id, d, c, sorte: motCle(actuel ?? "")) : await dessiner(id, d, c)
            } }
        }
        guard let code, !code.isEmpty else { throw Erreur.echec }
        return Dessin(code: code, parPCC: enNuage && !trace.replie, libre: ecrireLibre && !trace.replie)
        #else
        throw Erreur.indisponible
        #endif
    }

    /// La demande d'une retouche : le diagramme actuel, ce qui a déjà été demandé, la nouvelle.
    nonisolated static func retouche(_ actuel: String, avant: [String], maintenant: String) -> String {
        var d = "The diagram as it is now, in Mermaid:\n" + actuel + "\n\n"
        if !avant.isEmpty {
            d += "Already asked, and done:\n" + avant.map { "- " + $0 }.joined(separator: "\n") + "\n\n"
        }
        return d + "Change now: " + maintenant + "\nKeep everything else exactly as it is: the same items, labels and values."
    }

    /// Le mot qui ouvre un diagramme Mermaid : « pie », « xychart-beta », « flowchart »…
    nonisolated static func motCle(_ code: String) -> String {
        code.split(whereSeparator: { $0 == " " || $0 == "\n" }).first.map(String.init) ?? ""
    }

    /// Le Mermaid écrit librement, nettoyé : sans clôtures ni accents (règle du 8/12/2026) ; nil
    /// s'il ne commence pas par la sorte attendue (`graph` vaut `flowchart`).
    nonisolated static func nettoyerLibre(_ reponse: String, sorte: String) -> String? {
        var t = reponse.trimmingCharacters(in: .whitespacesAndNewlines)
        if let debut = t.range(of: "```") {
            t = String(t[debut.lowerBound...])
            var l = t.components(separatedBy: "\n")
            l.removeFirst()
            if let fin = l.firstIndex(where: { $0.hasPrefix("```") }) { l = Array(l[..<fin]) }
            t = l.joined(separator: "\n")
        }
        var sortie = ""
        for c in t {
            if c.isASCII { sortie.append(c) }
            else if "’ʼ‘".contains(c) { sortie.append("'") }
            else if "“”«»".contains(c) { sortie.append(" ") }
            else if let latin = latinSansAccent(c) { sortie += latin }
            else { sortie.append(c) }
        }
        sortie = sortie.trimmingCharacters(in: .whitespacesAndNewlines)
        let m = motCle(sortie)
        let attendu = sorte == "graph" ? "flowchart" : sorte
        guard !m.isEmpty, m == attendu || (attendu == "flowchart" && m == "graph") else { return nil }
        return sortie
    }

    /// Les sortes que la phrase peut remplir (les branches Git n'ont pas de « données »).
    nonisolated static func diagrammeParPhrase(_ id: String) -> Bool { id != "git" }

    // MARK: Le Mermaid, écrit par le code

    /// Un nombre tel qu'on l'écrit : « 45 », « 2.5 ».
    nonisolated static func nombre(_ v: Double) -> String {
        guard v.isFinite else { return "0" }
        if v == v.rounded(), abs(v) < 1e15 { return String(Int64(v)) }
        return String(format: "%.2f", v).replacingOccurrences(of: #"0+$"#, with: "", options: .regularExpression)
    }

    nonisolated static func camembert(titre: String, valeurs: [(String, Double)]) -> String? {
        let v = valeurs.map { (mermaidSur($0.0), max(0, $0.1)) }.filter { !$0.0.isEmpty && $0.1 > 0 }
        guard !v.isEmpty else { return nil }
        var s = "pie"
        let t = mermaidSur(titre)
        if !t.isEmpty { s += " title \(t)" }
        for (l, x) in v.prefix(12) { s += "\n  \"\(l)\" : \(nombre(x))" }
        return s
    }

    nonisolated static func barres(titre: String, unite: String, valeurs: [(String, Double)]) -> String? {
        let v = valeurs.map { (mermaidSur($0.0), $0.1) }.filter { !$0.0.isEmpty }
        guard !v.isEmpty else { return nil }
        var s = "xychart-beta"
        let t = mermaidSur(titre)
        if !t.isEmpty { s += "\n  title \"\(t)\"" }
        s += "\n  x-axis [" + v.prefix(20).map { "\"\($0.0)\"" }.joined(separator: ", ") + "]"
        let u = mermaidSur(unite)
        let haut = max(1, (v.prefix(20).map(\.1).max() ?? 1) * 1.15)
        s += "\n  y-axis " + (u.isEmpty ? "" : "\"\(u)\" ") + "0 --> \(nombre(haut.rounded(.up)))"
        let serie = v.prefix(20).map { nombre($0.1) }.joined(separator: ", ")
        s += "\n  bar [\(serie)]\n  line [\(serie)]"
        return s
    }

    nonisolated static func radar(criteres: [String], elements: [(String, [Double])]) -> String? {
        let c = criteres.map(mermaidSur).filter { !$0.isEmpty }.prefix(10)
        guard c.count >= 3, !elements.isEmpty else { return nil }
        var s = "radar-beta\n  axis " + c.enumerated().map { "a\($0.offset)[\"\($0.element)\"]" }.joined(separator: ", ")
        var haut = 5.0
        for (i, e) in elements.prefix(6).enumerated() {
            let notes = (0..<c.count).map { k in k < e.1.count ? max(0, e.1[k]) : 0 }
            haut = max(haut, notes.max() ?? 0)
            let nom = mermaidSur(e.0).isEmpty ? "\(i + 1)" : mermaidSur(e.0)
            s += "\n  curve c\(i)[\"\(nom)\"]{" + notes.map(nombre).joined(separator: ", ") + "}"
        }
        return s + "\n  max \(nombre(haut.rounded(.up)))"
    }

    /// Le modèle met parfois le montant à la place de la cible (« loyer → 2000 ») : la part
    /// devient la cible, et la source le total que la phrase nomme avant ses deux-points
    /// (« Budget 10000 : loyer 2000… » → Budget → loyer). Vu le 8/12/2026.
    nonisolated static func reparerFlux(_ liens: [(String, String, Double)], phrase: String) -> [(String, String, Double)] {
        let chiffre = { (t: String) in Double(t.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "")) != nil }
        guard liens.contains(where: { chiffre($0.1) }) else { return liens }
        var total = phrase.split(separator: ":", maxSplits: 1).first.map(String.init) ?? ""
        total = total.filter { !$0.isNumber }.trimmingCharacters(in: .whitespacesAndNewlines)
        if total.isEmpty || total.count > 40 { total = "Total" }
        return liens.map { chiffre($0.1) ? (total, $0.0, $0.2) : $0 }
    }

    /// « Total 5000 : part 1500, autre part 800 ; reste 2700 » → Total → part, Total → autre part…
    /// Nil si la phrase n'a pas cette forme (un total, deux-points, au moins deux parts chiffrées).
    nonisolated static func fluxDeLaPhrase(_ phrase: String) -> [(String, String, Double)]? {
        let morceaux = phrase.split(separator: ":", maxSplits: 1).map(String.init)
        guard morceaux.count == 2 else { return nil }
        let total = morceaux[0].filter { !$0.isNumber && $0 != "'" && $0 != "’" }
            .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        guard !total.isEmpty, total.count <= 40 else { return nil }
        var liens: [(String, String, Double)] = []
        for part in morceaux[1].components(separatedBy: CharacterSet(charactersIn: ",;\n")) {
            let mots = part.split(separator: " ").map(String.init)
            guard let k = mots.lastIndex(where: { Double($0.replacingOccurrences(of: "'", with: "")) != nil }),
                  let v = Double(mots[k].replacingOccurrences(of: "'", with: "")), v > 0 else { continue }
            let nom = mots[..<k].joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
            guard !nom.isEmpty else { continue }
            liens.append((total, nom, v))
        }
        return liens.count >= 2 ? liens : nil
    }

    nonisolated static func sankey(_ liens: [(String, String, Double)]) -> String? {
        let l = liens.map { (mermaidSur($0.0), mermaidSur($0.1), $0.2) }
            .filter { !$0.0.isEmpty && !$0.1.isEmpty && $0.0 != $0.1 && $0.2 > 0 }
        guard !l.isEmpty else { return nil }
        return "sankey-beta\n" + l.prefix(30).map { "\($0.0),\($0.1),\(nombre($0.2))" }.joined(separator: "\n")
    }

    /// Un nom sans les alias que ce code écrit (« P1 as lecteur », « s2 », « C1 Livre ») : à une
    /// retouche, le modèle de l'appareil relit le Mermaid et les recopiait dans les noms (8/12/2026).
    nonisolated static func nomSansAlias(_ nom: String) -> String {
        var n = mermaidSur(nom)
        while let r = n.range(of: #"^(P|s|C)\d+( as)?( |$)"#, options: .regularExpression) {
            n.removeSubrange(r)
        }
        return n.trimmingCharacters(in: .whitespaces)
    }

    nonisolated static func sequence(participants: [String], messages: [(Int, Int, String, Bool)]) -> String? {
        let p = participants.map(nomSansAlias).filter { !$0.isEmpty }.prefix(8)
        guard p.count >= 2 else { return nil }
        var s = "sequenceDiagram"
        for (i, n) in p.enumerated() { s += "\n  participant P\(i + 1) as \(n)" }
        var nb = 0
        for (de, vers, texte, reponse) in messages where (1...p.count).contains(de) && (1...p.count).contains(vers) {
            let t = mermaidSur(texte)
            s += "\n  P\(de)\(reponse ? "-->>" : "->>")P\(vers): \(t.isEmpty ? " " : t)"
            nb += 1
            if nb == 20 { break }
        }
        return nb > 0 ? s : nil
    }

    nonisolated static func carteMentale(centre: String, branches: [(String, [String])]) -> String? {
        let c = mermaidSur(centre)
        guard !c.isEmpty, !branches.isEmpty else { return nil }
        var s = "mindmap\n  \(c)"
        for (b, feuilles) in branches.prefix(8) {
            let n = mermaidSur(b)
            guard !n.isEmpty else { continue }
            s += "\n    \(n)"
            // Le modèle recopiait la branche sous elle-même (« lieu » sous « lieu ») : ôté.
            for f in feuilles.prefix(5) { let x = mermaidSur(f); if !x.isEmpty, x.lowercased() != n.lowercased() { s += "\n      \(x)" } }
        }
        return s
    }

    nonisolated static func kanban(_ colonnes: [(String, [String])]) -> String? {
        guard !colonnes.isEmpty else { return nil }
        var s = "kanban"
        var n = 0
        for (i, (col, taches)) in colonnes.prefix(6).enumerated() {
            let c = mermaidSur(col)
            s += "\n  col\(i + 1)[\(c.isEmpty ? "\(i + 1)" : c)]"
            for t in taches.prefix(8) {
                let x = mermaidSur(t)
                guard !x.isEmpty else { continue }
                n += 1
                s += "\n    t\(n)[\(x)]"
            }
        }
        return s
    }

    /// Un planning : les tâches à la suite, à partir de la première date donnée (ou d'aujourd'hui).
    /// Les tâches s'enchaînent ; une date gardée pour une tâche suivante seulement si elle laisse
    /// un vide après la précédente. Une année que la phrase ne cite pas est celle du jour, ou la
    /// suivante si la date est déjà passée (le modèle mettait 2023 au « 10 décembre », 8/12/2026).
    nonisolated static func gantt(section: String, taches: [(String, String, Int)], phrase: String = "",
                                  aujourdhui: Date = Date()) -> String? {
        let t = taches.map { (mermaidSur($0.0), $0.1, min(365, max(1, $0.2))) }.filter { !$0.0.isEmpty }
        guard !t.isEmpty else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let f = DateFormatter()
        f.calendar = cal; f.timeZone = cal.timeZone; f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        let jour = f.date(from: f.string(from: aujourdhui)) ?? aujourdhui
        func lue(_ texte: String) -> Date? {
            guard var d = f.date(from: texte.trimmingCharacters(in: .whitespaces)) else { return nil }
            let an = cal.component(.year, from: d)
            if !phrase.contains(String(an)) {
                var c = cal.dateComponents([.month, .day], from: d)
                c.year = cal.component(.year, from: jour)
                d = cal.date(from: c) ?? d
                if d < cal.date(byAdding: .day, value: -31, to: jour)! { d = cal.date(byAdding: .year, value: 1, to: d) ?? d }
            }
            return d
        }
        let sec = mermaidSur(section)
        var s = "gantt\n  dateFormat YYYY-MM-DD\n  section \(sec.isEmpty ? "Plan" : sec)"
        var fin = jour
        for (i, (nom, quand, jours)) in t.prefix(20).enumerated() {
            let d = lue(quand)
            if i == 0 {
                let debut = d ?? t.compactMap({ lue($0.1) }).first ?? jour
                s += "\n  \(nom) :t1, \(f.string(from: debut)), \(jours)d"
                fin = cal.date(byAdding: .day, value: jours, to: debut)!
            } else if let d, d > fin {
                s += "\n  \(nom) :t\(i + 1), \(f.string(from: d)), \(jours)d"
                fin = cal.date(byAdding: .day, value: jours, to: d)!
            } else {
                s += "\n  \(nom) :t\(i + 1), after t\(i), \(jours)d"
                fin = cal.date(byAdding: .day, value: jours, to: fin)!
            }
        }
        return s
    }

    nonisolated static func parcours(titre: String, personne: String, etapes: [(String, Int)]) -> String? {
        let e = etapes.map { (mermaidSur($0.0), min(5, max(1, $0.1))) }.filter { !$0.0.isEmpty }
        guard !e.isEmpty else { return nil }
        let p = mermaidSur(personne)
        let t = mermaidSur(titre)
        var s = "journey"
        if !t.isEmpty { s += "\n  title \(t)" }
        s += "\n  section \(t.isEmpty ? (p.isEmpty ? "1" : p) : t)"
        for (nom, note) in e.prefix(15) { s += "\n    \(nom): \(note): \(p.isEmpty ? "1" : p)" }
        return s
    }

    nonisolated static func etats(_ etats: [String], transitions: [(Int, Int, String)]) -> String? {
        let e = etats.map(nomSansAlias).filter { !$0.isEmpty }.prefix(12)
        guard e.count >= 2 else { return nil }
        var s = "stateDiagram-v2"
        for (i, n) in e.enumerated() { s += "\n  state \"\(n)\" as s\(i + 1)" }
        s += "\n  [*] --> s1"
        var t = transitions.filter { (1...e.count).contains($0.0) && (1...e.count).contains($0.1) && $0.0 != $0.1 }
        if t.isEmpty { t = (1..<e.count).map { ($0, $0 + 1, "") } }
        for (de, vers, texte) in t.prefix(25) {
            let x = mermaidSur(texte)
            s += "\n  s\(de) --> s\(vers)" + (x.isEmpty ? "" : " : \(x)")
        }
        return s + "\n  s\(e.count) --> [*]"
    }

    nonisolated static func classes(_ classes: [(String, [String])], liens: [(Int, Int, String)]) -> String? {
        let c = classes.map { (nomSansAlias($0.0), $0.1.map(mermaidSur).filter { !$0.isEmpty }) }.filter { !$0.0.isEmpty }.prefix(10)
        guard !c.isEmpty else { return nil }
        var s = "classDiagram"
        for (i, (nom, attributs)) in c.enumerated() {
            s += "\n  class C\(i + 1)[\"\(nom)\"] {"
            for a in attributs.prefix(6) { s += "\n    \(a.replacingOccurrences(of: " ", with: "_"))" }
            s += "\n  }"
        }
        for (de, vers, texte) in liens.prefix(20) where (1...c.count).contains(de) && (1...c.count).contains(vers) && de != vers {
            let x = mermaidSur(texte)
            s += "\n  C\(de) --> C\(vers)" + (x.isEmpty ? "" : " : \(x)")
        }
        return s
    }

    nonisolated static func entites(_ noms: [String], liens: [(Int, Int, String)]) -> String? {
        let e = noms.map(mermaidSur).filter { !$0.isEmpty }.prefix(10)
        guard e.count >= 2 else { return nil }
        var l = liens.filter { (1...e.count).contains($0.0) && (1...e.count).contains($0.1) && $0.0 != $0.1 }
        if l.isEmpty { l = (1..<e.count).map { ($0, $0 + 1, "") } }
        return "erDiagram" + l.prefix(20).map { de, vers, texte in
            let x = mermaidSur(texte)
            return "\n  \"\(e[de - 1])\" ||--o{ \"\(e[vers - 1])\" : \"\(x.isEmpty ? " " : x)\""
        }.joined()
    }

    /// Le code d'un bloc ```mermaid … ``` rendu par l'insertion.
    nonisolated static func codeDuBloc(_ md: String) -> String {
        var l = md.components(separatedBy: "\n")
        if l.first?.hasPrefix("```") == true { l.removeFirst() }
        if l.last?.hasPrefix("```") == true { l.removeLast() }
        return l.joined(separator: "\n")
    }

    // MARK: Le modèle de l'appareil

    #if canImport(FoundationModels) && !os(tvOS)
    private static func remplir<T: Generable & Sendable>(_ consigne: String, _ i: String, _ type: T.Type) async -> T? {
        await appel(90) {
            try await session(consigne).respond(to: i, generating: T.self).content
        }
    }

    /// Private Cloud Compute corrige le Mermaid lui-même.
    private static func mermaidLibre(_ id: String, _ d: String, _ c: String, sorte: String) async -> String? {
        let consigne = """
        You edit a Mermaid diagram (\(sorte)) as the person asks. Answer with the complete corrected \
        Mermaid code only: no explanation, no code fences. Keep the diagram type and its first line. \
        Labels use plain letters without accents or special signs, so the file reads everywhere.
        """
        guard let r = await appel(120, { try await session(consigne).respond(to: invite(d, c)).content }) else { return nil }
        return nettoyerLibre(r, sorte: sorte)
    }

    private static func dessiner(_ id: String, _ d: String, _ c: String) async -> String? {
        let i = invite(d, c) + "\nUse only the data the request gives; do not invent numbers."
        switch id {
        case "flowchart": return await flux(d, c).map { codeDuBloc($0.markdown) }
        case "timeline": return await chronologie(d, c).map { codeDuBloc($0.markdown) }
        case "quadrant": return await quadrant(d, c).map { codeDuBloc($0.markdown) }
        case "pie", "xychart":
            guard let r = await remplir("""
            You read the data for a chart from a request: each item with its number. Keep the order \
            of the request. The unit says what the numbers measure, in a few words.
            """, i, SerieGeneree.self) else { return nil }
            let v = r.valeurs.map { ($0.libelle, $0.valeur) }
            return id == "pie" ? camembert(titre: r.titre, valeurs: v) : barres(titre: r.titre, unite: r.unite, valeurs: v)
        case "radar":
            guard let r = await remplir("""
            You read the data for a radar chart: the criteria (3 to 8), and the items compared, each \
            with one score per criterion, in the order of the criteria. Scores from 0 to 5 unless \
            the request gives other numbers.
            """, i, RadarGenere.self) else { return nil }
            return radar(criteres: r.criteres, elements: r.elements.map { ($0.nom, $0.notes) })
        case "sankey":
            // « Budget 10000 : loyer 2000, publicité 1500 » se lit sans modèle, qui la reliait
            // en chaîne (loyer → publicité) une fois sur deux (8/12/2026).
            if let l = fluxDeLaPhrase(d) { return sankey(l) }
            guard let r = await remplir("""
            You read flows for a Sankey diagram: each flow goes from a source to a target with an \
            amount. A total that splits into parts gives one flow per part, from the total: \
            "Salary 5000: rent 1500, food 800" gives Salary to rent 1500 and Salary to food 800.
            """, i, FluxValeursGeneres.self) else { return nil }
            return sankey(reparerFlux(r.liens.map { ($0.source, $0.cible, $0.valeur) }, phrase: d))
        case "sequence":
            guard let r = await remplir("""
            You design a sequence diagram: the participants (people or systems, 2 to 6), and the \
            messages in order, each from the participant who acts to the one it is addressed to \
            (numbers counting from 1). A reply is marked as a reply. Short message texts, no "I".
            """, i, SequenceGeneree.self) else { return nil }
            return sequence(participants: r.participants, messages: r.messages.map { ($0.de, $0.vers, $0.texte, $0.reponse) })
        case "mindmap", "kanban":
            let consigne = id == "mindmap"
                ? "You design a mind map: a central idea and its branches (3 to 7). Put items under a branch only when the request gives them; otherwise leave the branch without items, never invent filler."
                : "You design a kanban board: its columns in order (for example to do, in progress, done), and the short tasks in each column."
            guard let r = await remplir(consigne, i, GroupesGeneres.self) else { return nil }
            let g = r.groupes.map { ($0.nom, $0.elements) }
            return id == "mindmap" ? carteMentale(centre: r.titre, branches: g) : kanban(g)
        case "gantt":
            guard let r = await remplir("""
            You read a schedule: its tasks in order, each with a start date (YYYY-MM-DD, empty when \
            it simply follows the previous task) and a duration in days.
            """, i, PlanningGenere.self) else { return nil }
            return gantt(section: r.titre, taches: r.taches.map { ($0.nom, $0.debut, $0.jours) }, phrase: d)
        case "journey":
            guard let r = await remplir("""
            You design a user journey: the person, and the steps they go through in order, each \
            with a satisfaction score from 1 (bad) to 5 (very good).
            """, i, ParcoursGenere.self) else { return nil }
            return parcours(titre: r.titre, personne: r.personne, etapes: r.etapes.map { ($0.nom, $0.note) })
        case "state":
            guard let r = await remplir("""
            You design a state diagram: the states something goes through (2 to 10), and the \
            transitions from one state number to another (counting from 1), with what causes them.
            """, i, FluxGenere.self) else { return nil }
            return etats(r.etapes, transitions: r.liens.map { ($0.de, $0.vers, $0.texte) })
        case "class", "er":
            let consigne = id == "class"
                ? "You design a class diagram: the classes (2 to 8), a few attributes each (one word), and the links from one class number to another (counting from 1), with a short verb."
                : "You design an entity-relationship diagram: the entities (2 to 8, like tables), and the relationships from one entity number to another (counting from 1), with a short verb."
            guard let r = await remplir(consigne, i, ClassesGenerees.self) else { return nil }
            let l = r.liens.map { ($0.de, $0.vers, $0.texte) }
            return id == "class" ? classes(r.classes.map { ($0.nom, $0.attributs) }, liens: l)
                                 : entites(r.classes.map(\.nom), liens: l)
        default: return nil
        }
    }
    #endif
}

// MARK: - Ce que le modèle remplit

#if canImport(FoundationModels) && !os(tvOS)
@Generable
struct ValeurGeneree {
    @Guide(description: "The item, a few words.")
    var libelle: String
    var valeur: Double
}

@Generable
struct SerieGeneree {
    @Guide(description: "A short title, or empty.")
    var titre: String
    @Guide(description: "What the numbers measure, a few words, or empty.")
    var unite: String
    var valeurs: [ValeurGeneree]
}

@Generable
struct ElementRadar {
    var nom: String
    @Guide(description: "One score per criterion, in the order of the criteria.")
    var notes: [Double]
}

@Generable
struct RadarGenere {
    var criteres: [String]
    var elements: [ElementRadar]
}

@Generable
struct LienValeur {
    var source: String
    var cible: String
    var valeur: Double
}

@Generable
struct FluxValeursGeneres {
    var liens: [LienValeur]
}

@Generable
struct MessageGenere {
    @Guide(description: "Number of the participant who sends, counting from 1.")
    var de: Int
    @Guide(description: "Number of the participant who receives, counting from 1.")
    var vers: Int
    @Guide(description: "The message, a few words.")
    var texte: String
    @Guide(description: "True if this message answers an earlier one.")
    var reponse: Bool
}

@Generable
struct SequenceGeneree {
    var participants: [String]
    var messages: [MessageGenere]
}

@Generable
struct GroupeGenere {
    @Guide(description: "The branch or column name, a few words.")
    var nom: String
    @Guide(description: "Its short items.")
    var elements: [String]
}

@Generable
struct GroupesGeneres {
    @Guide(description: "The central idea or the board title, a few words.")
    var titre: String
    var groupes: [GroupeGenere]
}

@Generable
struct TacheGeneree {
    var nom: String
    @Guide(description: "Start date as YYYY-MM-DD, or empty if it follows the previous task.")
    var debut: String
    @Guide(description: "Duration in days.", .range(1...365))
    var jours: Int
}

@Generable
struct PlanningGenere {
    @Guide(description: "The project name, a few words.")
    var titre: String
    var taches: [TacheGeneree]
}

@Generable
struct EtapeGeneree {
    var nom: String
    @Guide(description: "Satisfaction from 1 (bad) to 5 (very good).", .range(1...5))
    var note: Int
}

@Generable
struct ParcoursGenere {
    var titre: String
    @Guide(description: "Who goes through the journey, one or two words.")
    var personne: String
    var etapes: [EtapeGeneree]
}

@Generable
struct ClasseGeneree {
    var nom: String
    var attributs: [String]
}

@Generable
struct ClassesGenerees {
    var classes: [ClasseGeneree]
    var liens: [LienGenere]
}
#endif
