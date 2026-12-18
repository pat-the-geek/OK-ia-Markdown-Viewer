import SwiftUI

/// 1.7 — Le mur des Pensées, leur post-it et leur écriture (TACHES-1.8.md, « Les Pensées » ;
/// Patrick, 15/12/2026 : « On fait le cœur dans la 1.7 »). La page « Pensées » de l'accueil, à côté
/// de « Coffre », d'un balayage horizontal.

/// Une pensée à écrire : une nouvelle (`pensee` nil) ou une existante.
struct EditionPensee: Identifiable {
    let pensee: Pensee?
    /// Stable : une feuille présentée par un `Binding` calculé ne se rouvre pas à chaque rendu.
    var id: String { pensee?.chemin ?? "nouvelle" }
}

// MARK: - Le mini Markdown

/// Le texte d'une pensée mis en forme, comme un document (Patrick, 15/12/2026 : « on affiche le
/// contenu markdown formaté ») : titres, gras, italique, barré, code, listes à puces, numérotées et à
/// cocher, citations, filets, `[[Titre]]` et liens web. Ligne à ligne : un post-it n'a ni tableau ni
/// diagramme ; un tableau reste du texte.
/// La police des pensées : Noteworthy, une écriture manuscrite sage, installée sur iPhone, iPad et
/// Mac (Patrick, 18/12/2026 : « existe-t-il une autre police plus adaptée qui différencie bien les
/// notes des documents », puis « Noteworthy »). Deux graisses, Light et Bold : le gras du mini
/// Markdown la garde ; elle n'a pas d'italique, l'italique passe à la police du système, penchée.
/// Latine seulement : le japonais, le chinois, le cyrillique ou le devanagari prennent d'eux-mêmes la
/// police du système. Elle paraît petite à taille égale : deux points de plus que le style.
enum PolicePensees {
    static let nom = "Noteworthy"
    /// Le texte d'un post-it.
    static let texte = Font.custom(nom, size: 19, relativeTo: .body)
    /// L'éditeur d'une pensée.
    static let edition = Font.custom(nom, size: 24, relativeTo: .title2)
    /// Les titres d'une pensée (`#`, `##`, `###`).
    static func titre(_ niveau: Int) -> Font {
        switch niveau {
        case 1: return Font.custom(nom, size: 22, relativeTo: .title3).bold()
        case 2: return Font.custom(nom, size: 19, relativeTo: .headline).bold()
        default: return Font.custom(nom, size: 17, relativeTo: .subheadline).bold()
        }
    }
}

enum MiniMarkdown {
    /// `cochable` : chaque case porte un lien `mdviewer-case:<ligne>`, que le mur reçoit pour la
    /// cocher d'un toucher (1.7, Patrick, 15/12/2026 : « On doit ajouter la checkbox aux pensées »).
    static let schemaCase = "mdviewer-case"

    static func attribue(_ texte: String, cochable: Bool = false) -> AttributedString {
        var sortie = AttributedString()
        var dansCode = false
        let lignes = texte.components(separatedBy: "\n")
        for (i, l) in lignes.enumerated() {
            let sans = l.drop { $0 == " " }
            let retrait = String(repeating: " ", count: l.count - sans.count)
            var ligne: AttributedString
            if sans.hasPrefix("```") || sans.hasPrefix("~~~") {
                dansCode.toggle()
                continue
            } else if dansCode {
                ligne = AttributedString(l)
                ligne.font = .system(.footnote, design: .monospaced)
            } else if let (niveau, titre) = titre(sans) {
                ligne = enLigne(titre)
                ligne.font = PolicePensees.titre(niveau)
            } else if sans.hasPrefix(">") {
                ligne = AttributedString("▍") + enLigne(String(sans.drop { $0 == ">" || $0 == " " }))
                ligne.inlinePresentationIntent = .emphasized
            } else if sans.range(of: #"^[-*+] \[[ xX]\] "#, options: .regularExpression) != nil {
                let coche = sans.dropFirst(3).first.map { $0 != " " } ?? false
                var boite = AttributedString(coche ? "☑\u{00A0}" : "☐\u{00A0}")
                if cochable { boite.link = URL(string: "\(schemaCase):\(i)") }
                var suite = enLigne(String(sans.dropFirst(6)))
                if coche { suite.strikethroughStyle = .single }
                ligne = AttributedString(retrait) + boite + suite
            } else if let puce = ["- ", "* ", "+ "].first(where: { sans.hasPrefix($0) }) {
                ligne = AttributedString(retrait + "•\u{00A0}") + enLigne(String(sans.dropFirst(puce.count)))
            } else if sans.range(of: #"^\d{1,3}[.)] "#, options: .regularExpression) != nil,
                      let fin = sans.firstIndex(where: { $0 == "." || $0 == ")" }) {
                // Le numéro gardé tel quel, sans que la suite soit prise pour une liste.
                ligne = AttributedString(retrait + sans[...fin] + "\u{00A0}") + enLigne(String(sans[sans.index(fin, offsetBy: 2)...]))
            } else if sans.range(of: #"^([-*_])( ?\1){2,} *$"#, options: .regularExpression) != nil {
                ligne = AttributedString("———")
            } else {
                ligne = enLigne(l)
            }
            sortie += ligne
            if i < lignes.count - 1 { sortie += AttributedString("\n") }
        }
        // Un saut de ligne laissé par une clôture de code, à la fin.
        while sortie.characters.last == "\n" { sortie.removeSubrange(sortie.index(beforeCharacter: sortie.endIndex)..<sortie.endIndex) }
        // Noteworthy n'a pas d'italique : l'italique prend la police du système, penchée.
        for run in sortie.runs {
            guard let intent = run.inlinePresentationIntent, intent.contains(.emphasized), run.font == nil else { continue }
            sortie[run.range].font = intent.contains(.stronglyEmphasized) ? Font.body.italic().bold() : Font.body.italic()
        }
        return sortie
    }

    /// `# Titre` : son niveau et son texte.
    private static func titre(_ l: Substring) -> (Int, String)? {
        let dieses = l.prefix { $0 == "#" }.count
        guard (1...6).contains(dieses), l.dropFirst(dieses).first == " " else { return nil }
        return (dieses, String(l.dropFirst(dieses + 1)).trimmingCharacters(in: CharacterSet(charactersIn: "# ")))
    }

    /// La case de la ligne `n` cochée, ou décochée ; le reste du texte intact.
    static func basculerCase(_ texte: String, ligne n: Int) -> String? {
        var lignes = texte.components(separatedBy: "\n")
        guard lignes.indices.contains(n) else { return nil }
        let l = lignes[n]
        guard let r = l.range(of: #"^ *[-*+] \[[ xX]\] "#, options: .regularExpression) else { return nil }
        let marque = l[r]
        guard let ouvert = marque.firstIndex(of: "[") else { return nil }
        let dedans = l.index(after: ouvert)
        lignes[n] = l.replacingCharacters(in: dedans...dedans, with: l[dedans] == " " ? "x" : " ")
        return lignes.joined(separator: "\n")
    }

    /// Le Markdown d'une ligne : gras, italique, code, liens ; `[[Titre]]` et `[[Titre|nom]]` en gras ;
    /// une image, son texte.
    static func enLigne(_ texte: String) -> AttributedString {
        var t = ""
        var reste = texte[...]
        while let a = reste.range(of: "[["), let b = reste.range(of: "]]", range: a.upperBound..<reste.endIndex) {
            var nom = String(reste[a.upperBound..<b.lowerBound])
            if let barre = nom.firstIndex(of: "|") { nom = String(nom[nom.index(after: barre)...]) }
            nom = nom.trimmingCharacters(in: .whitespaces)
            t += reste[..<a.lowerBound]
            // Un lien vide reste tel quel.
            t += nom.isEmpty ? String(reste[a.lowerBound..<b.upperBound]) : "**\(nom)**"
            reste = reste[b.upperBound...]
        }
        t += reste
        t = t.replacingOccurrences(of: #"!\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
        // Une espace collée aux astérisques (« **Trucs à faire ** », Patrick, 15/12/2026) : Markdown
        // refuse alors le gras et montre les astérisques. Sur un post-it, on la retire (le gras
        // seulement : « 2 * 3 * 4 » n'est pas de l'italique).
        t = t.replacingOccurrences(of: #"(\*\*|__)[ \t]*([^*_\n]*?[^*_\s])[ \t]*\1"#, with: "$1$2$1", options: .regularExpression)
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace,
                                                              failurePolicy: .returnPartiallyParsedIfPossible)
        return (try? AttributedString(markdown: t, options: options)) ?? AttributedString(texte)
    }
}

// MARK: - Le post-it

/// Une pensée sur son papier : sa couleur, un léger grain, une ombre, une petite inclinaison
/// propre à chacune, un coin à peine relevé.
struct PostIt: View {
    let pensee: Pensee
    /// La taille du mur (`TaillePensees`) : la carte et son texte, ensemble.
    var taille: Double = 1
    /// Penchée sur le mur ; droite dans la carte d'un document.
    var incline = true
    /// Sur le mur : une case touchée se coche (la ligne du texte) ; ailleurs, le post-it n'est qu'une image.
    var cocher: ((Int) -> Void)? = nil
    /// Sur le mur : toucher la vignette du document de réponse d'une tâche l'ouvre.
    var ouvrirDocument: ((String) -> Void)? = nil
    @Environment(\.colorScheme) private var scheme

    /// Plus la carte est grande, plus elle montre de lignes ; à partir du cran « lisible », toute la
    /// pensée.
    private var lignes: Int? { taille >= TailleAccueil.lisible ? nil : Int((9 * taille).rounded()) }

    private var sombre: Bool { scheme == .dark }
    private var encre: Color { PalettePensees.encre(pensee.couleur, sombre: sombre) }

    /// Le texte sur le mur : sans le `[[Titre]]` du document de réponse qu'un agent a ajouté à la
    /// fin (la vignette le montre déjà) ; il reste dans le fichier, pour tout autre éditeur. Les
    /// numéros de ligne des cases ne bougent pas : seule la fin est retirée.
    private var texteMontre: String {
        guard let t = pensee.tache, t.faite, let titre = t.titreDocument else { return pensee.texte }
        var l = pensee.texte.components(separatedBy: "\n")
        if let d = l.last, d.trimmingCharacters(in: .whitespaces) == "[[\(titre)]]" {
            l.removeLast()
            while let d = l.last, d.trimmingCharacters(in: .whitespaces).isEmpty { l.removeLast() }
        }
        return l.joined(separator: "\n")
    }

    /// Une inclinaison stable, de -1,2° à 1,2°, tirée du chemin (pas de `hashValue`, qui change à
    /// chaque lancement).
    private var inclinaison: Double {
        let h = pensee.chemin.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return Double(h % 9 - 4) * 0.3
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Noteworthy (`PolicePensees`) ; l'italique, en police du système.
            Text(MiniMarkdown.attribue(texteMontre, cochable: cocher != nil))
                // Un peu plus grande depuis le 18/12/2026 (Patrick : « pour les pensées (sur toutes
                // plateformes) utilise une police un peu plus grande ») : 19 points relatifs à `.body`, avant `.callout`.
                .font(PolicePensees.texte)
                .foregroundStyle(encre)
                .tint(encre)
                .environment(\.openURL, OpenURLAction { url in
                    guard url.scheme == MiniMarkdown.schemaCase, let n = Int(url.absoluteString.split(separator: ":").last ?? "")
                    else { return .systemAction }
                    cocher?(n)
                    return .handled
                })
                .lineLimit(lignes)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            if let t = pensee.tache {
                TacheDansPensee(tache: t, encre: encre, largeur: 88 * min(taille, 1.4), ouvrir: ouvrirDocument)
            }
            HStack(spacing: 4) {
                if pensee.enAttente {
                    Image(systemName: "clock")
                        .accessibilityLabel(tr("En attente du Mac"))
                }
                if let a = pensee.auteur {
                    Image(systemName: "sparkles")
                    Text(a).lineLimit(1)
                }
                Spacer(minLength: 0)
                Text(DecoupageParDate.mention(pour: pensee.date))
            }
            .font(.caption)
            .foregroundStyle(encre.opacity(0.62))
        }
        .padding(14 * min(taille, 1.4))
        .frame(maxWidth: .infinity, minHeight: 150 * taille, alignment: .topLeading)
        .background { Papier(couleur: pensee.couleur, sombre: sombre) }
        .compositingGroup()
        .shadow(color: .black.opacity(sombre ? 0.45 : 0.16), radius: 5, x: 1, y: 4)
        .rotationEffect(.degrees(incline ? inclinaison : 0))
        .accessibilityElement(children: .combine)
    }
}

/// 1.7 — La tâche d'une pensée (`TachePensee`) : « Tâche à effectuer par un agent » tant qu'elle
/// attend ; accomplie, la vignette du document de réponse (un toucher l'ouvre), et qui l'a faite,
/// le jour et l'heure.
struct TacheDansPensee: View {
    let tache: TachePensee
    let encre: Color
    var largeur: CGFloat = 96
    var ouvrir: ((String) -> Void)? = nil
    @ObservedObject private var loc = Localization.shared
    /// La largeur de la boîte : le titre ne se met à côté de la vignette que s'il y a la place
    /// (sur un téléphone, deux colonnes de post-it laissaient « Co … », Patrick, 15/12/2026).
    @State private var largeurBoite: CGFloat = 0

    private var titreACote: Bool { largeurBoite >= largeur + 8 + 90 + 16 }
    /// Sans titre à côté, la vignette prend toute la largeur : la vraie carte du document, son
    /// illustration en haut et son titre dessous, comme à l'accueil.
    private var largeurVignette: CGFloat { titreACote || largeurBoite == 0 ? largeur : max(largeur, largeurBoite - 16) }

    /// L'assistant sans sa version (« Codex », pas « Codex 0.178.0-alpha.5 ») ; la pensée garde
    /// le nom entier.
    private var mention: String {
        guard tache.faite, let a = tache.agent else { return tache.mention }
        var t = tache
        t.agent = RevisionsView.nomAssistant(a)
        return t.mention
    }

    /// Le document de réponse : son identifiant pour la vignette (le coffre de l'appareil, ou celui
    /// du Mac relié).
    private var idDocument: String? {
        guard let titre = tache.titreDocument else { return nil }
        // Sur un appareil relié, l'identifiant de la base porte « coffre: », que la vignette ajoute
        // elle-même : sans le retirer, elle cherchait « coffre:coffre:… » et ne trouvait jamais
        // l'aperçu (Patrick, 15/12/2026 : « J'aurais voulu la réelle vignette »).
        if ModeCoffre.courant == .client {
            guard let id = ClientMac.partage.idPourNomDeFichier(titre + ".md") else { return nil }
            return id.hasPrefix("coffre:") ? String(id.dropFirst("coffre:".count)) : id
        }
        return OutilsMCPCoffre.documentNommeLocal(titre, VaultStore.partage)?.id
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if tache.faite, let titre = tache.titreDocument {
                Button { ouvrir?(titre) } label: {
                    // Une petite vignette de document, comme dans les listes, et son titre à côté
                    // (Patrick, 15/12/2026 : « La vignette de document plus petite »).
                    HStack(spacing: 8) {
                        if let id = idDocument {
                            VignetteDocumentLigne(id: id, nom: titre + ".md", largeur: largeurVignette, papier: true)
                        } else {
                            Image(systemName: "doc.text")
                        }
                        if titreACote {
                            Text(titre)
                                .font(.caption.weight(.semibold))
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                    }
                }
                .buttonStyle(.plain)
                .disabled(ouvrir == nil)
                .accessibilityLabel(tr("Ouvrir « %@ »", titre))
            }
            Label(mention, systemImage: tache.faite ? "checkmark.seal" : "wand.and.sparkles")
                .font(.caption2.weight(tache.faite ? .regular : .semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(encre)
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(encre.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { largeurBoite = $0 }
    }
}

/// Le papier d'un post-it : la couleur, un dégradé à peine plus clair en haut (la colle), un grain
/// fait par le code et le coin bas droit légèrement relevé.
struct Papier: View {
    let couleur: String
    let sombre: Bool

    var body: some View {
        let fond = PalettePensees.papier(couleur, sombre: sombre)
        ZStack {
            fond
            LinearGradient(colors: [.white.opacity(sombre ? 0.05 : 0.22), .clear], startPoint: .top, endPoint: .center)
            Canvas { ctx, taille in
                // Le grain : de petits points, toujours les mêmes (une suite pseudo-aléatoire fixe).
                var x: UInt64 = 0x9E3779B97F4A7C15
                func suivant() -> Double {
                    x ^= x << 13; x ^= x >> 7; x ^= x << 17
                    return Double(x % 10_000) / 10_000
                }
                let n = Int(taille.width * taille.height / 90)
                for _ in 0..<n {
                    let p = CGPoint(x: suivant() * taille.width, y: suivant() * taille.height)
                    let clair = suivant() > 0.5
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x, y: p.y, width: 1.1, height: 1.1)),
                             with: .color(clair ? .white.opacity(0.10) : .black.opacity(0.045)))
                }
            }
            // Le coin relevé : une ombre douce dans l'angle bas droit.
            RadialGradient(colors: [.black.opacity(sombre ? 0.18 : 0.10), .clear],
                           center: .bottomTrailing, startRadius: 0, endRadius: 46)
        }
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 2, bottomLeadingRadius: 3,
                                          bottomTrailingRadius: 14, topTrailingRadius: 2))
    }
}

// MARK: - Le mur

/// La taille des post-it du mur : les crans de l'accueil (`TailleAccueil`), sous une autre clé —
/// le coffre et les pensées ont chacun la leur. `UserDefaults` de l'appareil, jamais iCloud.
enum TaillePensees {
    static let cle = "okia.pensees.taille"
}

/// La page « Pensées » : les post-it du plus récent au plus ancien, la recherche et le filtre par
/// couleur. Toucher une pensée l'ouvre en grand, sur son papier.
/// 1.7 — Le mur en colonnes à hauteur libre : chaque post-it garde la hauteur de son texte et se
/// pose dans la colonne la plus courte (Patrick, 17/12/2026 : « que les vignettes disposent d'une
/// taille adaptée à leur contenu et pas à la vignette la plus grande ») — la grille donnait à
/// toute une rangée la hauteur de son plus grand post-it. Autant de colonnes que la grille
/// adaptative d'avant : la largeur `minimum` au moins, `maximum` au plus.
struct ColonnesPensees: Layout {
    var minimum: CGFloat
    var maximum: CGFloat
    var espacement: CGFloat
    var interligne: CGFloat

    private func colonnes(_ largeur: CGFloat) -> (nombre: Int, largeur: CGFloat) {
        let n = max(1, Int((largeur + espacement) / (minimum + espacement)))
        return (n, min(maximum, (largeur - espacement * CGFloat(n - 1)) / CGFloat(n)))
    }

    /// L'origine de chaque post-it, sa hauteur, et la hauteur du tout.
    private func disposer(_ largeur: CGFloat, _ vues: Subviews) -> (places: [(CGPoint, CGFloat)], largeur: CGFloat, hauteur: CGFloat) {
        let (n, l) = colonnes(largeur)
        var hauts = Array(repeating: CGFloat(0), count: n)
        var places: [(CGPoint, CGFloat)] = []
        for v in vues {
            let h = v.sizeThatFits(ProposedViewSize(width: l, height: nil)).height
            let c = hauts.indices.min { hauts[$0] < hauts[$1] } ?? 0
            places.append((CGPoint(x: CGFloat(c) * (l + espacement), y: hauts[c]), h))
            hauts[c] += h + interligne
        }
        let utilisees = min(n, vues.count)
        let large = utilisees == 0 ? 0 : CGFloat(utilisees) * l + CGFloat(utilisees - 1) * espacement
        return (places, large, max(0, (hauts.max() ?? 0) - interligne))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let largeur = proposal.width ?? maximum
        return CGSize(width: largeur, height: disposer(largeur, subviews).hauteur)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let l = colonnes(bounds.width).largeur
        for (v, (o, h)) in zip(subviews, disposer(bounds.width, subviews).places) {
            v.place(at: CGPoint(x: bounds.minX + o.x, y: bounds.minY + o.y), anchor: .topLeading,
                    proposal: ProposedViewSize(width: l, height: h))
        }
    }
}

struct MurPensees: View {
    var ouvrir: (Pensee?) -> Void
    @EnvironmentObject private var store: DocumentStore
    @ObservedObject private var pensees = PenseesStore.partage
    @ObservedObject private var loc = Localization.shared
    @State private var recherche = ""
    @State private var filtre: String?
    @State private var aSupprimer: Pensee?
    /// Mac : la pensée dont on choisit la couleur, dans une petite feuille (`ChoixCouleurPensee`).
    @State private var aColorer: Pensee?
    /// Le clavier de la recherche : il se ferme par OK, Rechercher, un défilement, ou en ouvrant une
    /// pensée (Patrick, 15/12/2026, Duo replié : « Le clavier reste bloqué », « On ne peut pas le fermer »).
    @FocusState private var rechercheActive: Bool
    /// Sa taille à lui, indépendante de celle du coffre (Patrick, 15/12/2026), gardée sur l'appareil.
    @AppStorage(TaillePensees.cle) private var taille = 1.0

    private var visibles: [Pensee] {
        var l = pensees.pensees
        if let filtre { l = l.filter { $0.couleur == filtre } }
        let q = recherche.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty {
            let mots = q.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).split(separator: " ")
            l = l.filter { p in
                let t = p.texte.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
                return mots.allSatisfy { t.contains($0) }
            }
        }
        return l
    }

    /// Les couleurs présentes sur le mur, dans l'ordre de la palette, puis les autres.
    private var couleursDuMur: [String] {
        let presentes = Set(pensees.pensees.map(\.couleur))
        return PalettePensees.couleurs.map(\.code).filter(presentes.contains)
            + presentes.subtracting(PalettePensees.couleurs.map(\.code)).sorted()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !pensees.pensees.isEmpty { barreRecherche }
                if pensees.chargee && pensees.pensees.isEmpty {
                    ContentUnavailableView {
                        Label(tr("Aucune pensée"), systemImage: "note.text")
                    } description: {
                        Text(tr("Une idée en passant, sans titre ni dossier : elle se range dans le coffre, sur son papier de couleur."))
                    } actions: {
                        Button(tr("Nouvelle pensée")) { ouvrir(nil) }
                            .buttonStyle(.borderedProminent)
                    }
                    .padding(.top, 40)
                } else if !visibles.isEmpty {
                    ColonnesPensees(minimum: 150 * taille, maximum: 260 * taille, espacement: 18, interligne: 22) {
                        ForEach(visibles) { p in
                            PostIt(pensee: p, taille: taille, cocher: { n in
                                guard let t = MiniMarkdown.basculerCase(p.texte, ligne: n) else { return }
                                Task { await pensees.enregistrer(p, texte: t, couleur: p.couleur) }
                            }, ouvrirDocument: { titre in
                                rechercheActive = false
                                DocumentDePensee.ouvrir(titre, store: store)
                            })
                                .contentShape(Rectangle())
                                .onTapGesture { rechercheActive = false; ouvrir(p) }
                                .contextMenu { menu(p) }
                        }
                    }
                    .dynamicTypeSize(TailleAccueil.texte(taille))
                } else if !pensees.pensees.isEmpty {
                    Text(tr("Aucune pensée ne correspond."))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 30)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .scrollDismissesKeyboard(.immediately)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                if rechercheActive {
                    Spacer()
                    Button(tr("OK")) { rechercheActive = false }.fontWeight(.semibold)
                }
            }
        }
        .simultaneousGesture(TailleAccueil.pincement($taille))
        .refreshable { await pensees.charger() }
        .task { await pensees.charger() }
        .sheet(item: $aColorer) { p in
            ChoixCouleurPensee(actuelle: p.couleur) { code in
                Task { await pensees.enregistrer(p, texte: p.texte, couleur: code) }
            }
        }
        .confirmationDialog(tr("Supprimer cette pensée ?"),
                            isPresented: Binding(get: { aSupprimer != nil }, set: { if !$0 { aSupprimer = nil } }),
                            titleVisibility: .visible, presenting: aSupprimer) { p in
            Button(tr("Supprimer"), role: .destructive) { Task { await pensees.supprimer(p) } }
            Button(tr("Annuler"), role: .cancel) {}
        } message: { _ in
            Text(tr("Elle va à la Corbeille, d’où vous pouvez la reprendre."))
        }
        .alert(tr("Pensées"), isPresented: Binding(get: { pensees.erreur != nil }, set: { if !$0 { pensees.erreur = nil } })) {
            Button("OK") {}
        } message: {
            Text(pensees.erreur ?? "")
        }
    }

    private var barreRecherche: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(tr("Chercher dans les pensées"), text: $recherche)
                    .textFieldStyle(.plain)
                    .focused($rechercheActive)
                    .submitLabel(.search)
                    .onSubmit { rechercheActive = false }
                if !recherche.isEmpty {
                    Button { recherche = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(tr("Effacer"))
                }
            }
            .padding(10)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
            if couleursDuMur.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        // « Toutes » : le mur entier (Patrick, 15/12/2026 : « Il manque encore le
                        // filtre toutes les couleurs »).
                        Button { filtre = nil } label: {
                            Text(tr("Toutes"))
                                .font(.footnote.weight(filtre == nil ? .semibold : .regular))
                                .padding(.horizontal, 12)
                                .frame(height: 26)
                                .background(Capsule().fill(Color(uiColor: .secondarySystemGroupedBackground)))
                                .overlay(Capsule().stroke(Color.primary.opacity(filtre == nil ? 0.8 : 0.12),
                                                          lineWidth: filtre == nil ? 2.5 : 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(tr("Toutes les couleurs"))
                        .accessibilityAddTraits(filtre == nil ? .isSelected : [])
                        ForEach(couleursDuMur, id: \.self) { c in
                            Button { filtre = filtre == c ? nil : c } label: {
                                Circle()
                                    .fill(PalettePensees.papier(c, sombre: false))
                                    .frame(width: 26, height: 26)
                                    .overlay(Circle().stroke(Color.primary.opacity(filtre == c ? 0.8 : 0.12), lineWidth: filtre == c ? 2.5 : 1))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(PalettePensees.nomAffiche(c))
                            .accessibilityAddTraits(filtre == c ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    @ViewBuilder private func menu(_ p: Pensee) -> some View {
        Button { ouvrir(p) } label: { Label(tr("Ouvrir"), systemImage: "note.text") }
        #if targetEnvironment(macCatalyst)
        // Sur le Mac, le menu devient un menu natif qui peint toutes ses icônes d'une seule couleur :
        // les pastilles y étaient grises (Patrick, 18/12/2026 : « sur le mac le menu des couleurs
        // n'a pas de pastille en couleur »). Une petite feuille montre les vraies couleurs.
        Button { aColorer = p } label: { Label(tr("Couleur…"), systemImage: "paintpalette") }
        #else
        Menu {
            ForEach(PalettePensees.couleurs) { c in
                Button { Task { await pensees.enregistrer(p, texte: p.texte, couleur: c.code) } } label: {
                    Label { Text(PalettePensees.nomAffiche(c.code)) } icon: {
                        Image(uiImage: PalettePensees.pastille(c.code, choisie: p.couleur == c.code))
                    }
                }
            }
        } label: { Label(tr("Couleur"), systemImage: "paintpalette") }
        #endif
        Button { UIPasteboard.general.string = p.texte } label: { Label(tr("Copier le texte"), systemImage: "doc.on.doc") }
        // Partager une pensée : son lien md Viewer, comme un document du coffre (Patrick, 15/12/2026).
        if !p.enAttente {
            Button { UIPasteboard.general.string = FichiersPensees.lien(p) } label: {
                Label(tr("Copier le lien md Viewer"), systemImage: "link")
            }
        }
        Button(role: .destructive) { aSupprimer = p } label: { Label(tr("Supprimer"), systemImage: "trash") }
    }
}

/// Mac — la couleur d'une pensée : les neuf papiers, leur nom dessous, la couleur actuelle cochée.
/// Un clic choisit et ferme ; Échap ferme sans rien changer.
struct ChoixCouleurPensee: View {
    let actuelle: String
    let choisir: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 18) {
            Text(tr("Couleur")).font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(84), spacing: 12), count: 3), spacing: 14) {
                ForEach(PalettePensees.couleurs) { c in
                    Button {
                        if c.code != actuelle { choisir(c.code) }
                        dismiss()
                    } label: {
                        VStack(spacing: 6) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(PalettePensees.papier(c.code, sombre: false))
                                    .frame(width: 54, height: 44)
                                    .shadow(color: .black.opacity(0.14), radius: 2, x: 0, y: 1.5)
                                if c.code == actuelle {
                                    Image(systemName: "checkmark")
                                        .font(.body.weight(.bold))
                                        .foregroundStyle(PalettePensees.encre(c.code, sombre: false))
                                }
                            }
                            .overlay(RoundedRectangle(cornerRadius: 6)
                                .stroke(Color.primary.opacity(c.code == actuelle ? 0.8 : 0.12),
                                        lineWidth: c.code == actuelle ? 2.5 : 1))
                            Text(PalettePensees.nomAffiche(c.code))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(PalettePensees.nomAffiche(c.code))
                    .accessibilityAddTraits(c.code == actuelle ? .isSelected : [])
                }
            }
            Button(tr("Annuler")) { dismiss() }
                .keyboardShortcut(.cancelAction)
        }
        .padding(24)
        .frame(width: 340)
        .presentationSizing(.fitted)
    }
}

// MARK: - L'écriture

/// Une pensée ouverte en grand, sur son papier : on l'écrit là, en mini Markdown, avec une petite
/// barre (gras, italique, liste, lien vers un document) et ⌘B, ⌘I. « OK » range la pensée ; un
/// texte vide ne range rien.
struct EditeurPensee: View {
    let existante: Pensee?
    @EnvironmentObject private var store: DocumentStore
    @ObservedObject private var pensees = PenseesStore.partage
    @ObservedObject private var loc = Localization.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var texte: String
    @State private var couleur: String
    @State private var selection: TextSelection?
    /// Le texte vient d'être retouché par `suiteDeListe` : ce changement-là n'est pas une frappe.
    @State private var retouche = false
    @State private var supprimer = false
    /// « Relier à un document… » : le choix dans le coffre (retiré le 15/12, remis le 16/12/2026 :
    /// Patrick, « en fait, je ne savais pas utiliser le rétrolien »).
    @State private var choixDocument = false
    /// 1.7 : la pensée est une tâche pour un agent (Patrick, 15/12/2026 : « Il faut ajouter dans la
    /// note : tâche à effectuer par un agent »).
    @State private var tache: Bool
    @FocusState private var focus: Bool

    init(existante: Pensee?) {
        self.existante = existante
        _texte = State(initialValue: existante?.texte ?? "")
        _couleur = State(initialValue: existante?.couleur ?? PenseesStore.partage.derniereCouleur)
        _tache = State(initialValue: existante?.tache != nil)
    }

    /// Ce que la feuille montre de la tâche : celle de la pensée si elle est accomplie, sinon
    /// l'interrupteur tel qu'il est.
    private var tacheMontree: TachePensee? {
        guard tache else { return nil }
        if let t = existante?.tache, t.faite { return t }
        return TachePensee()
    }

    private var sombre: Bool { scheme == .dark }
    private var encre: Color { PalettePensees.encre(couleur, sombre: sombre) }
    private var vide: Bool { texte.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .topLeading) {
                Papier(couleur: couleur, sombre: sombre).ignoresSafeArea()
                TextEditor(text: $texte, selection: $selection)
                    .scrollContentBackground(.hidden)
                    .font(PolicePensees.edition)
                    .foregroundStyle(encre)
                    .tint(encre)
                    .focused($focus)
                    .onChange(of: texte) { ancien, nouveau in suiteDeListe(ancien, nouveau) }
                    .padding(.horizontal, 14)
                    .padding(.top, 6)
                if vide {
                    Text(tr("Une pensée…"))
                        .font(PolicePensees.edition)
                        .foregroundStyle(encre.opacity(0.4))
                        .padding(.horizontal, 19)
                        .padding(.top, 14)
                        .allowsHitTesting(false)
                }
            }
            .safeAreaInset(edge: .bottom) { barreDuBas }
            .safeAreaInset(edge: .top) {
                if let t = tacheMontree {
                    TacheDansPensee(tache: t, encre: encre, largeur: 96, ouvrir: { ouvrirDocument($0) })
                        .padding(.horizontal, 16)
                        .padding(.top, 4)
                }
            }
            .navigationTitle(existante.map { DecoupageParDate.mention(pour: $0.date) } ?? tr("Nouvelle pensée"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Annuler")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("OK")) {
                        let t = texte, c = couleur, e = existante
                        let marque: Bool? = (e?.tache != nil) == tache ? nil : tache
                        Task { await pensees.enregistrer(e, texte: t, couleur: c, tache: marque) }
                        dismiss()
                    }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(vide)
                }
                if let existante {
                    ToolbarItem(placement: .primaryAction) { menuPlus(existante) }
                }
            }
            .confirmationDialog(tr("Supprimer cette pensée ?"), isPresented: $supprimer, titleVisibility: .visible) {
                Button(tr("Supprimer"), role: .destructive) {
                    if let existante { Task { await pensees.supprimer(existante) } }
                    dismiss()
                }
                Button(tr("Annuler"), role: .cancel) {}
            } message: {
                Text(tr("Elle va à la Corbeille, d’où vous pouvez la reprendre."))
            }
        }
        .onAppear { if existante == nil { focus = true } }
        .sheet(isPresented: $choixDocument) {
            ChoisirDocumentCoffreView { lien in
                guard let u = URL(string: lien) else { return }
                relier(LiensCoffre.sansExtension(LienWeb.cheminCoffre(u).removingPercentEncoding.map { ($0 as NSString).lastPathComponent } ?? ""))
            }
        }
    }

    /// La palette, puis les gestes du mini Markdown.
    private var barreDuBas: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(PalettePensees.couleurs) { c in
                        Button { couleur = c.code } label: {
                            Circle()
                                .fill(PalettePensees.papier(c.code, sombre: false))
                                .frame(width: 30, height: 30)
                                .overlay(Circle().stroke(encre.opacity(couleur == c.code ? 0.85 : 0.18),
                                                         lineWidth: couleur == c.code ? 2.5 : 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(PalettePensees.nomAffiche(c.code))
                        .accessibilityAddTraits(couleur == c.code ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 16)
            }
            HStack(spacing: 22) {
                Button { entourer("**") } label: { Image(systemName: "bold") }
                    .keyboardShortcut("b", modifiers: .command)
                    .accessibilityLabel(tr("Gras"))
                Button { entourer("*") } label: { Image(systemName: "italic") }
                    .keyboardShortcut("i", modifiers: .command)
                    .accessibilityLabel(tr("Italique"))
                Button { puce() } label: { Image(systemName: "list.bullet") }
                    .accessibilityLabel(tr("Liste"))
                Button { caseACocher() } label: { Image(systemName: "checklist") }
                    .keyboardShortcut("l", modifiers: [.command, .shift])
                    .accessibilityLabel(tr("Case à cocher"))
                Button { choixDocument = true } label: { Image(systemName: "link") }
                    .accessibilityLabel(tr("Relier à un document…"))
                // Une tâche accomplie le reste : seul celle qui attend se retire d'ici.
                if existante?.tache?.faite != true {
                    Button { tache.toggle() } label: {
                        Image(systemName: tache ? "wand.and.sparkles.inverse" : "wand.and.sparkles")
                            .padding(5)
                            .background(encre.opacity(tache ? 0.14 : 0), in: Circle())
                    }
                    .accessibilityLabel(tr("Tâche pour un agent"))
                    .accessibilityAddTraits(tache ? .isSelected : [])
                }
                Spacer()
            }
            .font(.title3)
            .foregroundStyle(encre)
            .buttonStyle(.plain)
            .padding(.horizontal, 20)
        }
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    @ViewBuilder private func menuPlus(_ p: Pensee) -> some View {
        Menu {
            let cites = FichiersPensees.liens(texte)
            if !cites.isEmpty {
                Section(tr("Documents cités")) {
                    ForEach(cites, id: \.self) { t in
                        Button { ouvrirDocument(t) } label: { Label(t, systemImage: "doc.text") }
                    }
                }
            }
            Button { choixDocument = true } label: { Label(tr("Relier à un document…"), systemImage: "link") }
            Button { enFaireUnDocument() } label: { Label(tr("En faire un document"), systemImage: "doc.badge.plus") }
            Button { UIPasteboard.general.string = texte } label: { Label(tr("Copier le texte"), systemImage: "doc.on.doc") }
            Button { UIPasteboard.general.string = FichiersPensees.lien(p) } label: {
                Label(tr("Copier le lien md Viewer"), systemImage: "link.badge.plus")
            }
            Button(role: .destructive) { supprimer = true } label: { Label(tr("Supprimer"), systemImage: "trash") }
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel(tr("Plus"))
    }

    // MARK: Le mini Markdown

    /// La sélection, ou le curseur ; la fin du texte sans elle.
    private func plage() -> Range<String.Index> {
        if let s = selection, case .selection(let r) = s.indices,
           r.lowerBound >= texte.startIndex, r.upperBound <= texte.endIndex { return r }
        return texte.endIndex..<texte.endIndex
    }

    private func entourer(_ m: String) {
        let r = plage()
        let debut = texte.distance(from: texte.startIndex, to: r.lowerBound)
        let choisi = String(texte[r])
        texte.replaceSubrange(r, with: m + choisi + m)
        let a = texte.index(texte.startIndex, offsetBy: debut + m.count)
        selection = TextSelection(range: a..<texte.index(a, offsetBy: choisi.count))
    }

    /// Une puce au début de la ligne du curseur, ou retirée si elle y est.
    private func puce() {
        let r = plage()
        let debutLigne = texte[..<r.lowerBound].lastIndex(of: "\n").map { texte.index(after: $0) } ?? texte.startIndex
        let decalage = texte.distance(from: texte.startIndex, to: r.lowerBound)
        let finLigne = texte[debutLigne...].firstIndex(of: "\n") ?? texte.endIndex
        let ligne = texte[debutLigne..<finLigne]
        let dl = texte.distance(from: texte.startIndex, to: debutLigne)
        let nouveau: Int
        if ligne.hasPrefix("- ") {
            texte.removeSubrange(debutLigne..<texte.index(debutLigne, offsetBy: 2))
            nouveau = max(dl, decalage - 2)
        } else {
            texte.insert(contentsOf: "- ", at: debutLigne)
            nouveau = decalage + 2
        }
        let i = texte.index(texte.startIndex, offsetBy: min(nouveau, texte.count))
        selection = TextSelection(insertionPoint: i)
    }

    /// Retour et Effacer comme dans l'éditeur des documents (`ListesMarkdown`, Patrick, 15/12/2026 :
    /// « Regarde comment est géré le return dans les documents. On continue la liste ou les
    /// checkbox ») : Retour reprend la marque (même puce, numéro suivant, case décochée), Retour sur
    /// un élément vide ferme la liste, Effacer juste après la marque la retire d'un coup. Le
    /// `TextEditor` ne laisse pas intercepter la touche : on regarde ce que la frappe vient de changer.
    private func suiteDeListe(_ ancien: String, _ nouveau: String) {
        guard !retouche else { retouche = false; return }
        var curseur: Int?
        if let sel = selection, case .selection(let r) = sel.indices, r.isEmpty, r.lowerBound <= nouveau.endIndex {
            curseur = r.lowerBound.utf16Offset(in: nouveau)
        }
        let ed = ListesMarkdown.apresFrappe(ancien, nouveau, curseur: curseur)
        guard let ed, ed.texte != nouveau else { return }
        retouche = true
        texte = ed.texte
        let i = String.Index(utf16Offset: min(ed.curseur, ed.texte.utf16.count), in: ed.texte)
        selection = TextSelection(insertionPoint: i)
    }

    /// Une case `- [ ] ` au début de la ligne du curseur (une puce devient une case) ; sur une case,
    /// retirée.
    private func caseACocher() {
        let r = plage()
        let debutLigne = texte[..<r.lowerBound].lastIndex(of: "\n").map { texte.index(after: $0) } ?? texte.startIndex
        let decalage = texte.distance(from: texte.startIndex, to: r.lowerBound)
        let finLigne = texte[debutLigne...].firstIndex(of: "\n") ?? texte.endIndex
        let ligne = String(texte[debutLigne..<finLigne])
        let dl = texte.distance(from: texte.startIndex, to: debutLigne)
        let ancien: Int, nouveau: String
        if ligne.range(of: #"^[-*+] \[[ xX]\] "#, options: .regularExpression) != nil {
            ancien = 6; nouveau = ""
        } else if ["- ", "* ", "+ "].contains(where: ligne.hasPrefix) {
            ancien = 2; nouveau = "- [ ] "
        } else {
            ancien = 0; nouveau = "- [ ] "
        }
        texte.replaceSubrange(debutLigne..<texte.index(debutLigne, offsetBy: ancien), with: nouveau)
        let curseur = max(dl + nouveau.count, decalage - ancien + nouveau.count)
        selection = TextSelection(insertionPoint: texte.index(texte.startIndex, offsetBy: min(curseur, texte.count)))
    }

    /// `[[Titre]]` du document choisi, au curseur ; sur une sélection, `[[Titre|sélection]]` — le mot
    /// choisi reste, et mène au document. Le curseur après le lien.
    private func relier(_ nom: String) {
        guard !nom.isEmpty else { return }
        let r = plage()
        let choisi = String(texte[r]).trimmingCharacters(in: .whitespacesAndNewlines)
        let avant = r.lowerBound > texte.startIndex && !texte[texte.index(before: r.lowerBound)].isWhitespace ? " " : ""
        let lien = avant + "[[" + nom + (choisi.isEmpty || choisi.contains("\n") ? "" : "|" + choisi) + "]]"
        let debut = texte.distance(from: texte.startIndex, to: r.lowerBound)
        texte.replaceSubrange(r, with: lien)
        selection = TextSelection(insertionPoint: texte.index(texte.startIndex, offsetBy: debut + lien.count))
    }

    // MARK: Les documents

    /// Un document cité, par son nom : celui du coffre de l'appareil, ou du Mac relié.
    private func ouvrirDocument(_ titre: String) {
        if DocumentDePensee.existe(titre, store: store) { dismiss() }
        DocumentDePensee.ouvrir(titre, store: store)
    }

    /// « En faire un document » : un document du coffre, titré par la première ligne, ouvert dans
    /// l'éditeur ; la pensée reste, et le cite.
    private func enFaireUnDocument() {
        let premiere = texte.split(separator: "\n").first.map(String.init) ?? tr("Pensée")
        var titre = premiere.replacingOccurrences(of: "*", with: "").replacingOccurrences(of: "[[", with: "")
            .replacingOccurrences(of: "]]", with: "").replacingOccurrences(of: "/", with: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: "-•+ ").union(.whitespaces))
        if titre.count > 60 { titre = String(titre.prefix(60)).trimmingCharacters(in: .whitespaces) + "…" }
        if titre.isEmpty { titre = tr("Pensée") }
        let jour = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withFullDate])
        let contenu = "---\ntitre: \(titre)\ndate: \(jour)\n---\n\n# \(titre)\n\n\(texte.trimmingCharacters(in: .whitespacesAndNewlines))\n"
        let pensee = existante, actuel = texte, c = couleur
        let relier: @MainActor (String) -> Void = { nom in
            guard let pensee else { return }
            let base = (nom as NSString).deletingPathExtension
            Task { await PenseesStore.partage.enregistrer(pensee, texte: actuel + "\n\n[[\(base)]]", couleur: c) }
        }
        dismiss()
        if ModeCoffre.courant == .client {
            ClientMac.partage.creerDocument(titre: titre, texte: contenu, store: store) { chemin in
                relier((chemin as NSString).lastPathComponent)
            }
            return
        }
        let s = store
        Task {
            let r = await Task.detached(priority: .userInitiated) { () -> Result<URL, Error> in
                Result { try EditionDocument.creerDansCoffre(titre: titre, texte: contenu) }
            }.value
            switch r {
            case .success(let u):
                s.editionDemandee = u
                s.ouvrirHorsFil(url: u)
                s.vault.refresh()
                relier(u.lastPathComponent)
            case .failure(let e):
                s.errorMessage = e.localizedDescription
            }
        }
    }
}

/// Ouvrir un document cité par une pensée (`[[Titre]]`, ou la réponse d'une tâche), du mur comme
/// de la feuille : celui du coffre de l'appareil, ou du Mac relié.
@MainActor
enum DocumentDePensee {
    static func existe(_ titre: String, store: DocumentStore) -> Bool {
        if ModeCoffre.courant == .client { return ClientMac.partage.idPourNomDeFichier(titre + ".md") != nil }
        return OutilsMCPCoffre.documentNommeLocal(titre, store.vault) != nil
    }

    static func ouvrir(_ titre: String, store: DocumentStore) {
        if ModeCoffre.courant == .client {
            guard let id = ClientMac.partage.idPourNomDeFichier(titre + ".md") else {
                store.errorMessage = tr("« %@ » n’est pas dans le coffre.", titre); return
            }
            ClientMac.partage.ouvrir(id, chercher: nil, store: store)
        } else {
            guard let r = OutilsMCPCoffre.documentNommeLocal(titre, store.vault) else {
                store.errorMessage = tr("« %@ » n’est pas dans le coffre.", titre); return
            }
            store.ouvrirRapportHorsFil(r)
        }
    }
}

extension OutilsMCPCoffre {
    /// Le document que cite `[[Titre]]`, pour l'app elle-même (sans la protection des assistants).
    static func documentNommeLocal(_ titre: String, _ vault: VaultStore) -> VaultReport? {
        let t = titre.lowercased()
        return vault.reports.first { ($0.name as NSString).deletingPathExtension.lowercased() == t }
    }
}

/// « Pensée… » : les pensées, les plus récentes d'abord, sur leur papier ; une recherche dans leur
/// texte. Le choix rend la pensée.
struct ChoisirPenseeView: View {
    var choisir: (Pensee) -> Void
    @Environment(\.dismiss) private var fermer
    @ObservedObject private var pensees = PenseesStore.partage
    @State private var cherche = ""

    private var trouvees: [Pensee] {
        let mots = cherche.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).split(separator: " ")
        guard !mots.isEmpty else { return pensees.pensees.filter { !$0.enAttente } }
        return pensees.pensees.filter { p in
            let t = p.texte.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            return !p.enAttente && mots.allSatisfy { t.contains($0) }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                ColonnesPensees(minimum: 140, maximum: 220, espacement: 16, interligne: 18) {
                    ForEach(trouvees) { p in
                        Button {
                            choisir(p)
                            fermer()
                        } label: {
                            PostIt(pensee: p, taille: 0.85)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .overlay {
                if pensees.chargee && trouvees.isEmpty {
                    if cherche.isEmpty {
                        ContentUnavailableView(tr("Aucune pensée"), systemImage: "note.text")
                    } else {
                        ContentUnavailableView.search(text: cherche)
                    }
                }
            }
            .searchable(text: $cherche, placement: .navigationBarDrawer(displayMode: .always))
            .navigationTitle(tr("Pensée"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Annuler")) { fermer() } }
            }
            .task { await pensees.charger() }
        }
    }
}
