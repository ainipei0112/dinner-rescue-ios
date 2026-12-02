import SwiftUI
import AppIntents
import WidgetKit

struct DinnerEntry: TimelineEntry {
    let date: Date
    let food: Meal?
    let category: String
    let empty: Bool
}

enum Picker {
    static var category: String { Menu.defaults.string(forKey: "category") ?? "全部" }
    static var candidates: [Meal] {
        Menu.foods().filter { category == "全部" || $0.category == category || (category == "收藏" && $0.favorite == true) }
    }
    static func entry() -> DinnerEntry {
        let pool = candidates
        let meal = pool.first {
            $0.name == Menu.defaults.string(forKey: "lastName") && $0.category == Menu.defaults.string(forKey: "lastCategory")
        }
        return DinnerEntry(date: Date(), food: meal, category: category, empty: pool.isEmpty)
    }
}

struct DrawDinner: AppIntent {
    static var title: LocalizedStringResource = "抽晚餐"
    @MainActor func perform() async throws -> some IntentResult {
        var pool = Picker.candidates
        if pool.count > 1, let previous = Picker.entry().food { pool.removeAll { $0 == previous } }
        let next = pool.randomElement()
        Menu.defaults.set(next?.name, forKey: "lastName")
        Menu.defaults.set(next?.category, forKey: "lastCategory")
        WidgetCenter.shared.reloadTimelines(ofKind: Menu.kind)
        return .result()
    }
}

struct ChooseCategory: AppIntent {
    static var title: LocalizedStringResource = "選擇餐點分類"
    @Parameter(title: "分類") var category: String
    init() {}
    init(_ category: String) { self.category = category }
    func perform() async throws -> some IntentResult {
        if Menu.categories.contains(category) { Menu.defaults.set(category, forKey: "category") }
        WidgetCenter.shared.reloadTimelines(ofKind: Menu.kind)
        return .result()
    }
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> DinnerEntry {
        DinnerEntry(date: Date(), food: Meal(category: "日式", name: "定食", emoji: "🍱"), category: "全部", empty: false)
    }
    func getSnapshot(in context: Context, completion: @escaping (DinnerEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : Picker.entry())
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<DinnerEntry>) -> Void) {
        completion(Timeline(entries: [Picker.entry()], policy: .never))
    }
}

struct WidgetFace: View {
    @Environment(\.widgetFamily) var family
    let entry: DinnerEntry
    let berry = Color(red: 0.67, green: 0.12, blue: 0.32)
    var shareURL: URL? {
        guard let name = entry.food?.name else { return nil }
        var url = URLComponents()
        url.scheme = "dinnerrescue"
        url.host = "share"
        url.queryItems = [URLQueryItem(name: "meal", value: name)]
        return url.url
    }
    var body: some View {
        VStack(spacing: 3) {
            GeometryReader { geometry in
                let size = min(geometry.size.width, geometry.size.height)
                ZStack {
                    Image("machine").resizable().scaledToFit()
                    VStack(spacing: 0) {
                        if let meal = entry.food {
                            Text("BINGO!").font(.system(size: max(8, size * 0.052), weight: .black))
                                .padding(.horizontal, 5).background(berry, in: Capsule()).foregroundStyle(.white)
                            Text(meal.emoji).font(.system(size: max(13, size * 0.12)))
                            Text(meal.name).bold().font(.system(size: max(13, size * 0.095))).minimumScaleFactor(0.55)
                        } else {
                            Text(entry.empty ? "這個分類還沒有餐點" : "肚子餓了嗎？").bold().font(.caption)
                        }
                    }.lineLimit(1).padding(3).frame(width: size * 0.63)
                        .background(.background, in: RoundedRectangle(cornerRadius: 9))
                        .id(entry.food?.name).transition(.scale.combined(with: .opacity))
                }.frame(width: size, height: size).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            HStack(spacing: 6) {
                if let shareURL {
                    Link(destination: shareURL) { Image(systemName: "square.and.arrow.up").frame(minWidth: 32, minHeight: 29) }
                        .accessibilityLabel("分享餐點")
                }
                Button(intent: DrawDinner()) {
                    Text(entry.food == nil ? "開飯囉！" : "再抽一次").bold().frame(maxWidth: .infinity)
                }.buttonStyle(.borderedProminent).tint(berry)
            }.font(.caption)
            if family == .systemLarge {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 4), spacing: 2) {
                    ForEach(Menu.categories, id: \.self) { category in
                        Button(intent: ChooseCategory(category)) {
                            Text(category).font(.caption2).frame(maxWidth: .infinity)
                        }.buttonStyle(.bordered).tint(category == entry.category ? berry : .secondary)
                    }
                }
            }
        }.foregroundStyle(berry).padding(6)
            .containerBackground(for: .widget) {
                LinearGradient(colors: [Color(red: 1, green: 0.89, blue: 0.87), Color(red: 1, green: 0.96, blue: 0.89)],
                               startPoint: .top, endPoint: .bottom)
            }
            .widgetURL(family == .systemSmall ? shareURL : nil)
    }
}

@main
struct DinnerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Menu.kind, provider: Provider()) { WidgetFace(entry: $0) }
            .configurationDisplayName("晚餐救星")
            .description("抽晚餐，分享今天的餐點。")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
            .contentMarginsDisabled()
    }
}
