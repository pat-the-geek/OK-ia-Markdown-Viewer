import SwiftUI

// 1.7 — Insérer › Champ de formulaire… (Patrick, 13/12/2026 : « il faut aussi prévoir dans les
// options de menu : insérer champs de formulaire avec les options à choix »). Le type, le libellé,
// les choix d'une liste ou d'un choix unique — que Apple Intelligence peut proposer (option
// Analytic, Private Cloud Compute en option) — et la ligne Markdown qui sera insérée
// (`ChampsFormulaire.ligne`).

extension ChampsFormulaire.Sorte: Identifiable {
    var id: String { rawValue }

    var nom: String {
        switch self {
        case .texte: tr("Texte")
        case .nombre: tr("Nombre")
        case .date: tr("Date")
        case .heure: tr("Heure")
        case .caseACocher: tr("Case à cocher")
        case .choix: tr("Choix unique (boutons)")
        case .liste: tr("Liste à choix")
        }
    }

    var symbole: String {
        switch self {
        case .texte: "character.cursor.ibeam"
        case .nombre: "number"
        case .date: "calendar"
        case .heure: "clock"
        case .caseACocher: "checkmark.square"
        case .choix: "circle.inset.filled"
        case .liste: "list.bullet.below.rectangle"
        }
    }

    var aDesChoix: Bool { self == .choix || self == .liste }
}

struct InsererChampView: View {
    /// Le texte du document : le contexte des choix proposés.
    let texteDocument: String
    let document: URL?
    var inserer: (String) -> Void
    @Environment(\.dismiss) private var fermer
    @State private var sorte: ChampsFormulaire.Sorte = .texte
    @State private var libelle = ""
    @State private var choix: [String] = ["", ""]
    @State private var enCours = false
    @State private var erreur: String?
    @State private var note: String?
    @State private var pcc = false
    @FocusState private var libelleActif: Bool
    private let pccDisponible = OptionPCC.disponible

    init(texteDocument: String, document: URL?, inserer: @escaping (String) -> Void) {
        self.texteDocument = texteDocument
        self.document = document
        self.inserer = inserer
        _pcc = State(initialValue: OptionPCC.disponible && OptionPCC.active(pour: document))
    }

    private var ligne: String {
        ChampsFormulaire.ligne(sorte, libelle: libelle, options: choix,
                               videDate: tr("AAAA-MM-JJ"), videHeure: tr("HH:MM"))
    }

    private var pret: Bool {
        let l = libelle.trimmingCharacters(in: .whitespaces)
        guard !l.isEmpty else { return false }
        let n = choix.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
        switch sorte {
        case .choix: return n >= 2
        case .liste: return n >= 1
        default: return true
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(tr("Libellé"), text: $libelle)
                        .focused($libelleActif)
                        .submitLabel(.done)
                    Picker(tr("Type"), selection: $sorte) {
                        ForEach(ChampsFormulaire.Sorte.allCases) { s in
                            Label(s.nom, systemImage: s.symbole).tag(s)
                        }
                    }
                } footer: {
                    Text(tr("Le libellé est ce qui précède la réponse : « Nom », « Date d’arrivée », « Pays »."))
                }
                if sorte.aDesChoix {
                    Section {
                        ForEach(choix.indices, id: \.self) { i in
                            TextField(tr("Choix %d", i + 1), text: $choix[i])
                        }
                        .onDelete { choix.remove(atOffsets: $0) }
                        .onMove { choix.move(fromOffsets: $0, toOffset: $1) }
                        Button {
                            choix.append("")
                        } label: {
                            Label(tr("Ajouter un choix"), systemImage: "plus")
                        }
                    } header: {
                        Text(tr("Choix"))
                    } footer: {
                        Text(sorte == .choix
                             ? tr("Des boutons pour peu de choix ; pour une longue liste, préférez la liste à choix.")
                             : tr("Un menu, pour une liste courte ou longue."))
                    }
                    Section {
                        Button {
                            Task { await proposer() }
                        } label: {
                            HStack {
                                Label(tr("Proposer les choix avec Apple Intelligence"), systemImage: "apple.intelligence")
                                Spacer()
                                if enCours { ProgressView() }
                            }
                        }
                        .disabled(enCours || libelle.trimmingCharacters(in: .whitespaces).isEmpty)
                        if pccDisponible {
                            Toggle(isOn: $pcc) {
                                Label(tr("Private Cloud Compute"), systemImage: "cloud")
                            }
                            .onChange(of: pcc) { _, v in if let document { OptionPCC.regler(v, pour: document) } }
                        }
                        if let erreur {
                            Text(erreur).font(.footnote).foregroundStyle(.red)
                        } else if let note {
                            Text(note).font(.footnote).foregroundStyle(.secondary)
                        }
                    } footer: {
                        Text(pccDisponible
                             ? tr("D’après le libellé et le document : par exemple, tous les pays pour « Pays ». Option Analytic. Avec Private Cloud Compute, pour ce document seulement, le libellé et le début du document sont envoyés aux serveurs d’Apple, qui ne les conservent pas.")
                             : tr("D’après le libellé et le document : par exemple, tous les pays pour « Pays ». Option Analytic."))
                    }
                }
                Section {
                    Text(ligne)
                        .font(.system(.footnote, design: .monospaced))
                        .textSelection(.enabled)
                        .lineLimit(6)
                } header: {
                    Text(tr("Dans le document"))
                } footer: {
                    Text(tr("Lisible dans tout éditeur Markdown ; la réponse s’écrit à la suite des deux-points."))
                }
            }
            .environment(\.editMode, .constant(sorte.aDesChoix ? .active : .inactive))
            .navigationTitle(tr("Champ de formulaire"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Annuler")) { fermer() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Insérer")) {
                        inserer(ligne)
                        fermer()
                    }
                    .disabled(!pret)
                }
            }
            .onAppear {
                libelleActif = true
                #if DEBUG
                // Harnais (1.7) : OKIA_CHAMP_FORMULAIRE=<libellé>|<sorte>[|proposer][|pcc] — le simulateur ne tape pas.
                if let h = ProcessInfo.processInfo.environment["OKIA_CHAMP_FORMULAIRE"]?.components(separatedBy: "|"),
                   h.count >= 2, let s = ChampsFormulaire.Sorte(rawValue: h[1]) {
                    libelle = h[0]; sorte = s; libelleActif = false
                    if h.contains("pcc"), pccDisponible { pcc = true }
                    if h.count > 2, h[2] == "proposer" { Task { await proposer() } }
                }
                #endif
            }
        }
    }

    private func proposer() async {
        erreur = nil
        note = nil
        guard await AchatAnalytic.partage.accesSur() else {
            erreur = tr("Proposer les choix fait partie de l’option Analytic.")
            return
        }
        enCours = true
        defer { enCours = false }
        do {
            let r = try await ChoixIA.proposer(libelle: libelle, contexte: texteDocument, pcc: pcc)
            choix = r.choix
            if sorte == .choix, r.choix.count > 6 { sorte = .liste }
            note = r.parPCC ? tr("%d choix proposés par Private Cloud Compute.", r.choix.count)
                : r.replie ? tr("%d choix proposés sur l’appareil : Private Cloud Compute n’a pas répondu.", r.choix.count)
                : tr("%d choix proposés sur l’appareil.", r.choix.count)
        } catch {
            erreur = error.localizedDescription
        }
    }
}
