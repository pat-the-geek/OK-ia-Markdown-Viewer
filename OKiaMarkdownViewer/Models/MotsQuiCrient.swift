import Foundation

/// Des mots qui crient, en capitales, en sept langues : la vérification d'un prompt les signale
/// (`PromptDocument`), la coloration les met en rouge (l'éditeur, les vignettes, le widget). À part,
/// pour que le widget et les tests les aient sans le reste. La même liste que `coloration.js`.
enum MotsQuiCrient {
    nonisolated static let liste: Set<String> = [
        "IMPORTANT", "CRITIQUE", "JAMAIS", "TOUJOURS", "OBLIGATOIRE", "INTERDIT", "ABSOLUMENT", "SURTOUT", "IMPÉRATIF",
        "CRITICAL", "NEVER", "ALWAYS", "MUST", "MANDATORY", "FORBIDDEN", "ABSOLUTELY", "ESSENTIAL", "REQUIRED",
        "WICHTIG", "NIEMALS", "IMMER", "MUSS", "VERBOTEN",
        "NUNCA", "SIEMPRE", "OBLIGATORIO", "PROHIBIDO",
        "MAI", "SEMPRE", "OBBLIGATORIO", "VIETATO",
        "NUNCA", "SEMPRE", "PROIBIDO",
        "NOOIT", "ALTIJD", "VERPLICHT", "VERBODEN",
    ]
}
