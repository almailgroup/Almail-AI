import SwiftUI
import WidgetKit

@main
struct AlmailWidgets: WidgetBundle {
    var body: some Widget {
        AskWidget()
        NewChatControl()
    }
}

/// A button for Control Center, the Lock Screen and the Action button.
struct NewChatControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.almailgroup.almailai.new-chat") {
            ControlWidgetButton(action: NewChatIntent()) {
                Label("Ask Almail AI", systemImage: "square.and.pencil")
            }
        }
        .displayName("New chat")
        .description("Opens Almail AI, ready for your question.")
    }
}

/// A small Home Screen widget that opens a new chat.
struct AskWidget: Widget {
    private struct Moment: TimelineEntry {
        let date = Date()
    }

    private struct Provider: TimelineProvider {
        func placeholder(in context: Context) -> Moment { Moment() }
        func getSnapshot(in context: Context, completion: @escaping (Moment) -> Void) { completion(Moment()) }
        func getTimeline(in context: Context, completion: @escaping (Timeline<Moment>) -> Void) {
            completion(Timeline(entries: [Moment()], policy: .never))
        }
    }

    private struct Content: View {
        @Environment(\.widgetFamily) private var family

        var body: some View {
            Group {
                if family == .accessoryCircular {
                    ZStack {
                        AccessoryWidgetBackground()
                        LogoMark().frame(width: 26).widgetAccentable()
                    }
                } else {
                    VStack(alignment: .leading) {
                        LogoMark().frame(width: 38).widgetAccentable()
                        Spacer()
                        HStack {
                            Text("Ask anything").font(.headline)
                            Spacer()
                            Image(systemName: "arrow.up").font(.subheadline.bold())
                        }
                    }
                    .foregroundStyle(.white)
                }
            }
            .widgetURL(URL(string: "almailai://new"))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Ask Almail AI")
            .containerBackground(for: .widget) {
                LinearGradient(colors: [Color(red: 0.004, green: 0.337, blue: 0.31), .black], startPoint: .top, endPoint: .bottom)
            }
        }
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "com.almailgroup.almailai.ask", provider: Provider()) { _ in Content() }
            .configurationDisplayName("Ask Almail AI")
            .description("Opens Almail AI, ready for your question.")
            .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}
