import AppIntents
import Foundation

/// 1.7 — Noter une pensée par Siri ou Raccourcis, sans ouvrir l'app (Patrick, 15/12/2026 : « On
/// pourra écrire une note avec Siri »). Le texte dit ou tapé, sur le papier de la dernière couleur ;
/// sur un appareil relié, elle part au Mac, ou attend le réseau.
struct NoterPenseeIntent: AppIntent {
    static var title: LocalizedStringResource = "Noter une pensée"
    static var description = IntentDescription("Note une pensée dans le coffre de md Viewer, sans ouvrir l’app : le texte dit ou tapé, sur le papier de la dernière couleur choisie.")
    static var openAppWhenRun = false

    @Parameter(title: "Pensée", inputOptions: String.IntentInputOptions(multiline: true),
               requestValueDialog: "Quelle pensée faut-il noter ?")
    var texte: String

    static var parameterSummary: some ParameterSummary { Summary("Noter la pensée : \(\.$texte)") }

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let t = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else {
            return .result(dialog: IntentDialog(stringLiteral: tr("Rien à noter.")))
        }
        let store = PenseesStore.partage
        store.erreur = nil
        await store.enregistrer(nil, texte: t, couleur: store.derniereCouleur)
        if let e = store.erreur {
            store.erreur = nil
            return .result(dialog: IntentDialog(stringLiteral: e))
        }
        if ModeCoffre.courant == .client, !PenseesStore.enAttente().isEmpty {
            return .result(dialog: IntentDialog(stringLiteral: tr("Pensée notée ; elle partira au Mac dès qu’il répondra.")))
        }
        return .result(dialog: IntentDialog(stringLiteral: tr("Pensée notée.")))
    }
}
