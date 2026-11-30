import AppIntents
import UniformTypeIdentifiers

// 1.6 — Le coffre dans Siri et Raccourcis (TACHES-1.6.md, « Dix fonctions de plus », point 10 ;
// option Analytic) : « Interroger le coffre » répond sans ouvrir l'app (Siri : « Demande à
// md Viewer… »), « Envoyer à un assistant » prépare le dossier d'un document pour Claude, ChatGPT…
// Les commandes de Siri suivent la langue du système ; les réponses, celle de l'app.

enum ErreurCoffreRaccourci: Error, CustomLocalizedStringResourceConvertible {
    case option, aucunDocument

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .option: "Cette action fait partie de l’option Analytic de md Viewer."
        case .aucunDocument: "Aucun document ouvert dans md Viewer."
        }
    }
}

/// Une question à tout le coffre : Apple Intelligence répond sur l'appareil, en citant ses
/// documents. ⛔ Le mot « Apple » est refusé dans les textes d'une action Siri (ITMS 90626, build
/// 205 iOS rejeté le 30/11/2026) : la description dit « rédigée sur cet appareil ». La réponse se dit (Siri) et se rend (Raccourcis) ; rien ne quitte l'appareil.
struct InterrogerCoffreIntent: AppIntent {
    static var title: LocalizedStringResource = "Interroger le coffre"
    static var description = IntentDescription("Pose une question à tout le coffre : la réponse est rédigée sur cet appareil, d’après vos documents, qu’elle cite.")
    static var openAppWhenRun = false

    @Parameter(title: "Question", requestValueDialog: "Que voulez-vous savoir ?")
    var question: String

    static var parameterSummary: some ParameterSummary { Summary("Demander au coffre : \(\.$question)") }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        guard AchatAnalytic.partage.acces else { throw ErreurCoffreRaccourci.option }
        // Lancée par Siri, l'app n'a peut-être pas encore lu la liste du coffre.
        if VaultStore.partage.reports.isEmpty { VaultStore.partage.refresh() }
        let moteur = InterrogerCoffre()
        await moteur.executer(question.trimmingCharacters(in: .whitespacesAndNewlines))
        switch moteur.etat {
        case .reponse:
            let texte = Self.sansMarkdown(moteur.reponse ?? "")
            let sources = moteur.sources.map { "[\($0.numero)] \($0.titre)" }.joined(separator: "\n")
            return .result(value: sources.isEmpty ? texte : texte + "\n\n" + sources,
                           dialog: IntentDialog(stringLiteral: texte))
        case .rien:
            let t = tr("Aucun document du coffre ne parle de cette question.")
            return .result(value: t, dialog: IntentDialog(stringLiteral: t))
        case .echec(let message):
            return .result(value: message, dialog: IntentDialog(stringLiteral: message))
        default:
            let t = tr("La réponse n’a pas pu être générée.")
            return .result(value: t, dialog: IntentDialog(stringLiteral: t))
        }
    }

    /// Ce que Siri lit à voix haute : sans gras, sans titres, sans les renvois [1].
    static func sansMarkdown(_ s: String) -> String {
        s.replacingOccurrences(of: #"\*\*|__|`|^#+\s*"#, with: "", options: [.regularExpression])
            .replacingOccurrences(of: #"(?m)^#+\s*"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s*\[\d+(,\s*\d+)*\]"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Le dossier d'un document pour un assistant (Claude, ChatGPT…) : comme « Envoyer à un assistant »
/// dans le lecteur. Sans document, celui qui est ouvert.
struct EnvoyerAssistantIntent: AppIntent {
    static var title: LocalizedStringResource = "Envoyer à un assistant"
    static var description = IntentDescription("Prépare un document pour un assistant comme Claude ou ChatGPT : le texte, ses entités et ses annotations, à joindre à une conversation. Sans document, celui qui est ouvert.")
    static var openAppWhenRun = true

    @Parameter(title: "Document", supportedContentTypes: [UTType("net.daringfireball.markdown"), UTType(filenameExtension: "md"), .plainText].compactMap { $0 })
    var document: IntentFile?
    @Dependency var store: DocumentStore

    static var parameterSummary: some ParameterSummary { Summary("Envoyer \(\.$document) à un assistant") }

    @MainActor func perform() async throws -> some IntentResult {
        let cible = store.cible
        if let document {
            let url: URL
            if let u = document.fileURL, FileManager.default.isReadableFile(atPath: u.path) { url = u } else {
                let dossier = FileManager.default.temporaryDirectory
                    .appendingPathComponent("Raccourcis-\(UUID().uuidString)", isDirectory: true)
                try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
                url = dossier.appendingPathComponent(document.filename.isEmpty ? "Document.md" : document.filename)
                try document.data.write(to: url)
            }
            cible.open(url: url)
        }
        guard cible.document != nil else { throw ErreurCoffreRaccourci.aucunDocument }
        cible.avecOption { cible.envoiAssistantDemande = true }
        return .result()
    }
}
