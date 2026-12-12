import AppIntents
import Foundation

// 1.7 — insérer par Siri dans le document ouvert dans l'éditeur : « Insère dans md Viewer », puis
// « la bio de Napoléon », « un tableau de 3 lignes et 4 colonnes », « un diagramme mermaid qui
// représente un magic quadrant ». Le moteur est celui du bouton « Écrire avec Apple Intelligence »
// de l'éditeur (`InsertionIA`).
//
// ⛔ Le mot « Apple » est refusé dans les textes d'une action Siri (ITMS 90626, build 205 rejeté le
// 30/11/2026) : la description nomme Private Cloud Compute sans la marque.
// Private Cloud Compute (1.7) : seulement si l'option est activée pour le document ouvert.

/// L'éditeur ouvert, que Siri peut atteindre. Posé à l'ouverture de l'éditeur, ôté à sa fermeture.
@MainActor
enum EditeurActif {
    static weak var controleur: ControleurTexte?
    /// 1.7 : sa séance, pour noter l'écriture au nom d'Apple Intelligence dans les révisions.
    static weak var session: SessionEdition?
    /// Le nom du document ouvert.
    static var nom = ""
    /// Son fichier, pour l'option Private Cloud Compute du document (`OptionPCC`).
    static var url: URL?

    /// Le titre du document et le passage du curseur, pour le modèle.
    static func contexte() -> String {
        let passage = controleur?.passageDuCurseur() ?? ""
        return nom.isEmpty ? passage : "\(nom)\n\n\(passage)"
    }
}

struct InsererDansDocumentIntent: AppIntent {
    static var title: LocalizedStringResource = "Insérer dans le document"
    static var description = IntentDescription("Rédige ce que vous demandez — un texte, un tableau, un diagramme — et l’insère au curseur du document ouvert dans l’éditeur. Sur cet appareil, ou par Private Cloud Compute si l’option est activée pour ce document.")
    /// L'éditeur est dans l'app : elle passe au premier plan.
    static var openAppWhenRun = true

    @Parameter(title: "Demande", requestValueDialog: "Que faut-il insérer ?")
    var demande: String

    static var parameterSummary: some ParameterSummary { Summary("Insérer : \(\.$demande)") }

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        // 1.7 : l'écriture par l'IA fait partie de l'option Analytic (Patrick, 8/12/2026).
        guard await AchatAnalytic.partage.accesSur() else { throw ErreurCoffreRaccourci.option }
        guard let editeur = EditeurActif.controleur, editeur.vue != nil else {
            return .result(dialog: IntentDialog(stringLiteral: tr("Ouvrez d’abord un document dans l’éditeur de md Viewer (« Modifier »), puis recommencez.")))
        }
        do {
            let r = try await InsertionIA.generer(demande, contexte: EditeurActif.contexte(),
                                                  pcc: OptionPCC.active(pour: EditeurActif.url))
            // L'éditeur a pu se fermer pendant la rédaction.
            guard EditeurActif.controleur === editeur, editeur.vue != nil else {
                return .result(dialog: IntentDialog(stringLiteral: tr("L’éditeur a été fermé : rien n’a été inséré.")))
            }
            if let session = EditeurActif.session {
                await session.ecritureIA(pcc: r.parPCC, geste: .ajout) { editeur.insererMarkdown(r.markdown) }
            } else {
                editeur.insererMarkdown(r.markdown)
            }
            let note = r.parPCC ? tr("Relisez-le : le modèle peut se tromper sur les faits.")
                : r.replie ? tr("Private Cloud Compute n’a pas répondu : rédigé sur l’appareil. Relisez-le.")
                : tr("Relisez-le : le modèle de l’appareil peut se tromper sur les faits.")
            return .result(dialog: IntentDialog(stringLiteral: r.resume + " " + note))
        } catch {
            return .result(dialog: IntentDialog(stringLiteral: error.localizedDescription))
        }
    }
}
