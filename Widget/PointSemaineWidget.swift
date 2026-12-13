import SwiftUI
import WidgetKit

/// 1.6 — Le widget du point de la semaine (TACHES-1.6.md, « Dix fonctions de plus », point 10) : ce
/// qui est entré dans le coffre depuis la dernière visite, les noms qui ressortent, les noms suivis.
/// L'app l'écrit (`InstantaneCoffre`) après chaque analyse du coffre ; le toucher ouvre l'analyse.
@main
struct WidgetsMdViewer: WidgetBundle {
    var body: some Widget {
        PointSemaineWidget()
        // 1.7 (2 bis) : `DocumentsWidgets.swift`.
        DernierAjouteWidget()
        DocumentsRecentsWidget()
        RechercheCoffreControle()
        // 1.7 : un document choisi, en grand (`DocumentEpingleWidget.swift`).
        DocumentEpingleWidget()
    }
}

struct EntreeCoffre: TimelineEntry {
    let date: Date
    let instantane: InstantaneCoffre?
}

struct FournisseurCoffre: TimelineProvider {
    func placeholder(in context: Context) -> EntreeCoffre { EntreeCoffre(date: Date(), instantane: .exemple) }

    func getSnapshot(in context: Context, completion: @escaping (EntreeCoffre) -> Void) {
        completion(EntreeCoffre(date: Date(), instantane: InstantaneCoffre.lire() ?? (context.isPreview ? .exemple : nil)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<EntreeCoffre>) -> Void) {
        // L'app redemande le widget après chaque analyse ; une relecture par heure au cas où.
        completion(Timeline(entries: [EntreeCoffre(date: Date(), instantane: InstantaneCoffre.lire())],
                            policy: .after(Date().addingTimeInterval(3600))))
    }
}

struct PointSemaineWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PointSemaine", provider: FournisseurCoffre()) { e in
            VuePointSemaine(instantane: e.instantane)
                .containerBackground(.background, for: .widget)
                .widgetURL(URL(string: "mdviewer://analyse"))
        }
        .configurationDisplayName(Text("Point de la semaine"))
        .description(Text("Ce qui est entré dans le coffre depuis votre dernière visite."))
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

struct VuePointSemaine: View {
    let instantane: InstantaneCoffre?
    @Environment(\.widgetFamily) private var famille

    var body: some View {
        if let i = instantane {
            if famille == .systemMedium {
                HStack(alignment: .top, spacing: 14) {
                    resume(i).frame(maxWidth: 120, alignment: .leading)
                    details(i)
                }
            } else {
                resume(i)
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                entete
                Spacer(minLength: 0)
                Text("Ouvrez md Viewer pour voir ce qui est entré dans le coffre.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var entete: some View {
        Label { Text("Coffre").font(.caption.weight(.semibold)) } icon: { Image(systemName: "sparkles") }
            .foregroundStyle(orange)
    }

    private func resume(_ i: InstantaneCoffre) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            entete
            Spacer(minLength: 0)
            Text("\(i.nouveaux)")
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .minimumScaleFactor(0.6)
            Text(i.nouveaux == 1 ? "nouveau document" : "nouveaux documents")
                .font(.caption.weight(.medium))
            Text("depuis le \(i.depuis.formatted(.dateTime.day().month()))")
                .font(.caption2)
                .foregroundStyle(.secondary)
            if famille == .systemSmall, !i.noms.isEmpty {
                Text(i.noms.prefix(2).joined(separator: ", "))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func details(_ i: InstantaneCoffre) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(i.titres.prefix(3), id: \.self) { t in
                Text(t).font(.caption).lineLimit(1)
            }
            if !i.noms.isEmpty {
                Text(i.noms.joined(separator: " · "))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            ForEach(i.suivis.filter { $0.nouveaux > 0 }.prefix(2), id: \.nom) { s in
                Label { Text("\(s.nom) · \(s.nouveaux)").lineLimit(1) } icon: { Image(systemName: "bell.fill") }
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(orange)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
