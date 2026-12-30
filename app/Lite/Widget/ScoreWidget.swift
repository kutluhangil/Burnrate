import LiteUI
import SwiftUI
import WidgetKit

@main
struct ScoreWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetBrief.kind, provider: Provider()) { entry in
            Face(entry: entry).widgetURL(WidgetBrief.link).containerBackground(WidgetFace.background, for: .widget)
        }
        .configurationDisplayName(WidgetWords.name)
        .description(WidgetWords.description)
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

private struct Entry: TimelineEntry {
    let date: Date
    let brief: WidgetBrief?
}

private struct Face: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family

    var body: some View { WidgetFace(brief: entry.brief, date: entry.date, isWide: family == .systemMedium) }
}

/// Shows the app's last word until the next one; the app asks for a new timeline when there is news.
private struct Provider: TimelineProvider {
    func placeholder(in _: Context) -> Entry { Entry(date: .now, brief: nil) }

    func getSnapshot(in _: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: .now, brief: WidgetNote.read()?.brief(at: .now)))
    }

    func getTimeline(in _: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        guard let note = WidgetNote.read() else { return completion(Timeline(entries: [Entry(date: .now, brief: nil)], policy: .never)) }
        let entries = note.turns(from: .now).map { Entry(date: $0, brief: note.brief(at: $0)) }
        completion(Timeline(entries: entries, policy: .never))
    }
}
