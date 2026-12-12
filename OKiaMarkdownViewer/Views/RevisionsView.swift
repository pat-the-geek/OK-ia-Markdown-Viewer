import SwiftUI

// 1.7 — Les révisions d'un document (`RevisionsDocument`) : qui a écrit, quand, quoi et où, groupées
// par jour ; le passage d'avant et celui d'après d'un assistant ; « Annuler ce changement » ;
// « Effacer les révisions » (Patrick, 10/12/2026 : « voir toutes les révisions, date, heure et qui
// les a faites »).

/// Lire et réécrire le journal d'un fichier, coordonné avec le système, hors du fil principal.
enum RevisionsFichier {
    /// Le journal du fichier, et la date du fichier.
    nonisolated static func lire(_ u: URL, racine: URL?) -> (journal: RevisionsDocument.Journal?, date: Date?) {
        acceder(u, racine: racine) {
            var lu: Data?
            var erreur: NSError?
            NSFileCoordinator().coordinate(readingItemAt: u, options: [], error: &erreur) { c in lu = try? Data(contentsOf: c) }
            let date = (try? FileManager.default.attributesOfItem(atPath: u.path))?[.modificationDate] as? Date
            return (lu.flatMap { RevisionsDocument.lire(MarkdownLoader.decode($0)) }, date)
        }
    }

    /// La date de création du fichier, pour le début du travail (les statistiques, 1.7).
    nonisolated static func creation(_ u: URL, racine: URL?) -> Date? {
        acceder(u, racine: racine) {
            (try? FileManager.default.attributesOfItem(atPath: u.path))?[.creationDate] as? Date
        }
    }

    enum Erreur: LocalizedError {
        case annulation(RevisionsDocument.RefusAnnulation)
        case ecriture(String)
        var errorDescription: String? {
            switch self {
            case .annulation(.passagesInconnus): tr("Cette révision ne garde pas ses passages : elle ne s’annule pas d’ici.")
            case .annulation(.passageIntrouvable): tr("Le passage a changé depuis : ce changement ne s’annule plus d’ici. L’historique des versions garde le texte d’avant.")
            case .annulation(.passageMultiple): tr("Le passage se trouve plusieurs fois dans le document : ce changement ne s’annule pas d’ici.")
            case .ecriture(let m): m
            }
        }
    }

    /// Le passage écrit par `r` redevient celui d'avant. Rend le nouveau texte du document (sans ses
    /// blocs). L'annulation est elle-même une révision ; le texte d'avant va dans l'historique.
    @MainActor
    static func annuler(_ r: RevisionsDocument.Revision, url u: URL) async -> Result<String, Erreur> {
        let racine = VaultStore.partage.resolveFolder()
        let client = ClientMac.idDuCache(u) != nil
        // Sur un appareil relié, le Mac inscrit lui-même la révision, au nom de cet appareil.
        let revision = client ? nil : RevisionsDocument.Nouvelle(qui: .vous, nom: SessionEdition.typeAppareil, geste: .annulation, annule: r.id)
        let resultat: Result<(String, String), Erreur> = await Task.detached(priority: .userInitiated) {
            acceder(u, racine: racine) {
                var res: Result<(String, String), Erreur> = .failure(.ecriture(tr("Le document n’a pas pu être lu.")))
                var erreur: NSError?
                NSFileCoordinator().coordinate(writingItemAt: u, options: .forReplacing, error: &erreur) { cible in
                    guard let octets = try? Data(contentsOf: cible) else { return }
                    let actuel = AnnotationsIntegrees.sans(MarkdownLoader.decode(octets))
                    switch RevisionsDocument.annuler(r, dans: actuel) {
                    case .failure(let e): res = .failure(.annulation(e))
                    case .success(let nouveau):
                        HistoriqueEdition.garder(actuel, pour: u, sorte: .avantRetour)
                        let complet = AnnotationsIntegrees.reporter(nouveau, depuis: cible, revision: revision)
                        do {
                            try complet.write(to: cible, atomically: true, encoding: .utf8)
                            res = .success((actuel, nouveau))
                        } catch { res = .failure(.ecriture(error.localizedDescription)) }
                    }
                }
                if let erreur { return .failure(.ecriture(erreur.localizedDescription)) }
                return res
            }
        }.value
        switch resultat {
        case .failure(let e): return .failure(e)
        case .success(let (avant, apres)):
            if client { ClientMac.partage.envoyerTexte(fichier: u, avant: avant, texte: apres, annule: r.id) }
            return .success(apres)
        }
    }

    /// Retire le journal du fichier ; le texte et les annotations restent.
    @MainActor
    static func effacer(url u: URL) async -> String? {
        let racine = VaultStore.partage.resolveFolder()
        return await Task.detached(priority: .userInitiated) { () -> String? in
            acceder(u, racine: racine) {
                var message: String?
                var erreur: NSError?
                NSFileCoordinator().coordinate(writingItemAt: u, options: .forReplacing, error: &erreur) { cible in
                    guard let d = try? Data(contentsOf: cible), let texte = String(data: d, encoding: .utf8) else {
                        message = tr("Le document n’a pas pu être lu."); return
                    }
                    let sans = RevisionsDocument.sans(texte)
                    guard sans != texte else { return }
                    do { try sans.write(to: cible, atomically: true, encoding: .utf8) } catch { message = error.localizedDescription }
                }
                return erreur?.localizedDescription ?? message
            }
        }.value
    }

    nonisolated private static func acceder<T>(_ u: URL, racine: URL?, _ faire: () -> T) -> T {
        let fichier = u.startAccessingSecurityScopedResource()
        let coffre = racine.flatMap { r in
            u.standardizedFileURL.path.hasPrefix(r.standardizedFileURL.path + "/") && r.startAccessingSecurityScopedResource() ? r : nil
        }
        defer {
            if fichier { u.stopAccessingSecurityScopedResource() }
            coffre?.stopAccessingSecurityScopedResource()
        }
        return faire()
    }
}

struct RevisionsView: View {
    let url: URL
    let journal: RevisionsDocument.Journal
    /// Le texte du document maintenant (sans ses blocs) et la date du fichier : un changement fait
    /// hors de md Viewer depuis la dernière révision.
    let actuel: String
    let dateFichier: Date?
    /// Un document que l'app ne peut pas écrire (pièce jointe, fichier d'une autre app, document
    /// analysé) : les révisions se lisent, sans « Annuler » ni « Effacer ».
    var lectureSeule = false
    /// Le fichier a changé (une annulation : son nouveau texte ; un effacement : nil).
    var change: (String?) -> Void

    @Environment(\.dismiss) private var fermer
    @State private var confirmerEffacer = false
    @State private var erreur: String?

    private struct Jour: Identifiable {
        let id: Date
        var revisions: [RevisionsDocument.Revision]
    }

    private var jours: [Jour] {
        let cal = Calendar.current
        var jours: [Jour] = []
        for r in journal.revisions.reversed() {
            let j = cal.startOfDay(for: r.fin)
            if jours.last?.id == j { jours[jours.count - 1].revisions.append(r) } else { jours.append(Jour(id: j, revisions: [r])) }
        }
        return jours
    }

    private var horsApp: Bool {
        guard let derniere = journal.revisions.last else { return false }
        // Une copie du Mac écrite ici, pas encore partie : le Mac l'inscrira à son arrivée.
        if let id = ClientMac.idDuCache(url), ClientMac.texteEnAttente(id) { return false }
        return derniere.empreinte != RevisionsDocument.empreinte(actuel)
    }

    /// La copie d'un document du Mac : son journal est celui du Mac.
    private var client: Bool { ClientMac.idDuCache(url) != nil }

    var body: some View {
        NavigationStack {
            List {
                if horsApp {
                    Section {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tr("Modifié hors de md Viewer"))
                                if let dateFichier {
                                    Text(RevisionsView.heure(dateFichier, jour: true)).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        } icon: { BadgeIA(famille: .externe, taille: 26) }
                    } footer: {
                        Text(tr("Le texte a changé depuis la dernière révision, dans un autre logiciel. Ce sera noté à la prochaine écriture de md Viewer."))
                    }
                }
                if journal.revisions.isEmpty {
                    Section { RevisionsView.aucune }
                }
                ForEach(jours) { jour in
                    Section(RevisionsView.jour(jour.id)) {
                        ForEach(jour.revisions) { r in
                            NavigationLink(value: r) { RevisionsView.ligne(r) }
                        }
                    }
                }
                if !client && !lectureSeule && !journal.revisions.isEmpty {
                    Section {
                        Button(role: .destructive) { confirmerEffacer = true } label: {
                            Label(tr("Effacer les révisions"), systemImage: "trash")
                        }
                    } footer: {
                        Text(tr("Les révisions sont inscrites dans le fichier lui-même, cachées : elles le suivent partout, mais ne partent ni dans un export ni dans un partage du texte. Les versions complètes restent dans l’historique des versions de l’éditeur."))
                    }
                }
            }
            .navigationTitle(tr("Révisions"))
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: RevisionsDocument.Revision.self) { r in
                DetailRevisionView(revision: r, url: url, lectureSeule: lectureSeule) { texte in
                    change(texte)
                    fermer()
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Fermer")) { fermer() } }
            }
            .confirmationDialog(tr("Effacer les révisions de ce document ?"), isPresented: $confirmerEffacer, titleVisibility: .visible) {
                Button(tr("Effacer les révisions"), role: .destructive) {
                    Task {
                        if let m = await RevisionsFichier.effacer(url: url) { erreur = m } else { change(nil); fermer() }
                    }
                }
            } message: {
                Text(tr("Le texte du document et ses annotations ne changent pas."))
            }
            .alert(tr("Révisions"), isPresented: Binding(get: { erreur != nil }, set: { if !$0 { erreur = nil } })) {
                Button("OK") { erreur = nil }
            } message: { Text(erreur ?? "") }
        }
    }

    /// 1.7 — Aucune révision encore : ce qui s'inscrira ici, et quelques-uns de ses auteurs.
    static var aucune: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                ForEach([FamilleIA.personne, .appleIntelligence, .claude, .openai, .copilot], id: \.self) {
                    BadgeIA(famille: $0, taille: 30)
                }
            }
            .accessibilityHidden(true)
            Text(tr("Aucune révision pour l’instant")).font(.headline)
            Text(tr("Chaque écriture dans md Viewer, la vôtre, celle d’Apple Intelligence ou d’un assistant, s’inscrira ici avec son auteur, et pourra être annulée à part."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }

    // MARK: Les textes

    static func ligne(_ r: RevisionsDocument.Revision) -> some View {
        HStack(alignment: .top, spacing: 10) {
            // 1.7 : chaque auteur a son badge (`BadgesIA`) : une IA, vous, un appareil relié, un autre logiciel.
            BadgeIA(famille: famille(r), taille: 24)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(qui(r)).font(.body.weight(.medium))
                    Spacer(minLength: 6)
                    Text(heures(r)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                Text(quoi(r)).font(.subheadline).foregroundStyle(.secondary)
                if let raison = r.raison {
                    Text("« " + raison + " »").font(.subheadline.italic())
                }
                // Le compte des lignes, et pour une IA sa version ou où elle a rédigé.
                if let c = compteEnCouleur(r) ?? precision(r).map(Text.init) {
                    Group {
                        if compteEnCouleur(r) != nil, let p = precision(r) { c + Text(" · " + p) } else { c }
                    }
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    static func famille(_ r: RevisionsDocument.Revision) -> FamilleIA {
        switch r.qui {
        case .assistant: FamilleIA.de(r.nom)
        case .vous: .personne
        case .appareil: .appareil
        case .externe: .externe
        }
    }

    static func icone(_ q: RevisionsDocument.Qui) -> String {
        switch q {
        case .assistant: "sparkles"
        case .vous: "person.crop.circle"
        case .appareil: "laptopcomputer.and.iphone"
        case .externe: "doc.badge.ellipsis"
        }
    }

    static func qui(_ r: RevisionsDocument.Revision) -> String {
        switch r.qui {
        case .assistant: r.nom.flatMap { $0.isEmpty ? nil : nomAssistant($0) } ?? tr("Un assistant")
        case .vous: r.nom.map { tr("Vous, sur %@", $0) } ?? tr("Vous")
        case .appareil: r.nom.map { tr("%@, appareil relié", $0) } ?? tr("Un appareil relié")
        case .externe: tr("Hors de md Viewer")
        }
    }

    /// Le nom lisible d'un assistant, sans sa version : « codex-mcp-client 0.5 » → « Codex ».
    static func nomAssistant(_ auteur: String) -> String {
        let nom = NomAssistant.separer(auteur).nom
        let famille = FamilleIA.de(auteur)
        // Un nom technique (« gemini-cli-mcp-client ») : celui de la famille.
        let p = nom.lowercased()
        if famille != .autre, famille != .local, p.contains("mcp") || p.contains("client") || p.contains("-") { return famille.nom }
        return nom
    }

    /// 1.7 : où Apple Intelligence a rédigé, ou la version de l'assistant.
    static func precision(_ r: RevisionsDocument.Revision) -> String? {
        guard r.qui == .assistant else { return nil }
        switch r.moteur {
        case "appareil": return tr("sur l’appareil")
        case "pcc": return "Private Cloud Compute"
        default: return r.nom.flatMap { NomAssistant.separer($0).version }.map { tr("version %@", $0) }
        }
    }

    static func geste(_ g: RevisionsDocument.Geste) -> String {
        switch g {
        case .retouche: tr("Passage retouché")
        case .ajout: tr("Texte ajouté")
        case .remplacement: tr("Document réécrit")
        case .ecriture: tr("Écriture")
        case .annulation: tr("Changement annulé")
        case .externe: tr("Modifié hors de md Viewer")
        }
    }

    /// « Texte ajouté dans « Calendrier », « Décisions » ».
    static func quoi(_ r: RevisionsDocument.Revision) -> String {
        // Un passage qu'un assistant a retiré (rien ne l'a remplacé).
        let g = r.qui == .assistant && r.apres?.isEmpty == true && r.geste == .retouche ? tr("Passage retiré") : geste(r.geste)
        guard let s = r.sections, !s.isEmpty else { return g }
        return tr("%@ dans %@", g, s.map { "« " + $0 + " »" }.joined(separator: ", "))
    }

    /// « +3 lignes », « −1 ligne », « +2 −1 lignes ».
    /// « +3 −1 lignes », le +3 en vert et le −1 en rouge, comme dans un diff (1.7).
    static func compteEnCouleur(_ r: RevisionsDocument.Revision) -> Text? {
        guard let a = r.ajoutees, let s = r.retirees, a + s > 0 else { return nil }
        let modele = a + s == 1 ? tr("%@ ligne", "\u{1}") : tr("%@ lignes", "\u{1}")
        let morceaux = modele.components(separatedBy: "\u{1}")
        let chiffres = ChangementsView.compte(ajoutees: a, retirees: s)
        guard morceaux.count == 2 else { return chiffres }
        return Text(morceaux[0]) + chiffres + Text(morceaux[1])
    }

    static func compte(_ r: RevisionsDocument.Revision) -> String? {
        guard let a = r.ajoutees, let s = r.retirees, a + s > 0 else { return nil }
        let parts = [a > 0 ? "+\(a)" : nil, s > 0 ? "−\(s)" : nil].compactMap { $0 }.joined(separator: " ")
        return a + s == 1 ? tr("%@ ligne", parts) : tr("%@ lignes", parts)
    }

    static func heure(_ d: Date, jour: Bool = false) -> String {
        let l = Localization.shared.locale
        return jour ? d.formatted(.dateTime.locale(l).weekday(.abbreviated).day().month(.abbreviated).hour().minute())
                    : d.formatted(.dateTime.locale(l).hour().minute())
    }

    /// « 14:02 » ou « 14:02 – 14:40 » pour une séance.
    static func heures(_ r: RevisionsDocument.Revision) -> String {
        let a = heure(r.debut), b = heure(r.fin)
        return a == b ? b : a + " – " + b
    }

    static func jour(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return tr("Aujourd’hui") }
        if cal.isDateInYesterday(d) { return tr("Hier") }
        return d.formatted(.dateTime.locale(Localization.shared.locale).weekday(.wide).day().month(.wide).year())
    }
}

/// Une révision : qui, quand, pourquoi, le passage d'avant et celui d'après.
private struct DetailRevisionView: View {
    let revision: RevisionsDocument.Revision
    let url: URL
    var lectureSeule = false
    var annule: (String) -> Void

    @State private var confirmer = false
    @State private var enCours = false
    @State private var erreur: String?

    var body: some View {
        List {
            Section {
                RevisionsView.ligne(revision)
                LabeledContent(tr("Début"), value: RevisionsView.heure(revision.debut, jour: true))
                if revision.fin != revision.debut {
                    LabeledContent(tr("Fin"), value: RevisionsView.heure(revision.fin, jour: true))
                }
            }
            if let avant = revision.avant, !avant.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Section(tr("Avant")) { passage(avant, couleur: .red, barre: true) }
            }
            if let apres = revision.apres {
                if apres.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Section { Text(tr("Passage retiré. Il n’est pas gardé dans les révisions ; l’historique des versions du Mac garde le texte d’avant.")) }
                } else {
                    Section(tr("Après")) { passage(apres, couleur: .green, barre: false) }
                }
            } else if revision.qui == .assistant {
                Section { Text(tr("Passage trop long pour être gardé dans les révisions ; l’historique des versions du Mac garde le texte d’avant.")) }
            }
            if revision.annulable && !lectureSeule {
                Section {
                    Button { confirmer = true } label: {
                        Label(tr("Annuler ce changement"), systemImage: "arrow.uturn.backward")
                    }
                    .disabled(enCours)
                } footer: {
                    Text(tr("Le passage d’après redevient celui d’avant ; le reste du document ne bouge pas."))
                }
            }
        }
        .navigationTitle(RevisionsView.geste(revision.geste))
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(tr("Annuler ce changement ?"), isPresented: $confirmer, titleVisibility: .visible) {
            Button(tr("Annuler ce changement"), role: .destructive) {
                enCours = true
                Task {
                    let r = await RevisionsFichier.annuler(revision, url: url)
                    enCours = false
                    switch r {
                    case .success(let texte): annule(texte)
                    case .failure(let e): erreur = e.localizedDescription
                    }
                }
            }
        }
        .alert(tr("Annuler ce changement"), isPresented: Binding(get: { erreur != nil }, set: { if !$0 { erreur = nil } })) {
            Button("OK") { erreur = nil }
        } message: { Text(erreur ?? "") }
    }

    private func passage(_ t: String, couleur: Color, barre: Bool) -> some View {
        PassageModifie(texte: t, retire: barre)
    }
}

/// Un passage d'avant (rouge, barré) ou d'après (vert), comme dans un diff de code : le détail d'une
/// révision, l'avant/après d'une note traitée, ce qui a changé depuis la lecture (1.7).
struct PassageModifie: View {
    let texte: String
    /// Le passage d'avant, retiré.
    var retire: Bool
    var monospace = true
    var lignes: Int? = nil

    static let vert = Color(red: 0x1F/255, green: 0x9D/255, blue: 0x55/255)
    static let rouge = Color(red: 0xD7/255, green: 0x3A/255, blue: 0x49/255)

    var body: some View {
        let couleur = retire ? Self.rouge : Self.vert
        HStack(alignment: .top, spacing: 8) {
            Text(retire ? "−" : "+")
                .font(.callout.monospaced().weight(.bold))
                .foregroundStyle(couleur)
                .accessibilityHidden(true)
            Text(texte.trimmingCharacters(in: .newlines))
                .font(monospace ? .callout.monospaced() : .callout)
                .strikethrough(retire, color: couleur.opacity(0.6))
                .foregroundStyle(retire ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                .lineLimit(lignes)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        }
        .padding(8)
        .background(couleur.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
        .overlay(alignment: .leading) {
            UnevenRoundedRectangle(topLeadingRadius: 8, bottomLeadingRadius: 8).fill(couleur).frame(width: 3)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel((retire ? tr("Avant") : tr("Après")) + " : " + texte)
    }
}
