import SwiftUI

/// 1.7 — Le code et les prompts colorés dans la vignette d'un document (Patrick, 13/12/2026 : « On
/// pourrait mettre le texte colorisé dans la vignette pour les prompts ou les parties de code »).
///
/// L'extrait d'une carte (`ApercusDocuments.lire`) garde un bloc de code entre ses clôtures
/// (```swift … ```) ; un document prompt y est tout entier, en ```prompt. Ici, ces lignes prennent
/// la chasse fixe et les couleurs du lecteur (`coloration.js`), en plus simple : une vignette montre
/// quelques lignes, pas un éditeur de code.
enum ColorationExtrait {
    /// Ce qui s'écrit après ``` et que la vignette garde : du code ou un prompt, pas un diagramme
    /// (mermaid), une formule ni un graphique.
    nonisolated static let langages: Set<String> = [
        "swift", "python", "py", "python3", "javascript", "js", "jsx", "mjs", "typescript", "ts", "tsx", "json",
        "bash", "sh", "shell", "zsh", "console", "sql", "html", "css", "scss", "yaml", "yml", "toml", "ini", "xml",
        "java", "kotlin", "kt", "c", "cpp", "c++", "h", "objc", "csharp", "cs", "go", "rust", "rs", "php", "ruby",
        "rb", "diff", "dockerfile", "dart", "scala", "prompt", "prompts", "llm", "system-prompt",
    ]

    /// Le langage d'une ligne de clôture ouvrante (« ```swift » → « swift »), s'il est gardé.
    nonisolated static func langage(cloture l: String) -> String? {
        let e = l.drop { $0 == "`" || $0 == "~" }.trimmingCharacters(in: .whitespaces)
            .split(separator: " ").first.map { $0.lowercased() } ?? ""
        return langages.contains(e) ? e : nil
    }

    private enum Genre { case commentaire, chaine, motCle, nombre, type, balise, variable, role, cri, titre }

    private static func dyn(_ clair: UInt32, _ sombre: UInt32) -> UIColor {
        func c(_ h: UInt32) -> UIColor {
            UIColor(red: CGFloat((h >> 16) & 0xFF) / 255, green: CGFloat((h >> 8) & 0xFF) / 255, blue: CGFloat(h & 0xFF) / 255, alpha: 1)
        }
        return UIColor { $0.userInterfaceStyle == .dark ? c(sombre) : c(clair) }
    }

    private static func couleur(_ g: Genre) -> Color {
        let c: UIColor
        switch g {
        case .commentaire: c = dyn(0x8A877D, 0x8C9096)
        case .chaine: c = dyn(0x3D7A2A, 0xA6D189)
        case .motCle, .titre: c = dyn(0xB4500F, 0xF5A05A)
        case .nombre: c = dyn(0x7B47A8, 0xC6A0F6)
        case .type, .balise: c = dyn(0x1D6A9E, 0x7DC4E4)
        case .variable: c = dyn(0xB4500F, 0xF5B565)
        case .role: c = dyn(0x9C3F86, 0xF4A6D7)
        case .cri: c = dyn(0xC2281F, 0xFF7B72)
        }
        return Color(uiColor: c)
    }

    private static let chaines = #""(?:[^"\\\n]|\\.)*"|'(?:[^'\\\n]|\\.)*'"#
    private static let nombres = #"\b\d+(?:\.\d+)?\b"#
    private static let motsCles = "\\b(?:" + ("func def fn fun function class struct enum protocol interface extension import from " +
        "return if else elif for while in let var const val guard switch case default break continue try catch " +
        "throw throws async await public private static final self this super new nil null None true false True " +
        "False and or not lambda yield package use mod impl pub mut match where select insert update delete into " +
        "values create table join on as is echo export local then fi do done esac").split(separator: " ").joined(separator: "|") + ")\\b"
    private static let types = #"\b[A-Z][A-Za-z0-9_]*\b"#

    /// Les règles d'un langage, dans l'ordre : la première qui prend un passage le garde.
    private static func regles(_ l: String) -> [(Genre, String)] {
        switch l {
        case "prompt", "prompts", "llm", "system-prompt":
            let cris = MotsQuiCrient.liste.sorted { $0.count > $1.count }
                .map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|")
            return [(.commentaire, #"<!--.*?-->"#), (.variable, #"\{\{\s*[^{}\n]{1,60}?\s*\}\}"#),
                    (.balise, #"</?[A-Za-z][\w.-]*(?:\s[^<>\n]*)?/?>"#),
                    (.titre, #"^[ \t]*#{1,6}[ \t].*$"#),
                    (.role, #"^[ \t]*(?:System|User|Assistant|Human|Developer|AI|Système|Utilisateur|Développeur|Rôle|Role|Rolle|Benutzer|Sistema|Usuario|Utente)[ \t]*:"#),
                    (.cri, "(?<![\\p{L}\\p{N}])(?:" + cris + ")(?![\\p{L}\\p{N}])")]
        case "html", "xml":
            return [(.commentaire, #"<!--.*?-->"#), (.chaine, chaines), (.balise, #"</?[A-Za-z][\w:.-]*|/?>"#)]
        case "css", "scss":
            return [(.commentaire, #"/\*.*?\*/"#), (.chaine, chaines), (.motCle, #"[\w-]+(?=\s*:)"#), (.nombre, #"#[\da-fA-F]{3,8}\b|\b\d+(?:\.\d+)?(?:px|em|rem|%)?"#)]
        case "json":
            return [(.type, #""(?:[^"\\\n]|\\.)*"(?=\s*:)"#), (.chaine, chaines), (.nombre, nombres), (.motCle, #"\b(?:true|false|null)\b"#)]
        case "diff":
            return [(.chaine, #"^\+.*$"#), (.cri, #"^-.*$"#), (.commentaire, #"^@@.*$"#)]
        case "sql":
            return [(.commentaire, #"--.*$"#), (.chaine, chaines), (.motCle, "(?i)" + motsCles), (.nombre, nombres)]
        case "python", "py", "python3", "bash", "sh", "shell", "zsh", "console", "yaml", "yml", "toml", "ini", "ruby", "rb", "dockerfile":
            return [(.commentaire, #"#.*$"#), (.chaine, chaines), (.motCle, motsCles), (.nombre, nombres), (.type, types)]
        default:
            return [(.commentaire, #"//.*$|/\*.*?\*/"#), (.chaine, chaines), (.motCle, motsCles), (.nombre, nombres), (.type, types)]
        }
    }

    private static var compilees: [String: (NSRegularExpression, [Genre])] = [:]

    private static func expression(_ l: String) -> (NSRegularExpression, [Genre])? {
        if let e = compilees[l] { return e }
        var r = regles(l)
        var options: NSRegularExpression.Options = [.anchorsMatchLines]
        if let i = r.firstIndex(where: { $0.1.hasPrefix("(?i)") }) {
            r[i].1 = String(r[i].1.dropFirst(4)); options.insert(.caseInsensitive)
        }
        guard let re = try? NSRegularExpression(pattern: r.map { "(" + $0.1 + ")" }.joined(separator: "|"), options: options) else { return nil }
        compilees[l] = (re, r.map(\.0))
        return compilees[l]
    }

    /// Un extrait entier : le texte par `enLigne`, les blocs entre leurs clôtures colorés, à la taille
    /// `police` (la carte de l'accueil, le widget).
    static func extrait(_ e: String, police: CGFloat, enLigne: (String) -> AttributedString) -> AttributedString {
        guard e.contains("```") else { return enLigne(e) }
        var sortie = AttributedString()
        var texte: [String] = [], code: [String] = []
        var bloc: String?
        func ajouter(_ a: AttributedString) {
            if !sortie.characters.isEmpty { sortie += AttributedString("\n") }
            sortie += a
        }
        func vider() {
            if !texte.isEmpty { ajouter(enLigne(texte.joined(separator: "\n"))); texte = [] }
            if let l = bloc, !code.isEmpty { ajouter(colorer(code.joined(separator: "\n"), langage: l, police: police)) }
            code = []
        }
        for ligne in e.components(separatedBy: "\n") {
            if ligne.hasPrefix("```") {
                vider()
                bloc = bloc == nil ? (Self.langage(cloture: ligne) ?? "texte") : nil
            } else if bloc != nil {
                code.append(ligne)
            } else {
                texte.append(ligne)
            }
        }
        vider()
        return sortie
    }

    /// Les lignes d'un bloc, en chasse fixe et colorées.
    static func colorer(_ texte: String, langage: String, police: CGFloat) -> AttributedString {
        let taille = police * 0.9
        var base = AttributeContainer()
        base.font = .system(size: taille, design: .monospaced)
        guard let (re, genres) = expression(langage) else { return AttributedString(texte, attributes: base) }
        let ns = texte as NSString
        var sortie = AttributedString()
        var dernier = 0
        for m in re.matches(in: texte, range: NSRange(location: 0, length: ns.length)) {
            guard let i = (1...genres.count).first(where: { m.range(at: $0).location != NSNotFound }) else { continue }
            if m.range.location > dernier {
                sortie += AttributedString(ns.substring(with: NSRange(location: dernier, length: m.range.location - dernier)), attributes: base)
            }
            let g = genres[i - 1]
            var a = AttributedString(ns.substring(with: m.range), attributes: base)
            a.foregroundColor = couleur(g)
            if [.motCle, .titre, .variable, .role, .cri].contains(g) {
                a.font = .system(size: taille, weight: .semibold, design: .monospaced)
            }
            if g == .variable { a.backgroundColor = Color(red: 0xE8 / 255, green: 0x97 / 255, blue: 0x2E / 255).opacity(0.18) }
            sortie += a
            dernier = NSMaxRange(m.range)
        }
        if dernier < ns.length { sortie += AttributedString(ns.substring(from: dernier), attributes: base) }
        return sortie
    }
}
