import SwiftUI

/// Une diapositive du texte suivi : ce qui est montré (son texte) et ce qui est dit (ses notes).
struct ElementSuivi: Identifiable, Equatable {
    let id = UUID()
    var corps: String
    var notes: String
    var masquee: Bool
}

/// 1.7 (1 bis) — Le texte suivi (repris d'iA Presenter, TACHES-1.7.md) : toute la présentation
/// comme un seul texte. Ce qui est dit (les notes de l'orateur) en clair, en grand ; ce qui est
/// montré (les diapositives) en retrait et en couleur. On écrit d'abord ce qu'on dira, puis on
/// choisit ce qui s'affiche : « Montrer » fait passer la sélection du dit au montré — elle sort du
/// commentaire et entre dans la diapositive —, « Dire » fait l'inverse. Le fichier ne change pas de
/// forme : diapositives séparées par `---`, notes en commentaire (`deTexteSuivi`, presentation.js).
struct TexteSuiviView: View {
    /// Le texte de l'éditeur (images repliées).
    let depart: String
    let entete: String?
    let deplier: (String) -> String
    /// Le texte réécrit, à mettre à la place de celui de l'éditeur.
    let enregistrer: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var pont = PontDiapositive()
    @State private var elements: [ElementSuivi] = []
    @State private var pret = false
    @State private var courante = 0
    @State private var selDit: [UUID: TextSelection] = [:]
    @State private var selMontre: [UUID: TextSelection] = [:]
    @State private var erreur = false
    /// Le champ qui a le focus : l'aperçu montre sa diapositive.
    @FocusState private var focus: Champ?
    private struct Champ: Hashable { let id: UUID; let dit: Bool }
    private let accent = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ApercuDiapositiveWebView(pont: pont)
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .frame(maxHeight: 180)
                    .clipShape(.rect(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(uiColor: .separator), lineWidth: 0.5))
                    .padding(.vertical, 8)
                    .accessibilityLabel(tr("Aperçu de la diapositive"))
                Divider()
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 22) {
                        ForEach($elements) { $e in
                            bloc($e, rang: elements.firstIndex(where: { $0.id == e.id }) ?? 0)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                }
                .overlay { if !pret { ProgressView() } }
            }
            .navigationTitle(tr("Texte suivi"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Annuler")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(tr("Terminé")) { terminer() }.disabled(!pret) }
            }
            .alert(tr("Texte non modifié"), isPresented: $erreur) {
                Button(tr("OK"), role: .cancel) { dismiss() }
            } message: {
                Text(tr("Le découpage des diapositives a changé : rien n’a été écrit."))
            }
        }
        .onAppear {
            pont.surPret = {
                pont.texteSuivi(depart) { l in
                    elements = l
                    pret = true
                    montrer(0)
                    #if DEBUG
                    // OKIA_SUIVI_ESSAI=1 : la première note passe tout entière dans sa diapositive
                    // (la sélection que le simulateur ne fait pas), puis « Terminé ».
                    if ProcessInfo.processInfo.environment["OKIA_SUIVI_ESSAI"] != nil,
                       let i = elements.firstIndex(where: { !$0.notes.isEmpty }) {
                        let n = elements[i].notes
                        selDit[elements[i].id] = TextSelection(range: n.startIndex..<n.endIndex)
                        deplacer(i, versMontre: true)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { terminer() }
                    }
                    #endif
                }
            }
        }
        .onChange(of: courante) { _, i in montrer(i) }
        .onChange(of: focus) { _, f in
            if let f, let i = elements.firstIndex(where: { $0.id == f.id }), i != courante { courante = i }
        }
        // L'aperçu suit la diapositive qu'on écrit.
        .task(id: elements.indices.contains(courante) ? elements[courante].corps : "") {
            guard pret else { return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            montrer(courante)
        }
    }

    private func bloc(_ e: Binding<ElementSuivi>, rang: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(tr("Diapositive %d", rang + 1)).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                if e.wrappedValue.masquee {
                    Label(tr("masquée"), systemImage: "eye.slash").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button { deplacer(rang, versMontre: true) } label: {
                    Label(tr("Montrer"), systemImage: "arrow.up.square")
                }
                .disabled(!aSelection(e.wrappedValue.id, dit: true))
                Button { deplacer(rang, versMontre: false) } label: {
                    Label(tr("Dire"), systemImage: "arrow.down.square")
                }
                .disabled(!aSelection(e.wrappedValue.id, dit: false))
            }
            .font(.caption)
            .buttonStyle(.borderless)
            // Ce qui est montré : en retrait, en couleur, en code.
            TextField(tr("Ce qui est montré"), text: e.corps, selection: selection(e.wrappedValue.id, dit: false), axis: .vertical)
                .font(.system(.callout, design: .monospaced))
                .foregroundStyle(accent)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .padding(10)
                .background(accent.opacity(0.08), in: .rect(cornerRadius: 8))
                .padding(.leading, 28)
                .focused($focus, equals: Champ(id: e.wrappedValue.id, dit: false))
            // Ce qui est dit : en clair, en grand.
            TextField(tr("Ce que vous direz"), text: e.notes, selection: selection(e.wrappedValue.id, dit: true), axis: .vertical)
                .font(.title3)
                .focused($focus, equals: Champ(id: e.wrappedValue.id, dit: true))
        }
    }

    // MARK: Les sélections (une par champ)

    private func selection(_ id: UUID, dit: Bool) -> Binding<TextSelection?> {
        Binding(get: { dit ? selDit[id] : selMontre[id] },
                set: { s in if dit { selDit[id] = s } else { selMontre[id] = s } })
    }

    private func plage(_ texte: String, _ s: TextSelection?) -> Range<String.Index>? {
        guard let s, case .selection(let r) = s.indices, !r.isEmpty,
              r.lowerBound >= texte.startIndex, r.upperBound <= texte.endIndex else { return nil }
        return r
    }

    private func aSelection(_ id: UUID, dit: Bool) -> Bool {
        guard let e = elements.first(where: { $0.id == id }) else { return false }
        return plage(dit ? e.notes : e.corps, dit ? selDit[id] : selMontre[id]) != nil
    }

    /// La sélection passe d'un côté à l'autre : à la fin de la diapositive, ou des notes.
    private func deplacer(_ i: Int, versMontre: Bool) {
        guard elements.indices.contains(i) else { return }
        let id = elements[i].id
        var e = elements[i]
        let source = versMontre ? e.notes : e.corps
        guard let r = plage(source, versMontre ? selDit[id] : selMontre[id]) else { return }
        let passage = String(source[r]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !passage.isEmpty else { return }
        var reste = source
        reste.removeSubrange(r)
        reste = reste.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        func ajouter(_ t: String) -> String {
            let t = t.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? passage : t + "\n\n" + passage
        }
        if versMontre { e.notes = reste; e.corps = ajouter(e.corps) } else { e.corps = reste; e.notes = ajouter(e.notes) }
        if versMontre { selDit[id] = nil } else { selMontre[id] = nil }
        elements[i] = e
        courante = i
    }

    private func montrer(_ i: Int) {
        guard elements.indices.contains(i) else { return }
        pont.montrer(EditeurDiapositiveView.pourApercu(elements[i].corps, entete: entete, deplier: deplier))
    }

    private func terminer() {
        pont.deTexteSuivi(depart, elements) { md in
            guard let md else { erreur = true; return }
            if md != depart { enregistrer(md) }
            dismiss()
        }
    }
}
