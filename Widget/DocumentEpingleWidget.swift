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
}

struct FournisseurEpingle: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> EntreeEpingle { EntreeEpingle(date: Date(), document: nil, page: nil) }

    func snapshot(for configuration: ChoisirDocumentWidget, in context: Context) async -> EntreeEpingle {
        entree(configuration, context)
    }

    func timeline(for configuration: ChoisirDocumentWidget, in context: Context) async -> Timeline<EntreeEpingle> {
        // L'app redemande le widget dès qu'une page change ; une relecture par quart d'heure au cas où.
        Timeline(entries: [entree(configuration, context)], policy: .after(Date().addingTimeInterval(900)))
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
