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

/// 1.7 — « Prépare un modèle dans md Viewer », puis « une fiche client » (Patrick, 13/12/2026) :
/// Apple Intelligence bâtit le modèle (`ModeleIA`) et le range dans le dossier « Modèles » du coffre
/// — ou de celui du Mac, pour un appareil qui en est le client —, d'où il se propose dans « Nouveau
/// document » › « Mes modèles ».
/// Private Cloud Compute : demandé par Patrick pour Siri (« depuis Siri avec pcc ») ; seule la
/// demande part, aucun document. Réglable dans Raccourcis ; sans lui, ou s'il ne répond pas, la
/// rédaction se fait sur l'appareil.
struct PreparerModeleIntent: AppIntent {
    static var title: LocalizedStringResource = "Préparer un modèle"
    static var description = IntentDescription("Prépare le modèle d’un document — une fiche client, le compte rendu d’une visite… — avec ses champs et ses sections, et le range dans le dossier Modèles du coffre : il se propose ensuite dans « Nouveau document ». Rédigé par Private Cloud Compute s’il est proposé, sinon sur cet appareil.")
    static var openAppWhenRun = true

    @Parameter(title: "Modèle", requestValueDialog: "Un modèle pour quoi ?")
    var demande: String
    @Parameter(title: "Private Cloud Compute", default: true)
    var pcc: Bool
    @Dependency var store: DocumentStore

    static var parameterSummary: some ParameterSummary {
        Summary("Préparer un modèle : \(\.$demande)") { \.$pcc }
    }

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        guard await AchatAnalytic.partage.accesSur() else { throw ErreurCoffreRaccourci.option }
        let cible = store.cible
        let dit = await Self.preparer(demande, pcc: pcc) { cible.open(url: $0) }
        return .result(dialog: IntentDialog(stringLiteral: dit))
    }

    /// Prépare le modèle, le range, et rend ce que Siri dit. `ouvrir` : le modèle rangé dans ce coffre-ci.
    /// Aussi appelé par le harnais OKIA_PREPARER_MODELE (Debug), le simulateur n'ayant pas Siri.
    @MainActor static func preparer(_ demande: String, pcc: Bool, ouvrir: (URL) -> Void) async -> String {
        let client = ModeCoffre.courant == .client
        guard client || RangementDocuments.racineCoffre() != nil else {
            return tr("Choisissez d’abord un coffre dans md Viewer, puis recommencez.")
        }
        let r: ModeleIA.Resultat
        do {
            r = try await ModeleIA.preparer(demande, pcc: pcc)
        } catch {
            return error.localizedDescription
        }
        let dossier = tr("Modèles")
        let nom: String
        if client {
            do { nom = try await ClientMac.partage.enregistrerCommeModele(texte: r.markdown, nom: r.nom) } catch {
                return tr("Le Mac n’a pas pu enregistrer le modèle : %@", error.localizedDescription)
            }
        } else {
            let texte = r.markdown, base = r.nom
            let e = await Task.detached(priority: .userInitiated) { () -> Result<URL, Error> in
                Result { try EditionDocument.enregistrerCommeModele(texte: texte, nom: base, dossierModeles: dossier) }
            }.value
            switch e {
            case .failure(let err): return err.localizedDescription
            case .success(let u):
                nom = u.deletingPathExtension().lastPathComponent
                VaultStore.partage.refresh()
                ouvrir(u)
            }
        }
        let fait = tr("« %@ » est dans le dossier %@ du coffre. Il se propose dans « Nouveau document », sous « Mes modèles ».", nom, dossier)
        let note = r.parPCC ? tr("Rédigé par Private Cloud Compute : relisez-le.")
            : r.replie ? tr("Private Cloud Compute n’a pas répondu : rédigé sur l’appareil. Relisez-le.")
            : tr("Rédigé sur l’appareil : relisez-le.")
        return fait + " " + note
    }
}
