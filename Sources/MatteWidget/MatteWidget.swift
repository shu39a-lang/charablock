import AppIntents
import SwiftUI
import WidgetKit

struct Entry: TimelineEntry { let date: Date }

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(Entry(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [Entry(date: .now)], policy: .never))
    }
}

struct RedButtonView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content
            .widgetURL(Launch.url)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("お金の話が来た。押して確かめる")
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: "hand.raised.fill").font(.system(size: 20, weight: .black))
                    Text("お金").font(.system(size: 13, weight: .black))
                }
            }
            .modifier(Back(color: .clear))
        case .accessoryRectangular:
            HStack(spacing: 6) {
                Image(systemName: "hand.raised.fill").font(.system(size: 26, weight: .black))
                Text("お金の話が\n来た！押す").font(.system(size: 18, weight: .black)).minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .modifier(Back(color: .clear))
        default:
            VStack(spacing: family == .systemLarge ? 14 : 4) {
                Text("お金の話が")
                    .font(.system(size: family == .systemSmall ? 25 : family == .systemMedium ? 40 : 54, weight: .black))
                Text("来た！")
                    .font(.system(size: family == .systemSmall ? 40 : family == .systemMedium ? 50 : 96, weight: .black))
                Text("ここを押す")
                    .font(.system(size: family == .systemSmall ? 17 : 24, weight: .black))
                    .foregroundColor(.ink)
                    .padding(.horizontal, 12).padding(.vertical, 3)
                    .background(Capsule().fill(Color.signYellow))
            }
            .foregroundColor(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .modifier(Back(color: .signRed))
        }
    }
}

struct Back: ViewModifier {
    let color: Color
    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content.containerBackground(color, for: .widget)
        } else {
            content.background(color)
        }
    }
}

struct RedButtonWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RedButton", provider: Provider()) { _ in RedButtonView() }
            .configurationDisplayName("お金の話が来た！")
            .description("押すと、すぐに質問が始まります。いちばん大きい形がおすすめです。")
            .supportedFamilies([.systemLarge, .systemMedium, .systemSmall, .accessoryRectangular, .accessoryCircular])
            .contentMarginsDisabled()
    }
}

@available(iOS 18.0, *)
struct RedButtonControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "RedButtonControl") {
            ControlWidgetButton(action: StartIntent()) {
                Label("お金の話が来た", systemImage: "hand.raised.fill")
            }
            .tint(.red)
        }
        .displayName("お金の話が来た")
        .description("押すと、すぐに質問が始まります。")
    }
}

@main
struct MatteWidgets: WidgetBundle {
    var body: some Widget {
        RedButtonWidget()
        if #available(iOS 18.0, *) {
            RedButtonControl()
        }
    }
}
