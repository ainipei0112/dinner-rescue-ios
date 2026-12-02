import Foundation
import WidgetKit

struct Meal: Codable, Hashable {
    let category: String
    let name: String
    let emoji: String
    var favorite: Bool?
}

enum Menu {
    static let site = URL(string: "https://dinner-rescue.ainipei0112.workers.dev/")!
    static let kind = "DinnerRescue"
    static let defaults: UserDefaults = {
        let group = Bundle.main.object(forInfoDictionaryKey: "DinnerGroup") as! String
        // AltStore adds the signing team's suffix when registering a shared container.
        let signedGroups = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []
        let identifier = signedGroups.first { $0.contains(group) } ?? group
        return UserDefaults(suiteName: identifier)!
    }()
    static let categories = ["全部", "中式", "日式", "韓式", "美式", "其他", "收藏"]

    static func foods() -> [Meal] {
        if let data = defaults.data(forKey: "menu"), let items = try? JSONDecoder().decode([Meal].self, from: data) { return items }
        guard let url = Bundle.main.url(forResource: "catalog", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Meal].self, from: data)) ?? []
    }

    static func save(_ meals: [Meal]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = try encoder.encode(meals)
        if defaults.data(forKey: "menu") != data {
            defaults.set(data, forKey: "menu")
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
        }
    }
}

