import SwiftUI

// 1.7 — Les badges des IA, dans les révisions (Patrick, 12/12/2026 : « une petite librairie
// d'illustration pour les ia connues : une dizaine »). Nos propres dessins, pas les logos des
// éditeurs : un carré arrondi aux couleurs de la famille et un symbole du système qui l'évoque.
// Les logos sont des marques ; un badge à nous se reconnaît sans les imiter.
//
// La famille se lit dans le nom que l'assistant donne en se branchant par MCP (`clientInfo` :
// « claude-code 2.1 », « codex-mcp-client 0.5 », « Visual Studio Code »…), ou « Apple Intelligence »
// pour les écritures de l'app elle-même (`RevisionsDocument.appleIntelligence`).

enum FamilleIA: String, CaseIterable, Identifiable {
    case appleIntelligence, claude, openai, copilot, gemini, mistral, cursor, perplexity, windsurf, zed, local, autre
    /// Pas des IA : vous (une révision faite à la main), un appareil relié, un autre logiciel — dans
    /// le même style, pour que la liste des révisions se lise d'un coup d'œil (Patrick, 12/12/2026).
    case personne, appareil, externe

    var id: String { rawValue }

    /// La famille d'un nom d'assistant.
    static func de(_ auteur: String?) -> FamilleIA {
        guard let auteur, !auteur.isEmpty else { return .autre }
        let p = auteur.lowercased().replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ")
        if p.hasPrefix("apple intelligence") { return .appleIntelligence }
        if p.contains("claude") || p.contains("anthropic") { return .claude }
        // dot : les conversations de ChatGPT relayées au Mac du coffre (Patrick, 13/12/2026).
        if p.contains("codex") || p.contains("chatgpt") || p.contains("openai")
            || p.range(of: #"(^|\s)dot(\s|$)"#, options: .regularExpression) != nil { return .openai }
        if p.contains("copilot") || p.contains("visual studio code") || p == "vscode" || p.hasPrefix("vscode ") { return .copilot }
        if p.contains("gemini") || p.contains("google") { return .gemini }
        if p.contains("mistral") || p.contains("le chat") { return .mistral }
        if p.contains("cursor") { return .cursor }
        if p.contains("perplexity") { return .perplexity }
        if p.contains("windsurf") || p.contains("codeium") { return .windsurf }
        if p.hasPrefix("zed") { return .zed }
        if p.contains("ollama") || p.contains("lm studio") || p.contains("lmstudio") || p.contains("llama") { return .local }
        return .autre
    }

    /// Le symbole du système qui l'évoque, sans reprendre un logo.
    var symbole: String {
        switch self {
        case .appleIntelligence: "apple.intelligence"
        case .claude: "sparkle"
        case .openai: "circle.hexagonpath"
        case .copilot: "chevron.left.forwardslash.chevron.right"
        case .gemini: "rhombus.fill"
        case .mistral: "wind"
        case .cursor: "cursorarrow"
        case .perplexity: "sparkle.magnifyingglass"
        case .windsurf: "water.waves"
        case .zed: "bolt.fill"
        case .local: "desktopcomputer"
        case .autre: "sparkles"
        case .personne: "person.fill"
        case .appareil: "laptopcomputer.and.iphone"
        case .externe: "doc.badge.ellipsis"
        }
    }

    /// Le dégradé du fond, du haut à gauche au bas à droite.
    var couleurs: [Color] {
        switch self {
        case .appleIntelligence: [Color(hex: 0xF5A623), Color(hex: 0xE5487D), Color(hex: 0x8E5CF7), Color(hex: 0x3B8CF6)]
        case .claude: [Color(hex: 0xE58A6A), Color(hex: 0xC2552F)]
        case .openai: [Color(hex: 0x3A3A3C), Color(hex: 0x0D0D0D)]
        case .copilot: [Color(hex: 0x8957E5), Color(hex: 0x24292F)]
        case .gemini: [Color(hex: 0x4F8DF7), Color(hex: 0x9B72CB)]
        case .mistral: [Color(hex: 0xFFB000), Color(hex: 0xFA520F)]
        case .cursor: [Color(hex: 0x5A5A5E), Color(hex: 0x1C1C1E)]
        case .perplexity: [Color(hex: 0x2BA3B0), Color(hex: 0x136B74)]
        case .windsurf: [Color(hex: 0x34C3A8), Color(hex: 0x0B6E78)]
        case .zed: [Color(hex: 0x3E7BFA), Color(hex: 0x0A3FB0)]
        case .local: [Color(hex: 0x8E8E93), Color(hex: 0x48484A)]
        case .autre: [Color(hex: 0xFF9F0A), Color(hex: 0xE07A00)]
        case .personne: [Color(hex: 0x7FA7CF), Color(hex: 0x3F6690)]
        case .appareil: [Color(hex: 0x9AA6B2), Color(hex: 0x5B6672)]
        case .externe: [Color(hex: 0xC7C7CC), Color(hex: 0x8E8E93)]
        }
    }

    /// Le nom à montrer quand l'assistant n'en donne pas de lisible (la galerie, l'accessibilité).
    var nom: String {
        switch self {
        case .appleIntelligence: "Apple Intelligence"
        case .claude: "Claude"
        case .openai: "ChatGPT, Codex, dot"
        case .copilot: "GitHub Copilot"
        case .gemini: "Gemini"
        case .mistral: "Mistral"
        case .cursor: "Cursor"
        case .perplexity: "Perplexity"
        case .windsurf: "Windsurf"
        case .zed: "Zed"
        case .local: tr("Modèle local")
        case .autre: tr("Un assistant")
        case .personne: tr("Vous")
        case .appareil: tr("Un appareil relié")
        case .externe: tr("Hors de md Viewer")
        }
    }
}

/// Le badge d'une famille d'IA : un carré arrondi en dégradé, en relief comme ceux des langages
/// (`BadgeLangage` : reflet, liseré, ombre de sa couleur), son symbole en blanc.
struct BadgeIA: View {
    let famille: FamilleIA
    var taille: CGFloat = 28

    var body: some View {
        let forme = RoundedRectangle(cornerRadius: taille * 0.27, style: .continuous)
        ZStack {
            forme.fill(LinearGradient(colors: famille.couleurs, startPoint: .topLeading, endPoint: .bottomTrailing))
            forme.fill(LinearGradient(colors: [.white.opacity(0.30), .white.opacity(0)], startPoint: .top, endPoint: .center))
            Image(systemName: famille.symbole)
                .font(.system(size: taille * 0.5, weight: .semibold))
                .foregroundStyle(.white)
                .symbolRenderingMode(.monochrome)
                .shadow(color: .black.opacity(0.22), radius: taille * 0.03, y: taille * 0.02)
            forme.strokeBorder(.white.opacity(0.25), lineWidth: max(0.5, taille * 0.02))
        }
        .frame(width: taille, height: taille)
        .shadow(color: (famille.couleurs.last ?? .black).opacity(0.30), radius: taille * 0.08, y: taille * 0.05)
        .accessibilityHidden(true)
    }
}

/// Le nom d'un assistant et sa version, séparés : « claude-code 2.1.3 » → (« Claude Code », « 2.1.3 »).
enum NomAssistant {
    static func separer(_ auteur: String) -> (nom: String, version: String?) {
        let mots = auteur.split(separator: " ").map(String.init)
        var version: String?
        if mots.count > 1, let d = mots.last, let c = d.first,
           c.isNumber || (c == "v" && d.dropFirst().first?.isNumber == true) {
            version = c == "v" ? String(d.dropFirst()) : d
        }
        return (SessionEdition.nomCourt(auteur), version)
    }
}

#if DEBUG
/// La galerie des badges, pour les voir tous (harnais OKIA_BADGES_IA).
struct GalerieBadgesIA: View {
    var body: some View {
        List(FamilleIA.allCases) { f in
            HStack(spacing: 12) {
                BadgeIA(famille: f)
                Text(f.nom)
            }
        }
    }
}
#endif

private extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}
