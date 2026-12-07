import SwiftUI
import UIKit

// 1.7 — L'éditeur de documents (TACHES-1.7.md, point 1). Le modèle est dans `EditionDocument.swift`.
//
// Le texte Markdown, coloré, dans une vue TextKit 2 ; à côté, l'aperçu rendu par `render.js`,
// rafraîchi pendant la frappe et qui suit le curseur (le titre de la section où il se trouve).
// Côte à côte sur iPad, Mac et Duo déplié ; sur iPhone et Duo plié, une bascule « Texte / Aperçu ».

struct EditeurDocumentView: View {
    /// Appelé à la fermeture avec le document tel qu'il est enregistré.
    var onFin: (MarkdownDocument) -> Void

    @StateObject private var session: SessionEdition
    @StateObject private var texte = ControleurTexte()
    @StateObject private var web = ReaderWebController()
    @State private var mode: Mode = .texte
    @State private var proprietes = false
    /// Le choix du conflit, ouvert à sa détection ; « Plus tard » le referme, l'icône le rouvre.
    @State private var alerteConflit = false
    @State private var diagrammeTouche: TappedDiagram?
    @State private var imageTouchee: TappedImage?
    @State private var largeur: CGFloat = 0
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("okia.readerTheme") private var readerTheme = ReaderTheme.okia.rawValue
    @AppStorage("okia.fontScale") private var fontScale: Double = 1.0

    private let document: MarkdownDocument

    enum Mode: String, CaseIterable, Identifiable {
        case texte, apercu
        var id: String { rawValue }
        var libelle: String { self == .texte ? tr("Texte") : tr("Aperçu") }
        var symbole: String { self == .texte ? "character.cursor.ibeam" : "eye" }
    }

    init(document: MarkdownDocument, onFin: @escaping (MarkdownDocument) -> Void) {
        self.document = document
        self.onFin = onFin
        _session = StateObject(wrappedValue: SessionEdition(document: document))
    }

    /// Assez de place pour le texte et l'aperçu côte à côte : iPad, Mac, iPhone en paysage, et le
    /// Duo déplié (669 points) — la séparation tombe au milieu, sur la charnière.
    private var coteACote: Bool { largeur >= 600 }

    var body: some View {
        NavigationStack {
            GeometryReader { g in
                Group {
                    if coteACote {
                        HStack(spacing: 0) {
                            editeur.frame(width: g.size.width / 2)
                            Divider()
                            apercu
                        }
                    } else {
                        ZStack {
                            editeur.opacity(mode == .texte ? 1 : 0)
                                .allowsHitTesting(mode == .texte)
                            apercu.opacity(mode == .apercu ? 1 : 0)
                                .allowsHitTesting(mode == .apercu)
                        }
                    }
                }
                .onAppear { largeur = g.size.width }
                .onChange(of: g.size.width) { _, l in largeur = l }
            }
            .navigationTitle(session.nom)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { barre }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if coteACote || mode == .texte { barreFormat }
            }
        }
        .onAppear {
            web.setTheme(readerTheme)
            web.setFontScale(fontScale)
            texte.apercu = web
            texte.apercuVisible = coteACote || mode == .apercu
        }
        .onChange(of: coteACote) { _, c in texte.apercuVisible = c || mode == .apercu }
        // Le sommaire de l'aperçu arrive après son rendu : le curseur posé avant y est suivi alors.
        .onReceive(web.$toc) { _ in DispatchQueue.main.async { texte.suivre() } }
        .onChange(of: mode) { _, m in
            texte.apercuVisible = coteACote || m == .apercu
            if m == .apercu { texte.vue?.resignFirstResponder(); texte.suivre() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { Task { await session.enregistrer() } }
        }
        .onChange(of: session.etat) { _, e in if e == .conflit { alerteConflit = true } }
        .alert(tr("Ce document a changé ailleurs"), isPresented: $alerteConflit) {
            Button(tr("Garder les deux")) { Task { await session.garderLesDeux() } }
            Button(tr("Garder la mienne")) { Task { await session.garderLaMienne() } }
            Button(tr("Prendre l’autre"), role: .destructive) { session.prendreLAutre() }
            Button(tr("Plus tard"), role: .cancel) {}
        } message: {
            Text(tr("Le fichier a été modifié par un autre appareil ou une autre app pendant que vous l’écriviez. « Garder les deux » enregistre votre version dans une copie à côté, puis ouvre l’autre."))
        }
        .sheet(isPresented: $proprietes) {
            ProprietesView(entete: $session.entete)
        }
        .interactiveDismissDisabled()
    }

    // MARK: Les deux parties

    private var editeur: some View {
        EditeurTexte(session: session, controleur: texte)
            .background(Color(uiColor: .systemBackground))
    }

    private var apercu: some View {
        MarkdownWebView(document: session.apercu,
                        tapped: $diagrammeTouche,
                        tappedImage: $imageTouchee,
                        onTitle: { _ in },
                        webController: web,
                        onExternalLink: { _ in })
            .background(Color(uiColor: .secondarySystemBackground))
            .onReceive(session.$apercu) { _ in
                // Le nouveau rendu repart de la même place.
                let controleur = web
                let position = controleur.webView?.scrollView.contentOffset
                controleur.onRendered = { [weak controleur] in
                    guard let position, let vue = controleur?.webView else { return }
                    vue.scrollView.setContentOffset(position, animated: false)
                }
            }
    }

    // MARK: La barre

    @ToolbarContentBuilder private var barre: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button(tr("Terminé")) { terminer() }
                .keyboardShortcut(.escape, modifiers: [])
        }
        if !coteACote {
            ToolbarItem(placement: .principal) {
                Picker(tr("Affichage"), selection: $mode) {
                    // Des icônes : la barre de l'iPhone coupait les mots (« Te… », « Ap… »).
                    ForEach(Mode.allCases) { m in
                        Image(systemName: m.symbole).accessibilityLabel(m.libelle).tag(m)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 104)
            }
        }
        ToolbarItem(placement: .topBarLeading) { etatEnregistrement }
        ToolbarItemGroup(placement: .primaryAction) {
            Button { texte.vue?.undoManager?.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                .accessibilityLabel(tr("Annuler"))
            Button { texte.vue?.undoManager?.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                .accessibilityLabel(tr("Rétablir"))
            Menu {
                Button { proprietes = true } label: { Label(tr("Propriétés…"), systemImage: "list.bullet.rectangle") }
                Button { Task { await session.enregistrer() } } label: {
                    Label(tr("Enregistrer maintenant"), systemImage: "square.and.arrow.down")
                }
                .keyboardShortcut("s", modifiers: .command)
                Divider()
                Button { texte.inserer(.diagramme) } label: {
                    Label(tr("Insérer un diagramme Mermaid"), systemImage: "flowchart")
                }
                Button { texte.inserer(.carte) } label: {
                    Label(tr("Insérer une carte"), systemImage: "map")
                }
            } label: {
                Image(systemName: "ellipsis")
            }
            .accessibilityLabel(tr("Plus"))
        }
    }

    /// Enregistré, modifié, en cours, ou l'erreur — un toucher réessaie.
    @ViewBuilder private var etatEnregistrement: some View {
        switch session.etat {
        case .aJour:
            Label(tr("Enregistré"), systemImage: "checkmark.circle")
                .labelStyle(.iconOnly).foregroundStyle(.secondary)
                .accessibilityLabel(tr("Enregistré"))
        case .modifie:
            Label(tr("Modifié"), systemImage: "pencil.circle")
                .labelStyle(.iconOnly).foregroundStyle(.secondary)
                .accessibilityLabel(tr("Modifié"))
        case .conflit:
            Button { alerteConflit = true } label: {
                Label(tr("Ce document a changé ailleurs"), systemImage: "exclamationmark.triangle.fill")
                    .labelStyle(.iconOnly).foregroundStyle(.orange)
            }
            .accessibilityLabel(tr("Ce document a changé ailleurs"))
        case .enregistrement:
            ProgressView().controlSize(.small)
        case .erreur(let message):
            Button { Task { await session.enregistrer() } } label: {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .labelStyle(.iconOnly).foregroundStyle(.red)
            }
            .accessibilityLabel(tr("Non enregistré : %@", message))
        }
    }

    /// Les gestes du Markdown, sous le texte — au-dessus du clavier quand il est là.
    private var barreFormat: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                Menu {
                    ForEach(1...4, id: \.self) { n in
                        Button(tr("Titre %d", n)) { texte.appliquer(.titre(n)) }
                    }
                } label: {
                    Image(systemName: "number").frame(width: 36, height: 32)
                }
                .accessibilityLabel(tr("Titre"))
                bouton(.gras, "bold", tr("Gras"), raccourci: "b")
                bouton(.italique, "italic", tr("Italique"), raccourci: "i")
                bouton(.barre, "strikethrough", tr("Barré"))
                bouton(.code, "chevron.left.forwardslash.chevron.right", tr("Code"))
                Divider().frame(height: 22)
                bouton(.liste, "list.bullet", tr("Liste"))
                bouton(.listeNumerotee, "list.number", tr("Liste numérotée"))
                bouton(.tache, "checklist", tr("Liste de tâches"))
                bouton(.citation, "text.quote", tr("Citation"))
                Divider().frame(height: 22)
                bouton(.lien, "link", tr("Lien"), raccourci: "k")
                bouton(.tableau, "tablecells", tr("Tableau"))
                bouton(.blocCode, "curlybraces", tr("Bloc de code"))
                bouton(.separateur, "minus", tr("Séparateur"))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    private func bouton(_ f: ControleurTexte.Format, _ symbole: String, _ libelle: String,
                        raccourci: KeyEquivalent? = nil) -> some View {
        let b = Button { texte.appliquer(f) } label: {
            Image(systemName: symbole).frame(width: 36, height: 32)
        }
        .accessibilityLabel(libelle)
        .help(libelle)
        return Group {
            if let raccourci { b.keyboardShortcut(raccourci, modifiers: .command) } else { b }
        }
    }

    private func terminer() {
        Task {
            await session.enregistrer()
            guard session.etat != .conflit else { alerteConflit = true; return }
            var d = MarkdownDocument(filename: session.nom, text: session.complet, sourceURL: session.url)
            d.integrees = document.integrees
            onFin(d)
        }
    }
}

// MARK: - Les propriétés (l'en-tête YAML)

/// L'en-tête YAML, à part du texte : il ne se casse pas d'une frappe au milieu du document.
private struct ProprietesView: View {
    @Binding var entete: String?
    @State private var lignes = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $lignes)
                        .font(.body.monospaced())
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .frame(minHeight: 180)
                } footer: {
                    Text(tr("Une propriété par ligne, « nom: valeur » — par exemple « titre: … » ou « date: 2026-12-08 ». Les assistants et l’analyse du coffre les lisent."))
                }
            }
            .navigationTitle(tr("Propriétés"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Annuler")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("OK")) { appliquer(); dismiss() }
                }
            }
        }
        .onAppear { lignes = Self.interieur(entete) }
    }

    /// Les lignes entre les deux `---`.
    private static func interieur(_ entete: String?) -> String {
        guard let entete else { return "" }
        var l = entete.components(separatedBy: "\n")
        if l.last == "" { l.removeLast() }
        guard l.count >= 2 else { return "" }
        return l.dropFirst().dropLast().joined(separator: "\n")
    }

    private func appliquer() {
        let t = lignes.trimmingCharacters(in: .whitespacesAndNewlines)
        let nouveau: String? = t.isEmpty ? nil : "---\n" + t + "\n---\n"
        // Un en-tête ajouté là où il n'y en avait pas : une ligne vide avant le texte.
        if entete == nil, let nouveau { entete = nouveau + "\n" } else if nouveau != entete { entete = nouveau }
    }
}

// MARK: - Le texte

/// Tient la vue de texte : les gestes de la barre, le titre de la section du curseur.
@MainActor
final class ControleurTexte: ObservableObject {
    weak var vue: UITextView?
    /// Le texte de la vue a changé par un geste de la barre.
    var surChangement: (() -> Void)?
    /// L'aperçu, qui suit la section du curseur quand il est en vue. Tenu ici, et non par un rappel
    /// de la vue SwiftUI : un rappel posé dans `onAppear` lisait une autre copie du contrôleur, au
    /// sommaire vide.
    weak var apercu: ReaderWebController?
    var apercuVisible = false
    private(set) var titreCourant: String?

    enum Format: Equatable {
        case titre(Int), gras, italique, barre, code
        case liste, listeNumerotee, tache, citation
        case lien, tableau, blocCode, separateur
    }

    enum Bloc { case diagramme, carte }

    // MARK: Les gestes

    func appliquer(_ f: Format) {
        guard let tv = vue else { return }
        switch f {
        case .gras: entourer(tv, "**")
        case .italique: entourer(tv, "*")
        case .barre: entourer(tv, "~~")
        case .code: entourer(tv, "`")
        case .titre(let n): prefixer(tv, titre: n)
        case .liste: prefixer(tv, marque: "- ")
        case .listeNumerotee: prefixer(tv, marque: "1. ")
        case .tache: prefixer(tv, marque: "- [ ] ")
        case .citation: prefixer(tv, marque: "> ")
        case .lien: lien(tv)
        case .tableau:
            insererBloc(tv, "| \(tr("Colonne")) 1 | \(tr("Colonne")) 2 |\n| --- | --- |\n|  |  |")
        case .blocCode: insererBloc(tv, "```\n\n```", curseur: 4)
        case .separateur: insererBloc(tv, "---")
        }
    }

    func inserer(_ b: Bloc) {
        guard let tv = vue else { return }
        switch b {
        case .diagramme:
            insererBloc(tv, "```mermaid\nflowchart LR\n  A[\(tr("Début"))] --> B[\(tr("Fin"))]\n```")
        case .carte:
            insererBloc(tv, "```leaflet\nid: carte\nlat: 46.8065\nlong: 7.1620\ndefaultZoom: 13\nmarker: default, 46.8065, 7.1620, Fribourg\n```")
        }
    }

    /// Remplace `range` par `texte` comme une frappe : annulable, et la session le sait.
    private func remplacer(_ tv: UITextView, _ range: NSRange, par texte: String, selection: NSRange) {
        guard let debut = tv.position(from: tv.beginningOfDocument, offset: range.location),
              let fin = tv.position(from: debut, offset: range.length),
              let plage = tv.textRange(from: debut, to: fin) else { return }
        tv.replace(plage, withText: texte)
        tv.selectedRange = selection
        surChangement?()
    }

    /// `**sélection**` ; sans sélection, les marques et le curseur entre elles ; déjà entourée, on
    /// les retire.
    private func entourer(_ tv: UITextView, _ m: String) {
        let ns = tv.text as NSString
        let r = tv.selectedRange
        let n = (m as NSString).length
        if r.location >= n, r.location + r.length + n <= ns.length,
           ns.substring(with: NSRange(location: r.location - n, length: n)) == m,
           ns.substring(with: NSRange(location: r.location + r.length, length: n)) == m {
            let dedans = ns.substring(with: r)
            remplacer(tv, NSRange(location: r.location - n, length: r.length + 2 * n), par: dedans,
                      selection: NSRange(location: r.location - n, length: r.length))
            return
        }
        let dedans = ns.substring(with: r)
        remplacer(tv, r, par: m + dedans + m, selection: NSRange(location: r.location + n, length: r.length))
    }

    /// Pose (ou retire) une marque au début de chaque ligne sélectionnée.
    private func prefixer(_ tv: UITextView, marque: String? = nil, titre: Int? = nil) {
        let ns = tv.text as NSString
        let plage = ns.lineRange(for: tv.selectedRange)
        var bloc = ns.substring(with: plage)
        let finLigne = bloc.hasSuffix("\n")
        if finLigne { bloc.removeLast() }
        var lignes = bloc.components(separatedBy: "\n")
        if let titre {
            let voulu = String(repeating: "#", count: titre) + " "
            lignes = lignes.map { l in
                let sans = l.replacingOccurrences(of: #"^#{1,6}\s+"#, with: "", options: .regularExpression)
                return l.hasPrefix(voulu) ? sans : voulu + sans
            }
        } else if let marque {
            let motif = marque == "1. " ? #"^\s*\d+[.)]\s+"# : "^" + NSRegularExpression.escapedPattern(for: marque)
            let toutes = lignes.allSatisfy { $0.isEmpty || $0.range(of: motif, options: .regularExpression) != nil }
            var n = 0
            lignes = lignes.map { l in
                if toutes { return l.replacingOccurrences(of: motif, with: "", options: .regularExpression) }
                if l.isEmpty && lignes.count > 1 { return l }
                n += 1
                return (marque == "1. " ? "\(n). " : marque) + l
            }
        }
        let nouveau = lignes.joined(separator: "\n") + (finLigne ? "\n" : "")
        let longueur = (nouveau as NSString).length - (finLigne ? 1 : 0)
        let selection = tv.selectedRange.length == 0
            ? NSRange(location: plage.location + longueur, length: 0)
            : NSRange(location: plage.location, length: longueur)
        remplacer(tv, plage, par: nouveau, selection: selection)
    }

    /// `[sélection](https://)`, l'adresse sélectionnée pour la taper.
    private func lien(_ tv: UITextView) {
        let ns = tv.text as NSString
        let r = tv.selectedRange
        let mots = ns.substring(with: r)
        let adresse = "https://"
        if mots.hasPrefix("http://") || mots.hasPrefix("https://") {
            remplacer(tv, r, par: "[](\(mots))", selection: NSRange(location: r.location + 1, length: 0))
        } else {
            let t = "[\(mots)](\(adresse))"
            let debutAdresse = r.location + 1 + (mots as NSString).length + 2
            remplacer(tv, r, par: t, selection: NSRange(location: debutAdresse, length: (adresse as NSString).length))
        }
    }

    /// Un bloc sur ses propres lignes, entouré de lignes vides.
    private func insererBloc(_ tv: UITextView, _ bloc: String, curseur: Int? = nil) {
        let ns = tv.text as NSString
        let r = tv.selectedRange
        var avant = ""
        if r.location > 0 {
            let precedent = r.location >= 2 ? ns.substring(with: NSRange(location: r.location - 2, length: 2)) : ns.substring(to: r.location)
            avant = precedent.hasSuffix("\n\n") || precedent == "\n" && r.location == 1 ? "" : (precedent.hasSuffix("\n") ? "\n" : "\n\n")
        }
        let apres = "\n\n"
        let texte = avant + bloc + apres
        let position = r.location + (avant as NSString).length + (curseur ?? (bloc as NSString).length)
        remplacer(tv, r, par: texte, selection: NSRange(location: position, length: 0))
    }

    // MARK: La section du curseur

    func curseurBouge() {
        guard let tv = vue else { return }
        let t = Self.titre(avant: tv.selectedRange.location, dans: tv.text as NSString)

        guard t != titreCourant else { return }
        titreCourant = t
        suivre()
    }

    /// L'aperçu montre la section du curseur : son titre, retrouvé dans le sommaire rendu.
    func suivre() {
        guard apercuVisible, let titre = titreCourant, let web = apercu else { return }
        let cherche = Self.normaliser(titre)
        guard !cherche.isEmpty,
              let item = web.toc.first(where: { Self.normaliser($0.text) == cherche }) else { return }
        web.scrollToHeading(item.id)
    }

    /// Le dernier titre `#` avant `position`.
    static func titre(avant position: Int, dans ns: NSString) -> String? {
        var fin = min(position, ns.length)
        while fin > 0 {
            let r = ns.range(of: "\n#", options: .backwards, range: NSRange(location: 0, length: fin))
            let debut: Int
            if r.location == NSNotFound {
                guard ns.length > 0, ns.character(at: 0) == 35 /* # */ else { return nil }
                debut = 0
            } else {
                debut = r.location + 1
            }
            let ligne = ns.substring(with: ns.lineRange(for: NSRange(location: debut, length: 0)))
            if let m = ligne.range(of: #"^#{1,6}\s+"#, options: .regularExpression) {
                return String(ligne[m.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if debut == 0 { return nil }
            fin = debut - 1
        }
        return nil
    }

    /// Un titre comparable à celui du sommaire rendu : sans Markdown, sans les # de fin, en minuscules.
    static func normaliser(_ t: String) -> String {
        var s = t.replacingOccurrences(of: #"\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
        s = s.replacingOccurrences(of: #"[*_`~]"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\s+#+\s*$"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

/// La vue TextKit 2 du texte Markdown, colorée.
struct EditeurTexte: UIViewRepresentable {
    @ObservedObject var session: SessionEdition
    var controleur: ControleurTexte

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView(usingTextLayoutManager: true)
        tv.delegate = context.coordinator
        tv.backgroundColor = .clear
        tv.font = Surligneur.police
        tv.textColor = .label
        tv.allowsEditingTextAttributes = false
        // Le Markdown se tape tel quel : pas de « — » à la place de « --- », pas de guillemets
        // retournés dans un bloc de code.
        tv.smartDashesType = .no
        tv.smartQuotesType = .no
        tv.smartInsertDeleteType = .no
        tv.autocapitalizationType = .sentences
        tv.keyboardDismissMode = .interactive
        tv.alwaysBounceVertical = true
        tv.textContainerInset = UIEdgeInsets(top: 18, left: 14, bottom: 80, right: 14)
        tv.text = session.corps
        Surligneur.colorer(tv.textStorage, dans: NSRange(location: 0, length: tv.textStorage.length))
        tv.typingAttributes = Surligneur.base
        controleur.vue = tv
        controleur.surChangement = { [weak tv, weak coordinator = context.coordinator] in
            guard let tv else { return }
            coordinator?.apresChangement(tv)
        }
        context.coordinator.revision = session.revision
        // Le curseur en tête, le haut du document en vue. Le clavier ne vient de lui-même que pour un
        // document presque vide (« Nouveau document ») : ailleurs, on relit avant d'écrire.
        tv.selectedRange = NSRange(location: 0, length: 0)
        DispatchQueue.main.async {
            tv.setContentOffset(CGPoint(x: 0, y: -tv.adjustedContentInset.top), animated: false)
            if (tv.text as NSString).length < 400 {
                tv.selectedRange = NSRange(location: (tv.text as NSString).length, length: 0)
                tv.becomeFirstResponder()
            }
        }
        return tv
    }

    func updateUIView(_ tv: UITextView, context: Context) {
        // Le texte vient d'ailleurs (« Prendre l'autre ») : on le relit.
        if context.coordinator.revision != session.revision {
            context.coordinator.revision = session.revision
            tv.text = session.corps
            Surligneur.colorer(tv.textStorage, dans: NSRange(location: 0, length: tv.textStorage.length))
            tv.typingAttributes = Surligneur.base
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        let parent: EditeurTexte
        var revision = 0
        /// Ce que la dernière frappe a touché, pour ne recolorer que ses paragraphes.
        private var touche: NSRange?
        private var minuterieCurseur: DispatchWorkItem?

        init(_ parent: EditeurTexte) { self.parent = parent }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            touche = NSRange(location: range.location, length: (text as NSString).length)
            return true
        }

        func textViewDidChange(_ textView: UITextView) { apresChangement(textView) }

        func apresChangement(_ tv: UITextView) {
            // Une saisie en cours (japonais, chinois…) : on ne touche à rien avant qu'elle soit choisie.
            guard tv.markedTextRange == nil else { return }
            let longueur = tv.textStorage.length
            let plage: NSRange
            if longueur < 120_000 {
                plage = NSRange(location: 0, length: longueur)
            } else {
                let ns = tv.textStorage.string as NSString
                let t = touche ?? tv.selectedRange
                let debut = max(0, t.location - 2_000)
                let fin = min(longueur, t.location + t.length + 2_000)
                plage = ns.paragraphRange(for: NSRange(location: debut, length: fin - debut))
            }
            touche = nil
            let selection = tv.selectedRange
            Surligneur.colorer(tv.textStorage, dans: plage)
            tv.selectedRange = selection
            tv.typingAttributes = Surligneur.base
            parent.session.texteChange(tv.text)
            textViewDidChangeSelection(tv)
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            minuterieCurseur?.cancel()
            let travail = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated { self?.parent.controleur.curseurBouge() }
            }
            minuterieCurseur = travail
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: travail)
        }
    }
}

// MARK: - Les couleurs du Markdown

/// Colore le Markdown sans le changer : titres, gras, italique, listes, liens, code, citations,
/// tableaux, commentaires (les notes de l'orateur, en gris) et images repliées.
enum Surligneur {
    static var police: UIFont { UIFont.preferredFont(forTextStyle: .body) }
    static var mono: UIFont {
        UIFont.monospacedSystemFont(ofSize: police.pointSize * 0.92, weight: .regular)
    }
    static let accent = UIColor(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255, alpha: 1)

    static var base: [NSAttributedString.Key: Any] {
        let p = NSMutableParagraphStyle()
        p.lineSpacing = 3
        return [.font: police, .foregroundColor: UIColor.label, .paragraphStyle: p]
    }

    private static func re(_ motif: String, _ options: NSRegularExpression.Options = [.anchorsMatchLines]) -> NSRegularExpression {
        try! NSRegularExpression(pattern: motif, options: options)
    }

    private static let titre = re(#"^(#{1,6})[ \t]+.*$"#)
    private static let separateur = re(#"^[ \t]*([-*_])([ \t]*\1){2,}[ \t]*$"#)
    private static let marqueListe = re(#"^[ \t]*(?:[-*+]|\d+[.)])[ \t]+(?:\[[ xX]\][ \t]+)?"#)
    private static let citation = re(#"^[ \t]*>.*$"#)
    private static let gras = re(#"(\*\*|__)(?=\S)(.+?)(?<=\S)\1"#)
    private static let italique = re(#"(?<![*_\w])([*_])(?=[^\s*_])(.+?)(?<=[^\s*_])\1(?![*_\w])"#)
    private static let barre = re(#"~~(?=\S)(.+?)(?<=\S)~~"#)
    private static let codeEnLigne = re(#"(`+)[^`\n]+?\1"#)
    private static let lien = re(#"!?\[[^\]\n]*\]\([^)\n]*\)"#)
    private static let adresse = re(#"\]\(([^)\n]*)\)"#)
    private static let wiki = re(#"\[\[[^\]\n]+\]\]"#)
    private static let reference = re(#"^[ \t]*\[[^\]\n]+\]:.*$"#)
    private static let tableau = re(#"^[ \t]*\|.*\|[ \t]*$"#)
    private static let blocCode = re(#"^[ \t]*(```|~~~)[^\n]*\n[\s\S]*?(?:^[ \t]*\1[ \t]*$|\z)"#)
    private static let commentaire = re(#"<!--[\s\S]*?(?:-->|\z)"#, [])
    private static let image = re(#"⟦image \d+⟧"#, [])

    static func colorer(_ s: NSTextStorage, dans plage: NSRange) {
        guard plage.length > 0 || s.length == 0 else { return }
        let texte = s.string
        let gris = UIColor.secondaryLabel
        let police = Self.police
        s.beginEditing()
        s.setAttributes(base, range: plage)
        func chaque(_ r: NSRegularExpression, _ faire: (NSTextCheckingResult) -> Void) {
            r.enumerateMatches(in: texte, range: plage) { m, _, _ in if let m { faire(m) } }
        }
        chaque(titre) { m in
            let niveau = m.range(at: 1).length
            let echelle: CGFloat = [1.45, 1.3, 1.17, 1.08, 1.0, 1.0][niveau - 1]
            let f = UIFont.systemFont(ofSize: police.pointSize * echelle, weight: .bold)
            s.addAttributes([.font: f], range: m.range)
            s.addAttribute(.foregroundColor, value: accent, range: m.range(at: 1))
        }
        chaque(separateur) { s.addAttribute(.foregroundColor, value: gris, range: $0.range) }
        chaque(marqueListe) { s.addAttribute(.foregroundColor, value: accent, range: $0.range) }
        chaque(citation) { s.addAttribute(.foregroundColor, value: gris, range: $0.range) }
        chaque(gras) { m in
            s.addAttribute(.font, value: UIFont.systemFont(ofSize: police.pointSize, weight: .bold), range: m.range)
        }
        chaque(italique) { m in
            if let d = police.fontDescriptor.withSymbolicTraits(.traitItalic) {
                s.addAttribute(.font, value: UIFont(descriptor: d, size: police.pointSize), range: m.range)
            }
        }
        chaque(barre) { s.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: $0.range) }
        chaque(lien) { m in
            s.addAttribute(.foregroundColor, value: UIColor.link, range: m.range)
        }
        chaque(adresse) { m in
            s.addAttribute(.foregroundColor, value: gris, range: m.range(at: 1))
        }
        chaque(wiki) { s.addAttribute(.foregroundColor, value: UIColor.link, range: $0.range) }
        chaque(reference) { s.addAttribute(.foregroundColor, value: gris, range: $0.range) }
        chaque(tableau) { s.addAttribute(.font, value: mono, range: $0.range) }
        chaque(codeEnLigne) { m in
            s.addAttributes([.font: mono, .backgroundColor: UIColor.tertiarySystemFill], range: m.range)
        }
        chaque(blocCode) { m in
            s.addAttributes([.font: mono, .foregroundColor: UIColor.label, .backgroundColor: UIColor.quaternarySystemFill],
                            range: m.range)
        }
        // Les commentaires : les notes de l'orateur et les marques de l'app, en gris.
        chaque(commentaire) { m in
            s.addAttributes([.foregroundColor: UIColor.tertiaryLabel, .font: police, .backgroundColor: UIColor.clear],
                            range: m.range)
        }
        chaque(image) { m in
            s.addAttributes([.foregroundColor: UIColor.secondaryLabel, .backgroundColor: UIColor.tertiarySystemFill,
                             .font: UIFont.systemFont(ofSize: police.pointSize * 0.9, weight: .medium)], range: m.range)
        }
        s.endEditing()
    }
}
