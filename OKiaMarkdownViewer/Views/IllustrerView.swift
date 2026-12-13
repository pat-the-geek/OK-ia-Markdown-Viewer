import SwiftUI

/// 1.7 — Où poser l'illustration : en haut du document (elle illustre tout le texte), avant ou
/// après la sélection (elle illustre la sélection).
enum PlaceIllustration: Hashable {
    case debut, avant, apres
}

/// La feuille à ouvrir : le texte du document, la sélection et sa place dans le texte.
struct DemandeIllustration: Identifiable {
    let id = UUID()
    var texte: String
    var selection: String
    var plage: NSRange?
}

/// Ce qui part dans le document quand on choisit « Insérer ».
struct IllustrationChoisie {
    var adresse: String
    var description: String
    var legende: String
    var place: PlaceIllustration
    var parPCC: Bool
}

/// La feuille « Illustrer avec Apple Intelligence » : le dessin proposé, sa légende (modifiable),
/// sa place, et Private Cloud Compute en option. Rien n'entre dans le document sans « Insérer ».
struct IllustrerView: View {
    /// Le texte du document et la sélection (vide s'il n'y en a pas).
    let texteDocument: String
    let selection: String
    let document: URL
    var inserer: (IllustrationChoisie) -> Void
    @Environment(\.dismiss) private var fermer
    @State private var place: PlaceIllustration
    @State private var proposition: IllustrationIA.Proposition?
    @State private var apercu: UIImage?
    @State private var legende = ""
    @State private var erreur: String?
    @State private var graine = UInt64.random(in: 1...UInt64.max)
    @State private var pcc = false
    private let pccDisponible = OptionPCC.disponible

    init(texteDocument: String, selection: String, document: URL, inserer: @escaping (IllustrationChoisie) -> Void) {
        self.texteDocument = texteDocument
        self.selection = selection
        self.document = document
        self.inserer = inserer
        _place = State(initialValue: selection.isEmpty ? .debut : .apres)
        _pcc = State(initialValue: OptionPCC.disponible && OptionPCC.active(pour: document))
    }

    /// Le texte que l'illustration doit évoquer.
    /// Pour une sélection, le titre du document l'accompagne : « Le 14 juillet 1865 » seul faisait
    /// écrire « Un jour historique en France » pour une page sur le Cervin.
    private var sujet: String {
        guard place != .debut, !selection.isEmpty else { return texteDocument }
        let titre = texteDocument.components(separatedBy: .newlines).first { $0.hasPrefix("# ") }
            ?? texteDocument.components(separatedBy: .newlines).first ?? ""
        return titre + "\n\n" + selection
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14).fill(Color.secondary.opacity(0.08))
                        if let apercu {
                            Image(uiImage: apercu).resizable().scaledToFit()
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                .accessibilityLabel(proposition?.description ?? "")
                        } else if let erreur {
                            Label(erreur, systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.secondary).padding()
                        } else {
                            VStack(spacing: 10) {
                                ProgressView()
                                Text(pcc ? tr("Dessin en cours avec Private Cloud Compute…") : tr("Dessin en cours…"))
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .aspectRatio(2, contentMode: .fit)
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                    Button {
                        graine = UInt64.random(in: 1...UInt64.max)
                    } label: {
                        Label(tr("Une autre proposition"), systemImage: "arrow.clockwise")
                    }
                    .disabled(proposition == nil && erreur == nil)
                } footer: {
                    if let p = proposition {
                        if p.parMots {
                            Text(tr("Apple Intelligence n’a pas répondu : la scène a été choisie d’après les mots du texte, la légende d’après son titre."))
                        } else if p.parPCC {
                            Text(tr("Dessiné par Apple Intelligence avec Private Cloud Compute."))
                        } else if p.replie {
                            Text(tr("Private Cloud Compute n’a pas donné de dessin utilisable (réseau, quota ou SVG refusé) : la scène a été choisie par Apple Intelligence sur l’appareil."))
                        } else {
                            Text(tr("La scène et la légende sont choisies par Apple Intelligence sur l’appareil, d’après le texte ; md Viewer la dessine."))
                        }
                    }
                }
                Section(tr("Légende")) {
                    TextField(tr("Légende"), text: $legende, axis: .vertical)
                }
                Section {
                    Picker(tr("Emplacement"), selection: $place) {
                        Text(tr("En haut du document")).tag(PlaceIllustration.debut)
                        if !selection.isEmpty {
                            Text(tr("Avant la sélection")).tag(PlaceIllustration.avant)
                            Text(tr("Après la sélection")).tag(PlaceIllustration.apres)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text(tr("Emplacement"))
                } footer: {
                    Text(place == .debut ? tr("Elle illustre tout le document.") : tr("Elle illustre le passage sélectionné."))
                }
                if pccDisponible {
                    Section {
                        Toggle(isOn: $pcc) {
                            Label(tr("Private Cloud Compute"), systemImage: "cloud")
                        }
                        .onChange(of: pcc) { _, v in OptionPCC.regler(v, pour: document) }
                    } footer: {
                        Text(tr("Pour ce document seulement. Le texte à illustrer est envoyé aux serveurs Private Cloud Compute d’Apple, qui ne le conservent pas, et le modèle dessine lui-même l’illustration. Sans réseau, au-delà du quota ou si le dessin est refusé, la scène est choisie sur l’appareil."))
                    }
                }
            }
            .navigationTitle(tr("Illustrer"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Annuler")) { fermer() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Insérer")) {
                        if let p = proposition {
                            inserer(IllustrationChoisie(adresse: p.adresse, description: p.description,
                                                        legende: legende, place: place, parPCC: p.parPCC))
                        }
                        fermer()
                    }
                    .disabled(proposition == nil || apercu == nil)
                }
            }
            .task(id: "\(graine)-\(place == .debut)-\(pcc)") {
                proposition = nil
                apercu = nil
                erreur = nil
                do {
                    let p = try await IllustrationIA.dessiner(sujet, pcc: pcc, graine: graine)
                    guard !Task.isCancelled else { return }
                    guard let image = await RenduSVG.image(p.adresse, largeur: 1200, proportionsDuDessin: true) else {
                        erreur = tr("Ce dessin n’a pas pu être affiché : demandez une autre proposition.")
                        return
                    }
                    proposition = p
                    apercu = image
                    legende = p.legende
                } catch {
                    guard !Task.isCancelled else { return }
                    erreur = error.localizedDescription
                }
            }
        }
    }
}
