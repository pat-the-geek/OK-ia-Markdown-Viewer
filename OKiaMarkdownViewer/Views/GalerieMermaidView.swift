import SwiftUI
import WebKit

/// 1.7 — Choisir un diagramme Mermaid en le voyant (Patrick, 8/12/2026 : « une liste des
/// diagrammes possibles, mais sous forme visuelle agréable à lire »). Chaque sorte est dessinée
/// par le moteur du lecteur (`Web/galerie-mermaid.html`).
///
/// Puis, « facile et instinctif » (Patrick, 8/12/2026) : un toucher ouvre la sorte choisie en
/// grand, avec son exemple, facile à changer. On y dit ses données en une phrase et Apple
/// Intelligence redessine le diagramme ; « Insérer » le pose au curseur. En haut, les couleurs des
/// diagrammes de ce document (gardées dans son en-tête).
struct GalerieMermaidView: View {
    @Binding var palette: PaletteDiagrammes
    /// Le passage du curseur, pour « les villes du document ».
    let contexte: String
    /// Le document, pour son option Private Cloud Compute.
    let document: URL?
    /// Le code Mermaid choisi (sans les ```).
    let choisir: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    private let modeles = ModeleMermaid.tous()
    @State private var ouvert: ModeleMermaid?

    var body: some View {
        NavigationStack {
            PageMermaid(contenu: .galerie(modeles), palette: palette) { id in
                ouvert = modeles.first { $0.id == id }
            }
            .ignoresSafeArea(edges: .bottom)
            .safeAreaInset(edge: .top, spacing: 0) { ChoixPalette(palette: $palette) }
            .navigationTitle(tr("Choisir un diagramme"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Annuler")) { dismiss() }
                }
            }
            .navigationDestination(item: $ouvert) { m in
                DonneesDiagrammeView(modele: m, palette: $palette, contexte: contexte, document: document) { code in
                    dismiss()
                    choisir(code)
                }
            }
        }
    }
}

/// Les couleurs des diagrammes du document : une pastille par palette, la choisie entourée.
struct ChoixPalette: View {
    @Binding var palette: PaletteDiagrammes

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                Text(tr("Couleurs"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                ForEach(PaletteDiagrammes.allCases) { p in
                    Button { palette = p } label: {
                        HStack(spacing: 6) {
                            Pastille(couleurs: p.pastille)
                                .overlay(Circle().stroke(Color.accentColor, lineWidth: palette == p ? 2.5 : 0))
                            Text(p.nom)
                                .font(.subheadline)
                                .foregroundStyle(palette == p ? .primary : .secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(palette == p ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
        }
        .background(.bar)
    }
}

/// Trois couleurs en parts d'un disque.
struct Pastille: View {
    let couleurs: [UInt32]

    var body: some View {
        ZStack {
            ForEach(Array(couleurs.enumerated()), id: \.offset) { i, c in
                Circle()
                    .trim(from: CGFloat(i) / CGFloat(couleurs.count), to: CGFloat(i + 1) / CGFloat(couleurs.count))
                    .stroke(Color(rgb: c), lineWidth: 9)
                    .rotationEffect(.degrees(-90))
            }
        }
        .frame(width: 13, height: 13)
        .padding(4.5)
    }
}

private extension Color {
    init(rgb: UInt32) {
        self.init(red: Double((rgb >> 16) & 0xFF) / 255, green: Double((rgb >> 8) & 0xFF) / 255,
                  blue: Double(rgb & 0xFF) / 255)
    }
}

// MARK: - Vos données, en conversation

/// La sorte choisie, en grand, avec son exemple. On dit ses données en une phrase, puis on parle
/// au modèle jusqu'à ce que le diagramme soit juste (Patrick, 8/12/2026) ; chaque tour le
/// redessine, « Revenir » défait le dernier, « Insérer » pose ce qu'on voit.
private struct DonneesDiagrammeView: View {
    let modele: ModeleMermaid
    @Binding var palette: PaletteDiagrammes
    let contexte: String
    let document: URL?
    let inserer: (String) -> Void

    private struct Tour: Identifiable {
        enum Etat { case enCours, fait(pcc: Bool), refuse(String) }
        let id = UUID()
        let demande: String
        var etat: Etat
    }

    @State private var tours: [Tour] = []
    /// Les diagrammes gardés, du premier au dernier ; vide = l'exemple.
    @State private var versions: [String] = []
    /// Écrit librement par Private Cloud Compute, dessiné avant d'être gardé.
    @State private var candidat: InsertionIA.Dessin?
    @State private var phrase = ""
    @State private var pcc = false
    @FocusState private var focus: Bool
    private let pccDisponible = OptionPCC.disponible

    private var parPhrase: Bool {
        (InsertionIA.disponible || pccDisponible) && InsertionIA.diagrammeParPhrase(modele.id)
    }
    private var codeActuel: String { versions.last ?? modele.code }
    private var enCours: Bool { if case .enCours = tours.last?.etat { return true } else { return false } }

    var body: some View {
        VStack(spacing: 0) {
            PageMermaid(contenu: .apercu(candidat?.code ?? codeActuel), palette: palette, choisi: { _ in },
                        rendu: rendu)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            VStack(alignment: .leading, spacing: 8) {
                if parPhrase {
                    if !tours.isEmpty { fil }
                    champ
                    HStack(alignment: .top, spacing: 10) {
                        Text(note)
                            .fixedSize(horizontal: false, vertical: true)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if pccDisponible {
                            Toggle(isOn: $pcc) { Label(tr("Private Cloud Compute"), systemImage: "cloud") }
                                .toggleStyle(.button)
                                .labelStyle(.iconOnly)
                                .disabled(enCours)
                                .accessibilityLabel(tr("Private Cloud Compute"))
                                .onChange(of: pcc) { _, v in if let document { OptionPCC.regler(v, pour: document) } }
                        }
                    }
                } else {
                    Text(tr("Insérez l’exemple, puis remplacez ses libellés et ses valeurs dans le texte : l’aperçu suit."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(.bar)
        }
        .safeAreaInset(edge: .top, spacing: 0) { ChoixPalette(palette: $palette) }
        .navigationTitle(modele.nom)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !versions.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Button { revenir() } label: { Label(tr("Revenir"), systemImage: "arrow.uturn.backward") }
                        .disabled(enCours)
                        .help(tr("Revenir"))
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(tr("Insérer")) { inserer(codeActuel) }
                    .disabled(enCours)
            }
        }
        .interactiveDismissDisabled(enCours)
        .onAppear {
            pcc = pccDisponible && OptionPCC.active(pour: document)
            #if DEBUG
            prochaineEssai()
            #endif
        }
    }

    private var note: String {
        if pcc {
            return tr("Avec Private Cloud Compute, le modèle corrige le diagramme lui-même : toute retouche est possible. La demande, le diagramme et le passage autour du curseur sont envoyés aux serveurs d’Apple, qui ne les conservent pas.")
        }
        return versions.isEmpty
            ? tr("Dites vos données en une phrase : Apple Intelligence redessine le diagramme. Relisez-le, le modèle peut se tromper.")
            : tr("Continuez à lui parler jusqu’à ce que le diagramme soit juste : « ajoute… », « enlève… », « renomme… ».")
    }

    /// Ce qui a été dit, et ce que le modèle en a fait.
    private var fil: some View {
        ScrollViewReader { lecteur in
            ScrollView {
                VStack(alignment: .trailing, spacing: 6) {
                    ForEach(tours) { t in
                        VStack(alignment: .trailing, spacing: 3) {
                            Text(t.demande)
                                .font(.subheadline)
                                .padding(.horizontal, 11).padding(.vertical, 7)
                                .background(Color.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 13))
                            etat(t.etat)
                        }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .id(t.id)
                    }
                }
            }
            .frame(maxHeight: 150)
            .fixedSize(horizontal: false, vertical: true)
            .onChange(of: tours.count) { _, _ in
                if let d = tours.last { withAnimation { lecteur.scrollTo(d.id, anchor: .bottom) } }
            }
        }
    }

    @ViewBuilder private func etat(_ e: Tour.Etat) -> some View {
        switch e {
        case .enCours:
            HStack(spacing: 6) { ProgressView().controlSize(.mini); Text(tr("Je redessine…")) }
                .font(.caption).foregroundStyle(.secondary)
        case .fait(let parPCC):
            Label(tr("Redessiné"), systemImage: parPCC ? "cloud" : "checkmark")
                .font(.caption).foregroundStyle(.secondary)
        case .refuse(let message):
            Text(message).font(.caption).foregroundStyle(.red)
        }
    }

    private var champ: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField(versions.isEmpty ? modele.exemplePhrase : tr("Une retouche : « ajoute… », « enlève… », « renomme… »"),
                      text: $phrase, axis: .vertical)
                .lineLimit(1...4)
                .focused($focus)
                .disabled(enCours)
                .submitLabel(.send)
                .onSubmit { envoyer() }
                .padding(.horizontal, 12).padding(.vertical, 9)
                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
            if enCours {
                ProgressView().frame(width: 36, height: 36)
            } else {
                Button { envoyer() } label: {
                    Image(systemName: versions.isEmpty ? "wand.and.stars" : "arrow.up.circle.fill")
                        .font(.title2).frame(width: 36, height: 36)
                }
                .disabled(phrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel(versions.isEmpty ? tr("Dessiner avec mes données") : tr("Envoyer la retouche"))
            }
        }
    }

    private func envoyer() {
        let p = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !enCours, !p.isEmpty else { return }
        phrase = ""
        tours.append(Tour(demande: p, etat: .enCours))
        Task { await demander(libre: true) }
    }

    /// Ce qui a été dit et fait, plus la nouvelle demande (la dernière).
    private var demandes: [String] {
        tours.enumerated().compactMap { i, t in
            if i == tours.count - 1 { return t.demande }
            if case .fait = t.etat { return t.demande }
            return nil
        }
    }

    private func demander(libre: Bool) async {
        do {
            let d = try await InsertionIA.diagramme(modele.id, demandes: demandes, actuel: versions.last,
                                                    contexte: contexte, pcc: pcc, libre: libre)
            // Le même code (rien à changer) ne se redessine pas : la page ne dirait rien, gardé tel quel.
            if d.libre && d.code != codeActuel { candidat = d } else { garder(d) }
        } catch {
            finir(.refuse(error.localizedDescription))
        }
    }

    /// La page a dessiné l'aperçu. Un Mermaid écrit librement n'est gardé que s'il s'est dessiné ;
    /// sinon on redemande, par la structure.
    private func rendu(_ ok: Bool) {
        guard let c = candidat else { return }
        candidat = nil
        if ok { garder(c) } else { Task { await demander(libre: false) } }
    }

    private func garder(_ d: InsertionIA.Dessin) {
        versions.append(d.code)
        finir(.fait(pcc: d.parPCC))
    }

    private func finir(_ e: Tour.Etat) {
        guard !tours.isEmpty else { return }
        tours[tours.count - 1].etat = e
        #if DEBUG
        prochaineEssai()
        #endif
    }

    /// Défait la dernière retouche gardée.
    private func revenir() {
        guard !versions.isEmpty else { return }
        versions.removeLast()
        if let k = tours.lastIndex(where: { if case .fait = $0.etat { return true } else { return false } }) {
            tours.removeSubrange(k...)
        }
    }

    #if DEBUG
    /// Essais au simulateur, où l'on ne peut pas taper : les phrases viennent de l'environnement
    /// (`OKIA_PHRASE_DIAGRAMME`, séparées par « | »), une par tour.
    private func prochaineEssai() {
        let l = (ProcessInfo.processInfo.environment["OKIA_PHRASE_DIAGRAMME"] ?? "")
            .components(separatedBy: "|").filter { !$0.isEmpty }
        if tours.count < l.count { phrase = l[tours.count] }
    }
    #endif
}

// MARK: - La page web

/// La page de `galerie-mermaid.html` : toute la galerie, ou un diagramme en grand. Elle se
/// redessine quand le contenu ou les couleurs changent.
private struct PageMermaid: UIViewRepresentable {
    enum Contenu: Equatable {
        case galerie([ModeleMermaid])
        case apercu(String)
    }

    let contenu: Contenu
    let palette: PaletteDiagrammes
    let choisi: (String) -> Void
    /// L'aperçu seul s'est-il dessiné ?
    var rendu: (Bool) -> Void = { _ in }

    private static let messages = ["galerieMermaid", "galerieMermaidPrete", "galerieMermaidRendue"]

    func makeCoordinator() -> Coordinateur { Coordinateur(self) }

    func makeUIView(context: Context) -> WKWebView {
        let controller = WKUserContentController()
        for nom in Self.messages { controller.add(context.coordinator, name: nom) }
        // La langue de l'app : les messages d'erreur de render.js la suivent.
        controller.addUserScript(WKUserScript(source: Localization.shared.scriptLangue,
                                              injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let config = WKWebViewConfiguration()
        config.userContentController = controller
        let vue = WKWebView(frame: .zero, configuration: config)
        vue.isOpaque = false
        vue.backgroundColor = .clear
        vue.scrollView.backgroundColor = .clear
        #if DEBUG
        vue.isInspectable = true
        #endif
        if let page = Bundle.main.url(forResource: "galerie-mermaid", withExtension: "html", subdirectory: "Web") {
            vue.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
        }
        context.coordinator.vue = vue
        return vue
    }

    func updateUIView(_ vue: WKWebView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.dessinerSiChange()
    }

    static func dismantleUIView(_ vue: WKWebView, coordinator: Coordinateur) {
        for nom in messages { vue.configuration.userContentController.removeScriptMessageHandler(forName: nom) }
    }

    final class Coordinateur: NSObject, WKScriptMessageHandler {
        var parent: PageMermaid
        weak var vue: WKWebView?
        private var prete = false
        private var dessine: (Contenu, PaletteDiagrammes)?
        init(_ parent: PageMermaid) { self.parent = parent }

        func dessinerSiChange() {
            guard prete else { return }
            if let d = dessine, d.0 == parent.contenu, d.1 == parent.palette { return }
            dessine = (parent.contenu, parent.palette)
            let p = parent.palette.rawValue
            switch parent.contenu {
            case .galerie(let modeles):
                guard let data = try? JSONEncoder().encode(modeles), let json = String(data: data, encoding: .utf8) else { return }
                vue?.evaluateJavaScript("window.OKIA_GALERIE(\(json), '\(p)'); 0;")
            case .apercu(let code):
                guard let data = try? JSONEncoder().encode([code]), let json = String(data: data, encoding: .utf8) else { return }
                vue?.evaluateJavaScript("window.OKIA_APERCU(\(json)[0], '\(p)'); 0;")
            }
        }

        func userContentController(_ uc: WKUserContentController, didReceive message: WKScriptMessage) {
            switch message.name {
            case "galerieMermaidPrete":
                prete = true
                dessinerSiChange()
            case "galerieMermaid":
                if let id = message.body as? String { parent.choisi(id) }
            case "galerieMermaidRendue":
                // Un exemple que Mermaid refuse est un défaut de l'app : il se voit au journal.
                let rates = message.body as? Int ?? 0
                if case .apercu = parent.contenu {
                    parent.rendu(rates == 0)
                } else if rates > 0 {
                    print("[GalerieMermaid] \(rates) aperçu(s) non dessiné(s)")
                }
            default: break
            }
        }
    }
}
