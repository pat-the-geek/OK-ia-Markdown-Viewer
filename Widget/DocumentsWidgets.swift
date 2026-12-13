import AppIntents
import SwiftUI
import WidgetKit

/// 1.7 (2 bis) — Deux widgets et une commande, reportés de la 1.6 :
/// - « Dernier document ajouté » : le dernier document arrivé dans le coffre (Patrick, 9/12/2026 :
///   « le widget du dernier document ajouté dans le coffre ») ; le toucher l'ouvre ;
/// - « Documents récents » : les derniers documents ouverts ; en toucher un l'ouvre ;
/// - « Rechercher dans le coffre », dans le Centre de contrôle : ouvre md Viewer sur la recherche.
/// L'app écrit ce qu'ils montrent (`InstantaneDocuments`, `WidgetDocuments`).

struct EntreeDocuments: TimelineEntry {
    let date: Date
    let instantane: InstantaneDocuments?
}

struct FournisseurDocuments: TimelineProvider {
    func placeholder(in context: Context) -> EntreeDocuments { EntreeDocuments(date: Date(), instantane: .exemple) }

    func getSnapshot(in context: Context, completion: @escaping (EntreeDocuments) -> Void) {
        completion(EntreeDocuments(date: Date(), instantane: InstantaneDocuments.lire() ?? (context.isPreview ? .exemple : nil)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<EntreeDocuments>) -> Void) {
        // L'app redemande les widgets quand ses documents changent ; une relecture par heure au cas où.
        completion(Timeline(entries: [EntreeDocuments(date: Date(), instantane: InstantaneDocuments.lire())],
                            policy: .after(Date().addingTimeInterval(3600))))
    }
}

private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

/// L'en-tête d'un widget, comme celui du point de la semaine.
private struct EnTete: View {
    let titre: LocalizedStringKey
    let symbole: String
    var body: some View {
        Label { Text(titre).font(.caption.weight(.semibold)) } icon: { Image(systemName: symbole) }
            .foregroundStyle(orange)
            .lineLimit(1)
    }
}

/// La vignette d'un document : sa première page rendue (`page-…`, le dernier document ajouté), son
/// image, sinon une feuille. Une page se lit depuis le haut, et un filet la détache du fond blanc.
private struct Vignette: View {
    let document: InstantaneDocuments.Document
    var body: some View {
        if let image = InstantaneDocuments.image(document) {
            if document.image?.hasPrefix("page-") == true {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .clipped()
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.secondary.opacity(0.3), lineWidth: 0.5))
            } else {
                Image(uiImage: image).resizable().aspectRatio(contentMode: .fill)
            }
        } else {
            ZStack {
                Color.secondary.opacity(0.12)
                Image(systemName: "doc.text").font(.title3).foregroundStyle(.secondary)
            }
        }
    }
}

/// 1.7 : l'extrait, son code et ses prompts colorés comme sur les cartes de l'accueil ; le texte
/// garde son gras et son italique.
private func extraitColore(_ e: String, police: CGFloat) -> AttributedString {
    ColorationExtrait.extrait(e, police: police) { t in
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: t, options: options)) ?? AttributedString(t)
    }
}

private func quand(_ d: Date) -> Text {
    Text(d, format: .relative(presentation: .named)).font(.caption2)
}

// MARK: Le dernier document ajouté

struct DernierAjouteWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DernierAjoute", provider: FournisseurDocuments()) { e in
            VueDernierAjoute(document: e.instantane?.dernierAjoute)
                .containerBackground(.background, for: .widget)
                .widgetURL(e.instantane?.dernierAjoute.flatMap { URL(string: $0.lien) })
        }
        .configurationDisplayName(Text("Dernier document ajouté"))
        .description(Text("Le dernier document arrivé dans le coffre ; le toucher l’ouvre."))
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct VueDernierAjoute: View {
    let document: InstantaneDocuments.Document?
    @Environment(\.widgetFamily) private var famille

    var body: some View {
        if let d = document {
            if famille == .systemMedium {
                HStack(alignment: .top, spacing: 12) {
                    Vignette(document: d)
                        .frame(width: 104)
                        .frame(maxHeight: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 4) {
                        EnTete(titre: "Dernier ajout", symbole: "tray.and.arrow.down")
                        Text(d.titre).font(.subheadline.weight(.semibold)).lineLimit(2)
                        Text(extraitColore(d.extrait, police: 12)).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                        Spacer(minLength: 0)
                        quand(d.date).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    EnTete(titre: "Dernier ajout", symbole: "tray.and.arrow.down")
                    if InstantaneDocuments.image(d) != nil {
                        let page = d.image?.hasPrefix("page-") == true
                        Vignette(document: d)
                            .frame(maxWidth: .infinity).frame(height: page ? 68 : 54)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    Text(d.titre).font(.caption.weight(.semibold))
                        .lineLimit(InstantaneDocuments.image(d) == nil ? 4 : (d.image?.hasPrefix("page-") == true ? 1 : 2))
                    Spacer(minLength: 0)
                    quand(d.date).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        } else {
            vide
        }
    }

    private var vide: some View {
        VStack(alignment: .leading, spacing: 6) {
            EnTete(titre: "Dernier ajout", symbole: "tray.and.arrow.down")
            Spacer(minLength: 0)
            Text("Choisissez un coffre dans md Viewer pour voir ici son dernier document.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: Les documents récents

struct DocumentsRecentsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DocumentsRecents", provider: FournisseurDocuments()) { e in
            VueRecents(documents: e.instantane?.recents ?? [])
                .containerBackground(.background, for: .widget)
                .widgetURL(e.instantane?.recents.first.flatMap { URL(string: $0.lien) })
        }
        .configurationDisplayName(Text("Documents récents"))
        .description(Text("Les derniers documents ouverts ; en toucher un l’ouvre."))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct VueRecents: View {
    let documents: [InstantaneDocuments.Document]
    @Environment(\.widgetFamily) private var famille

    var body: some View {
        if documents.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                EnTete(titre: "Récents", symbole: "clock")
                Spacer(minLength: 0)
                Text("Ouvrez un document dans md Viewer pour le retrouver ici.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else if famille == .systemSmall {
            // Le plus récent seul : un petit widget n'a qu'un lien.
            VueDernierAjoute.Petit(document: documents[0])
        } else {
            let nombre = famille == .systemLarge ? 5 : 3
            VStack(alignment: .leading, spacing: famille == .systemLarge ? 10 : 6) {
                EnTete(titre: "Récents", symbole: "clock")
                ForEach(documents.prefix(nombre), id: \.self) { d in
                    Link(destination: URL(string: d.lien) ?? URL(string: "mdviewer://")!) {
                        ligne(d)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func ligne(_ d: InstantaneDocuments.Document) -> some View {
        let grand = famille == .systemLarge
        return HStack(spacing: 10) {
            Vignette(document: d)
                .frame(width: grand ? 52 : 34, height: grand ? 52 : 34)
                .clipShape(RoundedRectangle(cornerRadius: 7))
            VStack(alignment: .leading, spacing: 1) {
                Text(d.titre).font(.caption.weight(.semibold)).lineLimit(1)
                if grand, !d.extrait.isEmpty {
                    Text(extraitColore(d.extrait, police: 11)).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                }
                quand(d.date).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }
}

extension VueDernierAjoute {
    /// Un document seul dans un petit widget : l'en-tête « Récents », sa vignette, son titre.
    struct Petit: View {
        let document: InstantaneDocuments.Document
        var body: some View {
            VStack(alignment: .leading, spacing: 4) {
                EnTete(titre: "Récents", symbole: "clock")
                if InstantaneDocuments.image(document) != nil {
                    Vignette(document: document)
                        .frame(maxWidth: .infinity).frame(height: 54)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                Text(document.titre).font(.caption.weight(.semibold))
                    .lineLimit(InstantaneDocuments.image(document) == nil ? 4 : 2)
                Spacer(minLength: 0)
                quand(document.date).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

// MARK: La commande du Centre de contrôle

struct RechercheCoffreControle: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "RechercheCoffre") {
            ControlWidgetButton(action: OpenURLIntent(URL(string: "mdviewer://recherche")!)) {
                Label("Rechercher dans le coffre", systemImage: "doc.text.magnifyingglass")
            }
        }
        .displayName("Rechercher dans le coffre")
        .description("Ouvre md Viewer sur la recherche du coffre.")
    }
}
