import SwiftUI

/// 1.6 — Ouvrir le coffre aux assistants par MCP (Mac, option Analytic) : l'interrupteur, l'adresse,
/// le jeton, la configuration prête à copier pour Claude Code, Claude Desktop, Codex et VS Code, et
/// ce que les assistants ont lu.
struct ServeurMCPView: View {
    @ObservedObject private var serveur = ServeurMCPCoffre.partage
    @ObservedObject private var loc = Localization.shared
    @AppStorage(ServeurMCPCoffre.cleReglage) private var ouvert = false
    @AppStorage(CoffreExplique.cleReglage) private var coffreExplique = false
    /// 1.6 : un assistant peut-il lancer l'analyse du coffre (mdviewer_run_analysis).
    @AppStorage(AnalyseCoffre.cleAutorisationAssistant) private var assistantLanceAnalyse = false
    /// 1.7 : un assistant peut ajouter un document au coffre (`mdviewer_create_document`).
    @AppStorage(OutilsMCPCoffre.cleAjoutDocuments) private var assistantAjoute = false
    /// 1.7 : un assistant peut modifier un document ou le mettre à la Corbeille.
    @AppStorage(OutilsMCPCoffre.cleModificationDocuments) private var assistantModifie = false
    @AppStorage(OutilsMCPCoffre.cleLectureSeule) private var lectureSeule = false
    @AppStorage(OutilsMCPCoffre.cleMontrerAvant) private var montrerAvant = false
    /// 1.6 : les assistants aussi par Tailscale, depuis une autre machine.
    @AppStorage(ServeurMCPCoffre.cleTailscale) private var parTailscale = false
    /// Les lignes à copier : pour ce Mac, ou pour une autre machine (l'adresse Tailscale).
    @State private var autreMachine = false
    @State private var jetonVisible = false
    /// « Connecté » se relit toutes les dix secondes.
    @State private var maintenant = Date()
    @State private var renouveler = false
    @State private var copie: String?
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    @ObservedObject private var client = ClientMac.partage

    var body: some View {
        if ModeCoffre.courant == .client {
            formClient
        } else {
            formServeur
        }
    }

    /// 1.7 — Ce Mac est client d'un Mac fournisseur : il ne lit pas son disque, son serveur n'aurait
    /// rien à montrer. L'assistant se branche directement sur le Mac fournisseur, par Tailscale
    /// (Patrick, 8/12/2026 : « Renvoyer vers l'iMac »).
    private var formClient: some View {
        Form {
            // 1.7 (Patrick, 11/12/2026) — deux modes : le Coffre, sur le Mac qui le garde ; l'Atelier,
            // sur l'appareil où l'on écrit. Un Mac client n'a que l'Atelier.
            Section {
                Toggle(tr("Ouvrir l’Atelier aux assistants"), isOn: $ouvert)
                    .onChange(of: ouvert) { _, _ in serveur.appliquerReglage() }
                if ouvert {
                    LabeledContent(tr("État")) {
                        Text(serveur.actif ? tr("En service") : (serveur.erreur ?? tr("Démarrage…")))
                            .foregroundStyle(serveur.actif ? .green : .secondary)
                    }
                }
                Toggle(tr("Montrer chaque modification avant de l’appliquer"), isOn: $montrerAvant)
                    .disabled(!ouvert)
            } header: {
                Text(tr("Atelier de ce Mac"))
            } footer: {
                Text(tr("Un assistant de ce Mac (Claude, Codex, Copilot) écrit dans le document ouvert dans l’éditeur, là où vous regardez : remplacer la sélection, réécrire un paragraphe, insérer, défaire. Le texte part ensuite au Mac qui garde le coffre, signé du nom de l’assistant. L’Atelier n’offre que l’édition : pour chercher ou lire le coffre, l’assistant se branche aussi sur le Mac qui le garde."))
            }

            if ouvert {
                Section {
                    LabeledContent(tr("Les assistants peuvent écrire")) {
                        Text(OutilsMCPCoffre.modificationAutorisee ? tr("Oui") : tr("Non"))
                            .foregroundStyle(OutilsMCPCoffre.modificationAutorisee ? .green : .secondary)
                    }
                } footer: {
                    Text(tr("C’est le Mac qui garde le coffre qui le décide : Réglages › Assistants (MCP) › « Autoriser un assistant à modifier et supprimer des documents », sur ce Mac-là. Un coffre en lecture seule n’accepte aucune écriture."))
                }

                Section {
                    ligneCopiable("Claude Code", commandeClaude, monospace: true)
                    ligneCopiable("Codex", commandeCodex, monospace: true)
                    ligneCopiable("Claude Desktop", configurationClaudeDesktop, monospace: true)
                    ligneCopiable("VS Code", configurationVSCode, monospace: true)
                } header: {
                    Text(tr("Brancher un assistant sur l’Atelier"))
                } footer: {
                    Text(tr("Copiez la ligne de votre assistant : elle porte l’adresse et le jeton de l’Atelier de ce Mac, sous le nom « md-viewer-atelier ». Claude Code et Codex : une commande à coller dans le Terminal. Claude Desktop : le contenu de son fichier de configuration. VS Code : le fichier .vscode/mcp.json du projet."))
                }
            }

            Section {
                if let lien = client.lien {
                    LabeledContent(tr("Mac fournisseur"), value: lien.nomMac)
                    // Rien à copier ici : la seule adresse proposée est celle, locale, de l'Atelier.
                }
            } header: {
                Text(tr("Le Coffre, sur l’autre Mac"))
            } footer: {
                Text(tr("Pour qu’un assistant de ce Mac lise le coffre, branchez-le directement sur le Mac fournisseur : ouvrez-y le coffre aux assistants, avec « Aussi par Tailscale », et copiez-y la ligne de votre assistant, choix « Autre machine ». Elle porte l’adresse et le jeton du Mac fournisseur."))
            }
        }
        .navigationTitle(tr("Assistants (MCP)"))
        .navigationBarTitleDisplayMode(.inline)
        .tint(orange)
    }

    private var formServeur: some View {
        Form {
            Section {
                Toggle(tr("Ouvrir le coffre aux assistants"), isOn: $ouvert)
                    .onChange(of: ouvert) { _, _ in serveur.appliquerReglage() }
                if ouvert {
                    LabeledContent(tr("État")) {
                        Text(serveur.actif ? tr("En service") : (serveur.erreur ?? tr("Démarrage…")))
                            .foregroundStyle(serveur.actif ? .green : .secondary)
                    }
                }
            } footer: {
                // 1.7 : « en lecture seule » tant qu'un assistant ne peut pas ajouter de document.
                Text((assistantAjoute || assistantModifie) && !lectureSeule
                     ? tr("Claude, Codex, Copilot, dot ou un autre assistant lisent votre coffre par MCP : chercher, lire un document, les entités ; et, comme vous l’autorisez plus bas, y écrire. Sur ce Mac seulement, avec un jeton. md Viewer n’envoie rien ; c’est l’assistant que vous branchez qui agit, tant que md Viewer est ouvert.")
                     : tr("Claude, Codex, Copilot, dot ou un autre assistant lisent votre coffre par MCP : chercher, lire un document, les entités. En lecture seule, sur ce Mac seulement, avec un jeton. md Viewer n’envoie rien ; c’est l’assistant que vous branchez qui lit, tant que md Viewer est ouvert."))
            }

            // Des dossiers exclus et des motifs masqués : avant même d'ouvrir le serveur.
            ProtectionAssistantsSection()

            if ouvert {
                Section(tr("Adresse et jeton")) {
                    ligneCopiable(tr("Adresse"), serveur.url)
                    HStack {
                        Text(tr("Jeton"))
                        Spacer()
                        Text(jetonVisible ? serveur.jeton : "mdv_••••••")
                            .font(.callout.monospaced())
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                        Button { jetonVisible.toggle() } label: {
                            Image(systemName: jetonVisible ? "eye.slash" : "eye")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(jetonVisible ? tr("Masquer le jeton") : tr("Afficher le jeton"))
                        boutonCopier(serveur.jeton)
                    }
                    Button(tr("Renouveler le jeton…"), role: .destructive) { renouveler = true }
                }

                // 1.6 (build 238) : les assistants branchés avec ce jeton, et leur version.
                ClientsDuJetonAssistants(maintenant: maintenant)

                Section {
                    Toggle(tr("Aussi par Tailscale"), isOn: $parTailscale)
                        .onChange(of: parTailscale) { _, actif in
                            if !actif { autreMachine = false }
                            serveur.appliquerReglage()
                        }
                    if parTailscale {
                        if let u = serveur.urlTailscale {
                            ligneCopiable(tr("Adresse Tailscale"), u)
                        } else {
                            Text(tr("Tailscale n’est pas connecté sur ce Mac.")).foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    Text(tr("Un assistant sur une autre de vos machines (un MacBook, un PC, un serveur) lit le coffre à travers votre réseau Tailscale, avec le même jeton. Aucune autre machine ne le joint : les connexions qui ne viennent ni de ce Mac ni de Tailscale sont fermées avant d’être lues."))
                }

                Section {
                    Toggle(tr("Autoriser un assistant à lancer l’analyse"), isOn: $assistantLanceAnalyse)
                } footer: {
                    Text(tr("Un assistant branché par MCP peut alors mettre à jour l’analyse du coffre (mdviewer_run_analysis). Il ne modifie aucun document : seul l’index de l’analyse est écrit."))
                }

                Section {
                    Toggle(tr("Autoriser un assistant à ajouter des documents"), isOn: $assistantAjoute)
                        .disabled(lectureSeule)
                } footer: {
                    Text(tr("Un assistant peut alors ajouter un nouveau document au coffre, quand vous le lui demandez (mdviewer_create_document). Il est rangé comme « Nouveau document », dans le dossier du mois. Aucun document existant n’est modifié, remplacé ni supprimé."))
                }

                Section {
                    Toggle(tr("Autoriser un assistant à modifier et supprimer des documents"), isOn: $assistantModifie)
                        .disabled(lectureSeule)
                    // 1.7 (1 sexies) — Montrer, puis appliquer.
                    Toggle(tr("Montrer chaque modification avant de l’appliquer"), isOn: $montrerAvant)
                        .disabled(lectureSeule || !assistantModifie)
                } footer: {
                    if lectureSeule {
                        Text(tr("Le coffre est en lecture seule (Réglages › Base locale du coffre) : aucun assistant n’y écrit."))
                    } else {
                        Text(tr("Un assistant peut alors modifier un document du coffre ou le mettre à la Corbeille, quand vous le lui demandez. Le texte d’avant chaque modification reste dans l’historique des versions, vos annotations restent, et un document supprimé se remet depuis la Corbeille.")
                             + (montrerAvant ? "\n\n" + tr("Dans un document ouvert dans l’éditeur, chaque modification d’un assistant s’affiche d’abord : rien ne s’écrit avant que vous l’acceptiez.") : ""))
                    }
                }

                Section {
                    if parTailscale, serveur.urlTailscale != nil {
                        Picker(tr("Brancher depuis"), selection: $autreMachine) {
                            Text(tr("Ce Mac")).tag(false)
                            Text(tr("Autre machine")).tag(true)
                        }
                        .pickerStyle(.segmented)
                    }
                    ligneCopiable("Claude Code", commandeClaude, monospace: true)
                    ligneCopiable("Codex", commandeCodex, monospace: true)
                    ligneCopiable("Claude Desktop", configurationClaudeDesktop, monospace: true)
                    ligneCopiable("VS Code", configurationVSCode, monospace: true)
                } header: {
                    Text(tr("Brancher un assistant"))
                } footer: {
                    // Une ligne JSON collée dans le Terminal n'y fait rien (Patrick, 29/11/2026) :
                    // où va chaque ligne est dit en toutes lettres.
                    Text(tr("Copiez la ligne de votre assistant : elle porte l’adresse et le jeton. ChatGPT, qui demande une adresse publique sur Internet, ne peut pas se brancher sur ce Mac.")
                         + "\n\n" + tr("Claude Code et Codex : une commande à coller dans le Terminal. Celle de Codex écrit l’adresse et le jeton dans ~/.codex/config.toml, que lisent l’app Codex et la commande codex ; ouvrez ensuite une nouvelle conversation. Claude Desktop : le contenu de son fichier de configuration (Réglages › Développeur › Modifier la configuration), Node.js installé. VS Code : le contenu du fichier .vscode/mcp.json du projet."))
                }

                if !coffreExplique {
                    Section {
                        Toggle(tr("Expliquer le coffre aux assistants"), isOn: $coffreExplique)
                            .onChange(of: coffreExplique) { _, actif in if actif { CoffreExplique.mettreAJour() } }
                    } footer: {
                        Text(tr("Ajoute aussi au coffre un fichier AGENTS.md et un index : utile quand un assistant ouvre le dossier lui-même."))
                    }
                }

                Section {
                    if serveur.journal.isEmpty {
                        Text(tr("Aucun assistant n’a encore lu le coffre.")).foregroundStyle(.secondary)
                    }
                    ForEach(serveur.journal.prefix(100)) { l in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(l.outil.replacingOccurrences(of: "mdviewer_", with: ""))
                                    .font(.callout.monospaced())
                                Spacer()
                                Text(l.date, style: .time).font(.caption).foregroundStyle(.secondary)
                            }
                            if let d = l.document, !d.isEmpty {
                                Text(d).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text(tr("Ce que les assistants ont lu"))
                        Spacer()
                        if !serveur.journal.isEmpty {
                            Button(tr("Effacer")) { serveur.viderJournal() }.font(.caption)
                        }
                    }
                } footer: {
                    Text(tr("L’outil et le document, jamais ce qui a été cherché. Le journal s’efface quand md Viewer se ferme."))
                }
            }
        }
        .navigationTitle(tr("Assistants (MCP)"))
        .navigationBarTitleDisplayMode(.inline)
        .tint(orange)
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                maintenant = Date()
            }
        }
        .alert(tr("Renouveler le jeton ?"), isPresented: $renouveler) {
            Button(tr("Renouveler"), role: .destructive) { serveur.renouvelerJeton(); jetonVisible = true }
            Button(tr("Annuler"), role: .cancel) {}
        } message: {
            Text(tr("Les assistants déjà branchés ne pourront plus lire le coffre tant qu’ils n’auront pas reçu le nouveau jeton."))
        }
    }

    /// `--scope user` : le serveur vaut dans tous les dossiers. Sans lui, Claude Code l'inscrit pour
    /// le seul dossier où la commande a été tapée (Patrick, 29/11/2026, « local config »).
    /// L'adresse des lignes à copier : celle de ce Mac, ou l'adresse Tailscale pour une autre machine.
    private var adresse: String {
        versAutreMachine ? (serveur.urlTailscale ?? serveur.url) : serveur.url
    }

    /// 1.7 : sur un Mac client, l'Atelier s'appelle « md-viewer-atelier » chez l'assistant — il vit à
    /// côté du « md-viewer » du Mac qui garde le coffre.
    private var nomServeur: String { ModeCoffre.courant == .client ? "md-viewer-atelier" : "md-viewer" }

    /// Une ligne pour un assistant d'une autre machine (par Tailscale). Jamais pour l'Atelier d'un
    /// Mac client : il n'accepte que les assistants de ce Mac (Patrick, 11/12/2026 : « dans les
    /// réglages on propose que l'adresse locale du mcp »).
    private var versAutreMachine: Bool { autreMachine && parTailscale && !OutilsMCPCoffre.atelierSeul }

    private var commandeClaude: String {
        "claude mcp add --scope user --transport http \(nomServeur) \(adresse) --header \"Authorization: Bearer \(serveur.jeton)\""
    }

    /// Le jeton écrit en en-tête dans ~/.codex/config.toml, que lisent l'app Codex et la commande
    /// `codex`. L'ancienne commande (`--bearer-token-env-var` + `export` dans ~/.zshrc) échouait au
    /// démarrage dans l'app Codex ouverte depuis le Dock, qui ne lit pas ~/.zshrc (Patrick,
    /// 10/12/2026) ; `codex mcp add` n'a pas d'option d'en-tête. `codex mcp remove` retire d'abord une
    /// entrée existante (une table TOML en double casserait la configuration) ; sans la commande
    /// `codex` (l'app seule), il échoue en silence. Le jeton (base64url) et l'adresse ne portent ni
    /// `%`, ni guillemet, ni apostrophe : ils vont tels quels dans le format de `printf`.
    private var commandeCodex: String {
        "mkdir -p ~/.codex && { codex mcp remove \(nomServeur) >/dev/null 2>&1; printf '\\n[mcp_servers.\(nomServeur)]\\nurl = \"\(adresse)\"\\nhttp_headers = { \"Authorization\" = \"Bearer \(serveur.jeton)\" }\\n' >> ~/.codex/config.toml; }"
    }

    /// Depuis une autre machine, `mcp-remote` refuse une adresse en http qui n'est pas locale sans
    /// `--allow-http` (Tailscale chiffre déjà le trajet).
    /// Claude Desktop ne lance, dans son fichier, que des serveurs locaux par commande : le pont
    /// `mcp-remote` (npm) le relie au serveur HTTP. Le jeton passe par une variable, sans espace dans
    /// les arguments.
    private var configurationClaudeDesktop: String {
        """
        {"mcpServers": {"\(nomServeur)": {"command": "npx", "args": ["-y", "mcp-remote", "\(adresse)",\(versAutreMachine ? " \"--allow-http\"," : "") "--header", "Authorization:${MDVIEWER_AUTH}"], "env": {"MDVIEWER_AUTH": "Bearer \(serveur.jeton)"}}}}
        """
    }

    /// VS Code range ses serveurs sous `servers`, pas `mcpServers`.
    private var configurationVSCode: String {
        """
        {"servers": {"\(nomServeur)": {"type": "http", "url": "\(adresse)", "headers": {"Authorization": "Bearer \(serveur.jeton)"}}}}
        """
    }

    /// Le jeton reste masqué à l'écran tant qu'on ne demande pas à le voir ; la copie le porte.
    private func ligneCopiable(_ titre: String, _ valeur: String, monospace: Bool = false) -> some View {
        let affichee = jetonVisible || serveur.jeton.isEmpty ? valeur
            : valeur.replacingOccurrences(of: serveur.jeton, with: "mdv_••••••")
        return HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 3) {
                Text(titre)
                Text(affichee)
                    .font(monospace ? .caption.monospaced() : .callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(monospace ? 3 : 1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
            Spacer()
            boutonCopier(valeur)
        }
    }

    private func boutonCopier(_ valeur: String) -> some View {
        Button {
            UIPasteboard.general.string = valeur
            copie = valeur
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { if copie == valeur { copie = nil } }
        } label: {
            Image(systemName: copie == valeur ? "checkmark" : "doc.on.doc")
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(tr("Copier"))
    }
}
