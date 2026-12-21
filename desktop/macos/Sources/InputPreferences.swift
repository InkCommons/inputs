import Foundation

final class InputPreferences {
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }
    private func bool(_ key: String, default fallback: Bool) -> Bool {
        defaults.object(forKey: key) as? Bool ?? fallback
    }
    var advance: Bool { get { bool("advance", default: false) } set { defaults.set(newValue, forKey: "advance") } }
    var preview: Bool { get { bool("preview", default: true) } set { defaults.set(newValue, forKey: "preview") } }
    var space: Bool { get { bool("space", default: true) } set { defaults.set(newValue, forKey: "space") } }
    var delay: Double {
        get { let n = defaults.double(forKey: "delay"); return [0.8, 1.2, 2.0, 3.0].contains(n) ? n : 1.2 }
        set { defaults.set(newValue, forKey: "delay") }
    }
    var paper: String { get { defaults.string(forKey: "paper") ?? "lines" } set { defaults.set(newValue, forKey: "paper") } }
}
