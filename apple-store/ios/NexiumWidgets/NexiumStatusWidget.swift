import SwiftUI
import WidgetKit

struct NexiumEntry: TimelineEntry {
    let date: Date
}

struct NexiumProvider: TimelineProvider {
    func placeholder(in context: Context) -> NexiumEntry {
        NexiumEntry(date: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (NexiumEntry) -> Void) {
        completion(NexiumEntry(date: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NexiumEntry>) -> Void) {
        completion(Timeline(entries: [NexiumEntry(date: Date())], policy: .never))
    }
}

struct NexiumStatusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "com.nexium.external.widget.status", provider: NexiumProvider()) { _ in
            NexiumStatusView()
                .containerBackground(for: .widget) {
                    LinearGradient(
                        colors: [Color(white: 0.07), .black],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
        }
        .configurationDisplayName("MATRIX IOS")
        .description("Acceso rápido al panel y sus controles.")
        .supportedFamilies([.systemSmall])
    }
}

struct NexiumStatusView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "bolt.shield.fill")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
            Text("MATRIX")
                .font(.system(size: 16, weight: .heavy))
                .tracking(2)
                .foregroundStyle(.white)
            Text("IOS · DROP 04")
                .font(.system(size: 8, weight: .semibold))
                .tracking(1.4)
                .foregroundStyle(.white.opacity(0.55))
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

@main
struct NexiumWidgetBundle: WidgetBundle {
    var body: some Widget {
        NexiumStatusWidget()
    }
}
