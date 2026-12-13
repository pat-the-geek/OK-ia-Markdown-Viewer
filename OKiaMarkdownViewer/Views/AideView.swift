import SwiftUI

/// 1.7 — L'aide dans l'app (Patrick, 13/12/2026 : « intégrer l'assistance en ligne de ok-ia dans
/// l'app, mais optimisée pour l'application et qui ne parle que de md Viewer », puis « l'interface
/// doit être belle, optimisée pour md Viewer »).
///
/// Seule la question part, sur `/api/mdviewer-chat` d'ok-ia.ch, qui répond à partir de la base de
/// connaissances de md Viewer (`public/data/mdviewer-kb.md` du dépôt du site), avec Euria
/// (Infomaniak, en Suisse) et sans secours ailleurs. Jamais un document, jamais le coffre : la
/// question, la langue de l'app et le genre d'appareil (pour répondre avec ses gestes).
/// Dix questions par jour, compteur propre à l'app (`aide-app` dans `api/budget.py`).
///
/// La forme est celle de l'accueil : le papier orangé des cartes, les titres à empattements, la
/// signature OK-ia. Une réponse se lit comme une page, pas comme une bulle de messagerie.
struct AideView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var largeur
    @State private var echanges: [AideMessage] = []
    @State private var question = ""
    @State private var enCours = false
    @State private var erreur: String?
    @State private var restantes: Int?
    @FocusState private var champActif: Bool

    static let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)
    private var orange: Color { Self.orange }

    private struct Suggestion: Hashable { let texte: String; let symbole: String }

    private var suggestions: [Suggestion] {
        [Suggestion(texte: tr("Comment modifier un modèle ?"), symbole: "doc.badge.gearshape"),
         Suggestion(texte: tr("Comment brancher Claude sur mon coffre ?"), symbole: "point.3.connected.trianglepath.dotted"),
         Suggestion(texte: tr("Comment transformer un rapport en diaporama ?"), symbole: "play.rectangle.on.rectangle"),
         Suggestion(texte: tr("Que contient l’option Analytic ?"), symbole: "sparkles")]
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        if echanges.isEmpty {
                            accueil
                        } else {
                            ForEach(echanges) { message($0) }
                        }
                        if enCours { attente }
                        if let erreur { avis(erreur) }
                        Color.clear.frame(height: 1).id("fin")
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 18)
                    .frame(maxWidth: 680)
                    .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
                .background(Color(.systemGroupedBackground))
                .onChange(of: echanges.count) { _, _ in
                    withAnimation(.snappy) { proxy.scrollTo("fin", anchor: .bottom) }
                }
                .onChange(of: enCours) { _, _ in
                    withAnimation(.snappy) { proxy.scrollTo("fin", anchor: .bottom) }
                }
            }
            .safeAreaInset(edge: .bottom) { saisie }
            .navigationTitle(tr("Aide"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !echanges.isEmpty {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            withAnimation(.snappy) { echanges = []; erreur = nil }
                        } label: {
                            Label(tr("Nouvelle question"), systemImage: "square.and.pencil")
                        }
                        .disabled(enCours)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Terminé")) { dismiss() }
                }
            }
        }
        .tint(orange)
    }

    // MARK: L'accueil de l'aide

    private var accueil: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: "questionmark.bubble.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(orange)
                Text(tr("Comment pouvons-nous vous aider ?"))
                    .font(.system(.largeTitle, design: .serif, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                Text(tr("Une question sur md Viewer ? La réponse vient de sa documentation, dans la langue de l’app."))
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 8)

            let colonnes = largeur == .regular
                ? [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
                : [GridItem(.flexible())]
            LazyVGrid(columns: colonnes, spacing: 12) {
                ForEach(suggestions, id: \.self) { s in
                    Button { envoyer(s.texte) } label: { carteSuggestion(s) }
                        .buttonStyle(.plain)
                        .disabled(enCours)
                }
            }

            confidentialite
        }
    }

    private func carteSuggestion(_ s: Suggestion) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: s.symbole)
                .font(.title3)
                .foregroundStyle(orange)
                .frame(width: 28)
            Text(s.texte)
                .font(.system(.body, design: .serif, weight: .semibold))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Image(systemName: "arrow.up.forward")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(16)
        // Sur deux colonnes, des cartes de même hauteur ; sur une, chacune à la sienne.
        .frame(maxWidth: .infinity, minHeight: largeur == .regular ? 76 : nil, alignment: .topLeading)
        .background(Self.papier, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.primary.opacity(0.06)))
        .shadow(color: .black.opacity(0.06), radius: 6, y: 2)
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// Le papier des cartes de l'accueil (`PapierDocument`).
    static var papier: LinearGradient {
        LinearGradient(colors: [orange.opacity(0.16), Color(.secondarySystemGroupedBackground)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private var confidentialite: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "lock.shield.fill")
                .foregroundStyle(.green)
                .font(.title3)
            VStack(alignment: .leading, spacing: 4) {
                Text(tr("Euria, en Suisse"))
                    .font(.subheadline.weight(.semibold))
                Text(tr("Seule votre question part, sur le serveur d’OK-ia : Euria, l’IA d’Infomaniak hébergée en Suisse, y répond. Vos documents ne partent jamais."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: La conversation

    @ViewBuilder private func message(_ m: AideMessage) -> some View {
        if m.deLUtilisateur {
            // La question, comme le titre de la page qui suit.
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Rectangle().fill(orange).frame(width: 3).clipShape(Capsule())
                Text(m.texte)
                    .font(.system(.title3, design: .serif, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 6)
            .transition(.opacity.combined(with: .move(edge: .bottom)))
        } else {
            VStack(alignment: .leading, spacing: 12) {
                ReponseAide(texte: m.texte)
                Divider().opacity(0.5)
                HStack(spacing: 16) {
                    Label(tr("D’après la documentation de md Viewer"), systemImage: "book.closed")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        UIPasteboard.general.string = m.texte
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    .font(.footnote)
                    .accessibilityLabel(tr("Copier"))
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Self.papier, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.primary.opacity(0.06)))
            .shadow(color: .black.opacity(0.06), radius: 8, y: 3)
            .transition(.opacity.combined(with: .move(edge: .bottom)))
        }
    }

    private var attente: some View {
        HStack(spacing: 10) {
            PointsAttente(couleur: orange)
            Text(tr("L’aide cherche dans la documentation…"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .background(Self.papier, in: Capsule())
    }

    private func avis(_ texte: String) -> some View {
        Label(texte, systemImage: "exclamationmark.triangle.fill")
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .symbolRenderingMode(.multicolor)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: La saisie

    private var peutEnvoyer: Bool {
        !enCours && !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var saisie: some View {
        VStack(spacing: 8) {
            HStack(alignment: .bottom, spacing: 10) {
                TextField(tr("Votre question…"), text: $question, axis: .vertical)
                    .lineLimit(1...5)
                    .focused($champActif)
                    .onSubmit { envoyer(question) }
                    .submitLabel(.send)
                    .padding(.horizontal, 16).padding(.vertical, 11)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(champActif ? orange.opacity(0.6) : .primary.opacity(0.08)))
                Button { envoyer(question) } label: {
                    Image(systemName: "arrow.up")
                        .font(.body.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 42, height: 42)
                        .background(peutEnvoyer ? orange : Color.secondary.opacity(0.35), in: Circle())
                }
                .disabled(!peutEnvoyer)
                .accessibilityLabel(tr("Envoyer"))
            }
            HStack(spacing: 12) {
                if let restantes, restantes >= 0 {
                    Label(tr("Il vous reste %d questions aujourd’hui.", restantes), systemImage: "bubble.left.and.text.bubble.right")
                }
                Spacer()
                Link(destination: URL(string: "mailto:patrick@ok-ia.ch")!) {
                    Label(tr("Écrire à OK-ia"), systemImage: "envelope")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .labelStyle(.titleAndIcon)
        }
        .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 8)
        .frame(maxWidth: 680)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    // MARK: L'échange

    private func envoyer(_ texte: String) {
        let q = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !enCours else { return }
        withAnimation(.snappy) {
            echanges.append(AideMessage(deLUtilisateur: true, texte: q))
            enCours = true
        }
        question = ""
        erreur = nil
        let historique = echanges
        Task {
            let resultat = await ClientAide.demander(historique)
            withAnimation(.snappy) {
                enCours = false
                switch resultat {
                case .reponse(let t, let reste):
                    echanges.append(AideMessage(deLUtilisateur: false, texte: t))
                    if let reste { restantes = reste }
                case .echec(let message, let reste):
                    erreur = message
                    if let reste { restantes = reste }
                }
            }
        }
    }
}

/// La réponse de l'aide, mise en page comme un document : paragraphes aérés, listes numérotées
/// et à puces en retrait, numéros et puces en orange, titres à empattements. Le Markdown en ligne
/// (gras, italique, `code`, liens) passe par `AttributedString`.
struct ReponseAide: View {
    let texte: String

    enum Bloc: Hashable {
        case paragraphe(String)
        case titre(String)
        case element(marque: String, texte: String, niveau: Int)
    }

    static func blocs(_ md: String) -> [Bloc] {
        var blocs: [Bloc] = []
        var paragraphe: [String] = []
        func clore() {
            if !paragraphe.isEmpty { blocs.append(.paragraphe(paragraphe.joined(separator: " "))) }
            paragraphe = []
        }
        for brute in md.components(separatedBy: "\n") {
            let ligne = brute.trimmingCharacters(in: .whitespaces)
            let niveau = min(2, (brute.prefix { $0 == " " }.count) / 2)
            if ligne.isEmpty { clore(); continue }
            if let r = ligne.range(of: #"^#{1,6}\s+"#, options: .regularExpression) {
                clore(); blocs.append(.titre(String(ligne[r.upperBound...]))); continue
            }
            if let r = ligne.range(of: #"^[-*+•]\s+"#, options: .regularExpression) {
                clore(); blocs.append(.element(marque: "•", texte: String(ligne[r.upperBound...]), niveau: niveau)); continue
            }
            if let r = ligne.range(of: #"^\d{1,3}[.)]\s+"#, options: .regularExpression) {
                clore()
                let marque = ligne[..<r.upperBound].trimmingCharacters(in: .whitespaces)
                blocs.append(.element(marque: marque, texte: String(ligne[r.upperBound...]), niveau: niveau)); continue
            }
            paragraphe.append(ligne)
        }
        clore()
        return blocs
    }

    static func enLigne(_ s: String) -> AttributedString {
        var a = (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(s)
        // Le `code` en ligne : la police de code de l'app, teinté.
        for run in a.runs where run.inlinePresentationIntent?.contains(.code) == true {
            a[run.range].font = .system(.callout, design: .monospaced)
            a[run.range].foregroundColor = Color(red: 0xB4/255, green: 0x50/255, blue: 0x0F/255)
        }
        return a
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(Self.blocs(texte).enumerated()), id: \.offset) { _, bloc in
                switch bloc {
                case .paragraphe(let t):
                    Text(Self.enLigne(t))
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                case .titre(let t):
                    Text(Self.enLigne(t))
                        .font(.system(.headline, design: .serif, weight: .bold))
                        .padding(.top, 4)
                case .element(let marque, let t, let niveau):
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(marque)
                            .font(.body.weight(.semibold).monospacedDigit())
                            .foregroundStyle(AideView.orange)
                            .frame(minWidth: 18, alignment: .trailing)
                        Text(Self.enLigne(t))
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.leading, CGFloat(niveau) * 18)
                }
            }
        }
        .textSelection(.enabled)
    }
}

/// Trois points qui respirent, le temps que l'aide réponde.
private struct PointsAttente: View {
    let couleur: Color
    @State private var phase = false

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3) { i in
                Circle()
                    .fill(couleur)
                    .frame(width: 7, height: 7)
                    .opacity(phase ? 1 : 0.3)
                    .animation(.easeInOut(duration: 0.6).repeatForever().delay(Double(i) * 0.2), value: phase)
            }
        }
        .onAppear { phase = true }
        .accessibilityHidden(true)
    }
}

struct AideMessage: Identifiable, Sendable {
    let id = UUID()
    let deLUtilisateur: Bool
    let texte: String
}

/// L'appel au serveur d'OK-ia. Rien d'autre que la conversation en cours, la langue et l'appareil.
enum ClientAide {
    enum Resultat: Sendable {
        case reponse(String, Int?)
        case echec(String, Int?)
    }

    static var adresse: URL {
        #if DEBUG
        // Essais : un serveur local (`OKIA_AIDE_URL=http://127.0.0.1:8000/api/mdviewer-chat`).
        if let s = ProcessInfo.processInfo.environment["OKIA_AIDE_URL"], let u = URL(string: s) { return u }
        #endif
        return URL(string: "https://ok-ia.ch/api/mdviewer-chat")!
    }

    static var plateforme: String {
        #if targetEnvironment(macCatalyst)
        return "mac"
        #else
        if ProcessInfo.processInfo.isiOSAppOnMac { return "mac" }
        return UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        #endif
    }

    private struct Corps: Encodable {
        struct Message: Encodable { let role: String; let content: String }
        let messages: [Message]
        let langue: String
        let plateforme: String
        /// La version de l'app (« 1.7 ») : le serveur décrit ses fonctions comme disponibles. Sans
        /// elle, la base disait la 1.7 « en test » et Euria répondait que les modèles n'étaient pas
        /// encore sortis — à quelqu'un qui avait la 1.7 en main (13/12/2026).
        let version: String
        /// Les noms de l'interface tels que l'app les affiche dans sa langue (clé : le français de la
        /// base). Euria traduisait lui-même, et le coffre devenait « Safe » en allemand quand l'app
        /// dit « Ablage » (13/12/2026). Vide en français.
        let libelles: [String: String]
    }

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    /// Les noms que la documentation emploie le plus, pour que la réponse parle comme l'app.
    static let nomsInterface = [
        "Coffre", "Modèles", "Mes modèles", "Nouveau document", "Dans le coffre", "Ailleurs (Fichiers)…",
        "Enregistrer comme modèle", "Modifier", "Terminé", "Réglages", "Annoter", "Note pour l’assistant",
        "Révisions", "Historique des versions", "Statistiques", "Écrire avec Apple Intelligence…",
        "Retoucher la sélection", "Décrire l’image", "Document prompt", "Vérifier et copier…",
        "Copier le prompt", "Plus précis", "Version mini", "Fichiers du coffre", "Rechercher dans le coffre…",
        "Interroger le coffre…", "Analyse du coffre", "Importer un document…", "Envoyer à un assistant",
        "Taille des vignettes", "Aide", "Assistants (MCP)", "Télécommande d’un diaporama…",
        "Convertir en présentation", "Résumé", "Traduire", "Ouvrir un fichier", "Voir un exemple",
        "Langue de l’app", "Option Analytic", "Toutes les annotations…",
    ]

    @MainActor static var libelles: [String: String] {
        guard Localization.shared.code != "fr" else { return [:] }
        var l: [String: String] = [:]
        for nom in nomsInterface {
            let traduit = tr(nom)
            if traduit != nom { l[nom] = traduit }
        }
        return l
    }

    private struct Reponse: Decodable { let content: String? }
    private struct Refus: Decodable { let detail: String? }

    @MainActor static func demander(_ echanges: [AideMessage]) async -> Resultat {
        // Les douze derniers messages suffisent à suivre la conversation (le serveur en garde 24).
        let corps = Corps(messages: echanges.suffix(12).map {
                              Corps.Message(role: $0.deLUtilisateur ? "user" : "assistant", content: $0.texte)
                          },
                          langue: Localization.shared.code,
                          plateforme: plateforme,
                          version: version,
                          libelles: libelles)
        var requete = URLRequest(url: adresse, timeoutInterval: 60)
        requete.httpMethod = "POST"
        requete.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // Exigé par nginx sur les routes payantes (un filtre anti-abus, pas une authentification).
        requete.setValue("md-viewer-app", forHTTPHeaderField: "X-OKIA-Client")
        requete.httpBody = try? JSONEncoder().encode(corps)
        do {
            let (donnees, reponse) = try await URLSession.shared.data(for: requete)
            let http = reponse as? HTTPURLResponse
            // -1 : un réseau exempté du quota (celui d'OK-ia) ; rien à afficher.
            let reste = http?.value(forHTTPHeaderField: "X-Prompts-Restants").flatMap(Int.init)
            switch http?.statusCode ?? 0 {
            case 200:
                if let t = (try? JSONDecoder().decode(Reponse.self, from: donnees))?.content,
                   !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return .reponse(t, reste)
                }
                return .echec(tr("L’aide ne répond pas pour le moment. Réessayez dans un instant."), reste)
            case 429:
                // Le quota du jour répond en JSON (FastAPI) ; le débit de nginx (20 par minute), en
                // HTML : celui-là passe en une minute, il ne faut pas renvoyer à demain.
                if (try? JSONDecoder().decode(Refus.self, from: donnees))?.detail != nil {
                    return .echec(tr("Vous avez posé toutes vos questions du jour. Revenez demain, ou écrivez à patrick@ok-ia.ch."), 0)
                }
                return .echec(tr("L’aide ne répond pas pour le moment. Réessayez dans un instant."), nil)
            default:
                return .echec(tr("L’aide ne répond pas pour le moment. Réessayez dans un instant."), reste)
            }
        } catch let e as URLError where [.notConnectedToInternet, .networkConnectionLost,
                                         .dataNotAllowed].contains(e.code) {
            return .echec(tr("L’aide a besoin d’Internet, et cet appareil n’est pas connecté."), nil)
        } catch {
            return .echec(tr("L’aide ne répond pas pour le moment. Réessayez dans un instant."), nil)
        }
    }
}
