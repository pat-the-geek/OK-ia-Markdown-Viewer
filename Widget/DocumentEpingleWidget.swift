import AppIntents
import SwiftUI
import WidgetKit

/// 1.7 — Le widget « Document » : un document choisi, gardé sur l'écran d'accueil ou le bureau, à
/// la plus grande taille de chaque plateforme — grand sur iPhone, très grand sur iPad et Mac
/// (`DocumentEpingle.swift`). Sa première page, rendue par l'app ; le toucher l'ouvre.

struct EntreeEpingle: TimelineEntry {
    let date: Date
    let document: DocumentEpingleEntity?
    let page: UIImage?
    /// Le lien du document vient d'être copié par le bouton du widget.
    var copie = false
}

struct FournisseurEpingle: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> EntreeEpingle { EntreeEpingle(date: Date(), document: nil, page: nil) }

    func snapshot(for configuration: ChoisirDocumentWidget, in context: Context) async -> EntreeEpingle {
        entree(configuration, context)
    }

    func timeline(for configuration: ChoisirDocumentWidget, in context: Context) async -> Timeline<EntreeEpingle> {
        // L'app redemande le widget dès qu'une page change ; une relecture par quart d'heure au cas où.
        var e = entree(configuration, context)
        // Juste après « Copier le lien » : « Lien copié » trois secondes, puis le widget redevient lui-même.
        if let d = configuration.document, LienCopie.recent(d.id) {
            e.copie = true
            let apres = EntreeEpingle(date: Date().addingTimeInterval(3), document: e.document, page: e.page)
            return Timeline(entries: [e, apres], policy: .after(Date().addingTimeInterval(900)))
        }
        return Timeline(entries: [e], policy: .after(Date().addingTimeInterval(900)))
    }

    private func entree(_ c: ChoisirDocumentWidget, _ context: Context) -> EntreeEpingle {
        let taille: DocumentsEpingles.Taille = context.family == .systemExtraLarge ? .tresGrand : .grand
        let page = c.document.flatMap { DocumentsEpingles.page($0.id, taille)?.1 }
        return EntreeEpingle(date: Date(), document: c.document, page: page)
    }
}

struct DocumentEpingleWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: DocumentsEpingles.kind, intent: ChoisirDocumentWidget.self, provider: FournisseurEpingle()) { e in
            VueEpingle(entree: e)
                .overlay(alignment: .bottomTrailing) {
                    if let d = e.document { BoutonLien(chemin: d.id, copie: e.copie) }
                }
                .containerBackground(.white, for: .widget)
                .widgetURL(e.document.flatMap { DocumentsEpingles.lien($0.id) })
        }
        .configurationDisplayName(Text("Document"))
        .description(Text("Un document du coffre, toujours sous les yeux ; le toucher l’ouvre."))
        .supportedFamilies([.systemLarge, .systemExtraLarge])
        .contentMarginsDisabled()
    }
}

private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

// MARK: - Copier le lien

/// Patrick, 14/12/2026 : « Dans le widget sur un document on doit aussi pouvoir copier le lien sur
/// le document ». Le lien `mdviewer://coffre/<chemin>`, celui de « Copier le lien md Viewer » dans
/// l'app ; collé dans un autre document, il l'ouvre et le fait paraître dans « Cité par ».
struct CopierLienDocument: AppIntent {
    static var title: LocalizedStringResource = "Copier le lien md Viewer"
    /// Un geste du widget seulement, pas une action de Raccourcis.
    static var isDiscoverable = false

    @Parameter(title: "Document")
    var chemin: String

    init() {}
    init(chemin: String) { self.chemin = chemin }

    func perform() async throws -> some IntentResult {
        guard let lien = DocumentsEpingles.lien(chemin) else { return .result() }
        await MainActor.run { UIPasteboard.general.string = lien.absoluteString }
        LienCopie.noter(chemin)
        return .result()     // WidgetKit relit le widget après un bouton : il montre « Lien copié ».
    }
}

/// Le dernier lien copié depuis un widget (le document, l'heure), dans le groupe partagé : le widget
/// relu juste après sait qu'il doit dire « Lien copié ».
enum LienCopie {
    private struct Note: Codable { var chemin: String; var date: Date }
    private static var fichier: URL? { DocumentsEpingles.dossier?.appendingPathComponent("md-viewer-widget-copie.json") }

    static func noter(_ chemin: String) { DocumentsEpingles.ecrire(Note(chemin: chemin, date: Date()), fichier) }

    static func recent(_ chemin: String) -> Bool {
        guard let n: Note = DocumentsEpingles.lire(fichier) else { return false }
        return n.chemin == chemin && abs(n.date.timeIntervalSinceNow) < 3
    }
}

/// Le bouton, dans le coin du widget : une pastille avec l'icône du lien, « Lien copié » après.
struct BoutonLien: View {
    let chemin: String
    let copie: Bool

    var body: some View {
        Button(intent: CopierLienDocument(chemin: chemin)) {
            HStack(spacing: 5) {
                Image(systemName: copie ? "checkmark" : "link")
                if copie { Text("Lien copié") }
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(orange)
            .padding(.horizontal, copie ? 12 : 0)
            .frame(minWidth: 36, minHeight: 36)
            .background(Capsule().fill(.white.opacity(0.94)))
            .overlay(Capsule().stroke(.black.opacity(0.12), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Copier le lien md Viewer"))
        .padding(10)
    }
}

struct VueEpingle: View {
    let entree: EntreeEpingle

    var body: some View {
        if let page = entree.page {
            // La page, de bord à bord, lue depuis le haut.
            Image(uiImage: page).resizable().scaledToFill()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .clipped()
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Label { Text("Document").font(.caption.weight(.semibold)) } icon: { Image(systemName: "doc.richtext") }
                    .foregroundStyle(orange)
                if let d = entree.document {
                    Text(d.titre).font(.title3.weight(.semibold)).foregroundStyle(.black).lineLimit(3)
                    if !d.dossier.isEmpty {
                        Text(d.dossier).font(.caption).foregroundStyle(.gray).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Text("md Viewer prépare la page de ce document. Touchez le widget pour l’ouvrir.")
                        .font(.caption).foregroundStyle(.gray)
                } else {
                    Spacer(minLength: 0)
                    Text("Choisissez un document : touchez le widget en le maintenant, puis « Modifier le widget ».")
                        .font(.callout).foregroundStyle(.gray)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
