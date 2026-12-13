import SwiftUI

/// 1.7 — Les langages d'un bloc de code, chacun avec sa petite illustration (Patrick, 12/12/2026 :
/// « créer le bloc de code avec choix du langage : petite illustration du langage avec également
/// bibliothèque des illustrations »).
///
/// Comme les badges des IA (`BadgesIA`), ce sont nos dessins : une tuile en dégradé et un symbole ou
/// un sigle, jamais le logo d'un langage (souvent une marque). L'étiquette est ce qui s'écrit après
/// ``` ; `coloration.js` la reconnaît pour colorer le bloc.
enum LangageCode: String, CaseIterable, Identifiable {
    case texte, swift, python, javascript, typescript, json, shell, sql, html, css, markdown, yaml,
         toml, xml, java, kotlin, c, cpp, csharp, go, rust, php, ruby, diff, dockerfile, math,
         // 1.7 — Un prompt (Patrick, 13/12/2026) : balises, {{variables}}, rubriques, rôles, cris.
         prompt,
         // Pour rire (Patrick, 12/12/2026 : « la langue de Star Trek ou la langue des IA : neuralese »).
         klingon, neuralese

    var id: String { rawValue }

    /// Ce qui s'écrit après ``` (rien pour un bloc sans langage).
    var etiquette: String {
        switch self {
        case .texte: ""
        case .shell: "bash"
        default: rawValue
        }
    }

    var nom: String {
        switch self {
        case .texte: tr("Sans langage")
        case .swift: "Swift"
        case .python: "Python"
        case .javascript: "JavaScript"
        case .typescript: "TypeScript"
        case .json: "JSON"
        case .shell: "Shell"
        case .sql: "SQL"
        case .html: "HTML"
        case .css: "CSS"
        case .markdown: "Markdown"
        case .yaml: "YAML"
        case .toml: "TOML"
        case .xml: "XML"
        case .java: "Java"
        case .kotlin: "Kotlin"
        case .c: "C"
        case .cpp: "C++"
        case .csharp: "C#"
        case .go: "Go"
        case .rust: "Rust"
        case .php: "PHP"
        case .ruby: "Ruby"
        case .diff: "Diff"
        case .dockerfile: "Dockerfile"
        case .math: tr("Formule")
        case .prompt: tr("Prompt")
        case .klingon: "Klingon"
        case .neuralese: "Neuralese"
        }
    }

    /// Ce que fait le langage, en image (Patrick, 12/12/2026 : « ça doit être beau et parlant ») :
    /// une base pour SQL, un pinceau pour CSS, un conteneur pour Docker, le lièvre de Go, la gemme
    /// de Ruby, la tasse de Java.
    var symbole: String {
        switch self {
        case .texte: "doc.plaintext.fill"
        case .swift: "swift"
        case .python: "lizard.fill"
        case .javascript: "cursorarrow.click.2"
        case .typescript: "checkmark.shield.fill"
        case .json: "curlybraces"
        case .shell: "terminal.fill"
        case .sql: "cylinder.split.1x2.fill"
        case .html: "chevron.left.slash.chevron.right"
        case .css: "paintbrush.pointed.fill"
        case .markdown: "textformat"
        case .yaml: "list.bullet.indent"
        case .toml: "slider.horizontal.3"
        case .xml: "chevron.left.forwardslash.chevron.right"
        case .java: "cup.and.saucer.fill"
        case .kotlin: "smartphone"
        case .c: "cpu.fill"
        case .cpp: "memorychip.fill"
        case .csharp: "number"
        case .go: "hare.fill"
        case .rust: "gearshape.2.fill"
        case .php: "server.rack"
        case .ruby: "diamond.fill"
        case .diff: "plus.forwardslash.minus"
        case .dockerfile: "shippingbox.fill"
        case .math: "function"
        case .prompt: "text.bubble.fill"
        case .klingon: "bolt.shield.fill"
        case .neuralese: "point.3.connected.trianglepath.dotted"
        }
    }

    /// Le sigle sous le symbole, comme une extension de fichier.
    var sigle: String {
        switch self {
        case .texte: "TXT"
        case .swift: "SWIFT"
        case .python: "PY"
        case .javascript: "JS"
        case .typescript: "TS"
        case .json: "JSON"
        case .shell: "SH"
        case .sql: "SQL"
        case .html: "HTML"
        case .css: "CSS"
        case .markdown: "MD"
        case .yaml: "YAML"
        case .toml: "TOML"
        case .xml: "XML"
        case .java: "JAVA"
        case .kotlin: "KT"
        case .c: "C"
        case .cpp: "C++"
        case .csharp: "C#"
        case .go: "GO"
        case .rust: "RS"
        case .php: "PHP"
        case .ruby: "RB"
        case .diff: "DIFF"
        case .dockerfile: "DOCKER"
        case .math: "MATH"
        case .prompt: "PROMPT"
        case .klingon: "TLH"
        case .neuralese: "LATENT"
        }
    }

    /// Les deux teintes du dégradé, qui évoquent le langage sans copier son logo.
    var couleurs: [Color] {
        switch self {
        case .texte: [Color(hexLangage: 0xAEAEB2), Color(hexLangage: 0x7C7C80)]
        case .swift: [Color(hexLangage: 0xF7743C), Color(hexLangage: 0xE0442A)]
        case .python: [Color(hexLangage: 0x4B8BBE), Color(hexLangage: 0x2B5B84)]
        case .javascript: [Color(hexLangage: 0xF7DF1E), Color(hexLangage: 0xE2B100)]
        case .typescript: [Color(hexLangage: 0x3178C6), Color(hexLangage: 0x235A97)]
        case .json: [Color(hexLangage: 0x7D8590), Color(hexLangage: 0x4B535C)]
        case .shell: [Color(hexLangage: 0x3A3F44), Color(hexLangage: 0x1B1F21)]
        case .sql: [Color(hexLangage: 0x0097A7), Color(hexLangage: 0x00626E)]
        case .html: [Color(hexLangage: 0xF06529), Color(hexLangage: 0xC23B16)]
        case .css: [Color(hexLangage: 0x2D8FD5), Color(hexLangage: 0x663399)]
        case .markdown: [Color(hexLangage: 0x48484A), Color(hexLangage: 0x1C1C1E)]
        case .yaml: [Color(hexLangage: 0xD9363E), Color(hexLangage: 0x9E1016)]
        case .toml: [Color(hexLangage: 0xA0522D), Color(hexLangage: 0x6E3416)]
        case .xml: [Color(hexLangage: 0x0A7BC4), Color(hexLangage: 0x004A85)]
        case .java: [Color(hexLangage: 0xF08A24), Color(hexLangage: 0xB05400)]
        case .kotlin: [Color(hexLangage: 0x7F52FF), Color(hexLangage: 0xC711E1)]
        case .c: [Color(hexLangage: 0x6E7FD6), Color(hexLangage: 0x3949AB)]
        case .cpp: [Color(hexLangage: 0x0B74C2), Color(hexLangage: 0x004482)]
        case .csharp: [Color(hexLangage: 0xA661C2), Color(hexLangage: 0x68217A)]
        case .go: [Color(hexLangage: 0x29BEB0), Color(hexLangage: 0x0089AB)]
        case .rust: [Color(hexLangage: 0xDE5833), Color(hexLangage: 0x8E2F1E)]
        case .php: [Color(hexLangage: 0x8892BF), Color(hexLangage: 0x4F5B93)]
        case .ruby: [Color(hexLangage: 0xE0393E), Color(hexLangage: 0x9B1B16)]
        case .diff: [Color(hexLangage: 0x2DA44E), Color(hexLangage: 0xCF222E)]
        case .dockerfile: [Color(hexLangage: 0x2496ED), Color(hexLangage: 0x1D63ED)]
        case .math: [Color(hexLangage: 0x5E5CE6), Color(hexLangage: 0x3634A3)]
        case .prompt: [Color(hexLangage: 0xE8972E), Color(hexLangage: 0xB4500F)]
        case .klingon: [Color(hexLangage: 0xC62828), Color(hexLangage: 0x2A0606)]
        case .neuralese: [Color(hexLangage: 0x00D4FF), Color(hexLangage: 0x7C3AED)]
        }
    }

    /// Le sigle en noir sur les fonds clairs (le jaune de JavaScript).
    var encre: Color { self == .javascript ? Color(hexLangage: 0x1C1C1E) : .white }

    /// Les plus courants d'abord ; les autres par ordre alphabétique.
    static let courants: [LangageCode] = [.texte, .swift, .python, .javascript, .typescript, .json, .shell, .sql,
                                          .html, .css, .markdown, .yaml]

    static func de(etiquette: String) -> LangageCode? {
        let e = etiquette.lowercased()
        if e.isEmpty { return .texte }
        if ["sh", "zsh", "shell", "console"].contains(e) { return .shell }
        let alias: [String: LangageCode] = [
            "js": .javascript, "jsx": .javascript, "mjs": .javascript, "ts": .typescript, "tsx": .typescript,
            "py": .python, "python3": .python, "rb": .ruby, "rs": .rust, "kt": .kotlin, "kts": .kotlin,
            "golang": .go, "cs": .csharp, "c#": .csharp, "c++": .cpp, "cc": .cpp, "hpp": .cpp, "h": .c,
            "yml": .yaml, "md": .markdown, "htm": .html, "xhtml": .html, "svg": .xml, "plist": .xml,
            "jsonc": .json, "json5": .json, "docker": .dockerfile, "patch": .diff, "postgresql": .sql,
            "mysql": .sql, "sqlite": .sql, "scss": .css, "less": .css, "text": .texte, "txt": .texte,
            "plaintext": .texte, "latex": .math, "katex": .math,
            "prompts": .prompt, "llm": .prompt, "system-prompt": .prompt,
            "tlh": .klingon, "tlhingan": .klingon, "neural": .neuralese, "latent": .neuralese,
        ]
        if let l = alias[e] { return l }
        return allCases.first { $0.etiquette == e || $0.rawValue == e }
    }
}

/// La petite illustration d'un langage : une tuile en relief (dégradé, reflet, liseré, ombre de sa
/// couleur), le symbole de ce que fait le langage et, dès qu'il y a la place, son sigle.
struct BadgeLangage: View {
    let langage: LangageCode
    var taille: CGFloat = 28

    private var avecSigle: Bool { taille >= 36 }

    var body: some View {
        let forme = RoundedRectangle(cornerRadius: taille * 0.25, style: .continuous)
        ZStack {
            forme.fill(LinearGradient(colors: langage.couleurs, startPoint: .topLeading, endPoint: .bottomTrailing))
            // Le reflet du haut, qui donne le relief.
            forme.fill(LinearGradient(colors: [.white.opacity(0.30), .white.opacity(0)], startPoint: .top, endPoint: .center))
            VStack(spacing: taille * 0.04) {
                Image(systemName: langage.symbole)
                    .font(.system(size: taille * (avecSigle ? 0.40 : 0.50), weight: .semibold))
                    .foregroundStyle(langage.encre)
                    .shadow(color: .black.opacity(0.22), radius: taille * 0.03, y: taille * 0.02)
                if avecSigle {
                    Text(langage.sigle)
                        .font(.system(size: taille * 0.16, weight: .heavy, design: .rounded))
                        .tracking(taille * 0.008)
                        .foregroundStyle(langage.encre.opacity(0.9))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, taille * 0.08)
                }
            }
            .offset(y: avecSigle ? taille * 0.02 : 0)
            forme.strokeBorder(.white.opacity(0.25), lineWidth: max(0.5, taille * 0.02))
        }
        .frame(width: taille, height: taille)
        .shadow(color: (langage.couleurs.last ?? .black).opacity(0.35), radius: taille * 0.08, y: taille * 0.05)
        .accessibilityHidden(true)
    }
}

/// Le choix du langage d'un nouveau bloc de code : la bibliothèque des illustrations, les derniers
/// choisis en tête.
struct ChoixLangageView: View {
    var choisir: (LangageCode) -> Void
    /// « Langage du bloc » quand on change celui d'un bloc existant.
    var titre: String? = nil
    /// Le langage du bloc qu'on change : entouré dans la grille.
    var actuel: LangageCode? = nil
    @Environment(\.dismiss) private var fermer
    @State private var recherche = ""
    @AppStorage("okia.langagesRecents") private var recentsBruts = ""

    static func retenir(_ l: LangageCode) {
        let cle = "okia.langagesRecents"
        var r = (UserDefaults.standard.string(forKey: cle) ?? "").split(separator: ",").map(String.init)
        r.removeAll { $0 == l.rawValue }
        r.insert(l.rawValue, at: 0)
        UserDefaults.standard.set(r.prefix(6).joined(separator: ","), forKey: cle)
    }

    private var recents: [LangageCode] {
        recentsBruts.split(separator: ",").compactMap { LangageCode(rawValue: String($0)) }
    }

    /// Pour rire : la langue des Klingons et celle des IA, à part, en bas de la grille.
    static let pourRire: [LangageCode] = [.klingon, .neuralese]

    private var tous: [LangageCode] {
        let autres = LangageCode.allCases.filter { !LangageCode.courants.contains($0) && !Self.pourRire.contains($0) }
            .sorted { $0.nom < $1.nom }
        let liste = LangageCode.courants + autres
        let q = recherche.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return liste }
        return (liste + Self.pourRire).filter { $0.nom.lowercased().contains(q) || $0.etiquette.contains(q) }
    }

    private let grille = [GridItem(.adaptive(minimum: 92), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if recherche.isEmpty, !recents.isEmpty {
                        section(tr("Récents"), recents)
                    }
                    section(recherche.isEmpty ? tr("Tous les langages") : tr("Résultats"), tous)
                    if recherche.isEmpty { section(tr("Pour s’amuser"), Self.pourRire) }
                }
                .padding()
            }
            .searchable(text: $recherche, prompt: Text(tr("Langage")))
            .navigationTitle(titre ?? tr("Bloc de code"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Annuler")) { fermer() } }
            }
        }
    }

    private func section(_ titre: String, _ liste: [LangageCode]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(titre).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            LazyVGrid(columns: grille, spacing: 16) {
                ForEach(liste) { l in
                    Button {
                        Self.retenir(l)
                        choisir(l)
                        fermer()
                    } label: {
                        VStack(spacing: 6) {
                            BadgeLangage(langage: l, taille: 56)
                                .padding(4)
                                .overlay {
                                    if l == actuel {
                                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                                            .strokeBorder(Color.accentColor, lineWidth: 3)
                                    }
                                }
                                .overlay(alignment: .topTrailing) {
                                    if l == actuel {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.title3)
                                            .foregroundStyle(.white, Color.accentColor)
                                            .offset(x: 6, y: -6)
                                    }
                                }
                            Text(l.nom).font(.caption.weight(l == actuel ? .bold : .regular))
                                .foregroundStyle(.primary).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(l.nom)
                }
            }
        }
    }
}

private extension Color {
    init(hexLangage v: UInt32) {
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

/// Un bloc de code du texte source (```swift … ```), pour son badge et pour changer son langage
/// (Patrick, 12/12/2026 : « le petit logo du langage pour identifier la zone ; on doit pouvoir
/// modifier le langage du bloc de code »).
struct BlocCodeSource: Identifiable, Equatable {
    var id: Int { ouverture.location }
    /// La ligne d'ouverture, sans son retour à la ligne.
    var ouverture: NSRange
    /// Le mot du langage sur cette ligne (longueur 0, juste après les accents graves, s'il n'y en a pas).
    var plageEtiquette: NSRange
    var etiquette: String
    /// Le texte du bloc, entre ses deux lignes.
    var contenu: String
    /// Ce qui n'est pas du code qu'on lit : un diagramme, une carte, une formule.
    var special: Bool { ["mermaid", "leaflet", "math", "latex", "katex"].contains(etiquette.lowercased()) }
    var langage: LangageCode { LangageCode.de(etiquette: etiquette) ?? .texte }

    /// Les blocs du texte, dans l'ordre. Un bloc jamais fermé va jusqu'à la fin.
    static func dans(_ ns: NSString, limite: Int = 400) -> [BlocCodeSource] {
        var blocs: [BlocCodeSource] = []
        var position = 0
        var ouvert: (ouverture: NSRange, etiquette: NSRange, mot: String, marque: Character, n: Int, debutContenu: Int)?
        while position < ns.length, blocs.count < limite {
            let ligne = ns.lineRange(for: NSRange(location: position, length: 0))
            var sansFin = ligne
            while sansFin.length > 0, [10, 13].contains(ns.character(at: sansFin.location + sansFin.length - 1)) { sansFin.length -= 1 }
            let texte = ns.substring(with: sansFin)
            let retrait = texte.prefix { $0 == " " }.count
            let reste = texte.dropFirst(retrait)
            if retrait <= 3, let m = reste.first, m == "`" || m == "~" {
                let n = reste.prefix { $0 == m }.count
                if n >= 3 {
                    if let o = ouvert {
                        if m == o.marque, n >= o.n, reste.dropFirst(n).allSatisfy({ $0 == " " || $0 == "\t" }) {
                            let contenu = ns.substring(with: NSRange(location: o.debutContenu, length: max(0, ligne.location - o.debutContenu)))
                            blocs.append(BlocCodeSource(ouverture: o.ouverture, plageEtiquette: o.etiquette, etiquette: o.mot,
                                                        contenu: contenu))
                            ouvert = nil
                        }
                    } else {
                        let apres = reste.dropFirst(n)
                        let blancs = apres.prefix { $0 == " " || $0 == "\t" }.count
                        let mot = String(apres.dropFirst(blancs).prefix { !$0.isWhitespace && $0 != "{" })
                        let debutMot = sansFin.location + (retrait + n + blancs)
                        let plage = NSRange(location: mot.isEmpty ? sansFin.location + retrait + n : debutMot,
                                            length: (mot as NSString).length)
                        ouvert = (sansFin, plage, mot, m, n, ligne.location + ligne.length)
                    }
                }
            }
            position = ligne.location + max(ligne.length, 1)
        }
        if let o = ouvert {
            let contenu = ns.substring(from: min(o.debutContenu, ns.length))
            blocs.append(BlocCodeSource(ouverture: o.ouverture, plageEtiquette: o.etiquette, etiquette: o.mot, contenu: contenu))
        }
        return blocs
    }

    /// Le bloc où se trouve `position` (sur sa ligne d'ouverture ou dedans).
    static func autour(_ position: Int, dans ns: NSString) -> BlocCodeSource? {
        dans(ns).first { b in
            let fin = b.ouverture.location + b.ouverture.length + (b.contenu as NSString).length + 1
            return position >= b.ouverture.location && position <= fin
        }
    }
}
