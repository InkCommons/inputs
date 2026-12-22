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
    var rememberWindow: Bool { get { bool("rememberWindow", default: true) } set { defaults.set(newValue, forKey: "rememberWindow") } }
    var renderMath: Bool { get { bool("renderMath", default: true) } set { defaults.set(newValue, forKey: "renderMath") } }
    var eraserOneShot: Bool { get { bool("eraserOneShot", default: false) } set { defaults.set(newValue, forKey: "eraserOneShot") } }
    var scratchOutGesture: Bool { get { bool("scratchOutGesture", default: true) } set { defaults.set(newValue, forKey: "scratchOutGesture") } }
    var spacingGestures: Set<InkEditingGestures.Spacing> {
        // Preserve the old caret and bridge setting. A vertical bar needs explicit opt-in.
        let legacy = bool("spacingGesture", default: false)
        return Set(InkEditingGestures.Spacing.allCases.filter { gesture in
            bool("spacingGesture." + gesture.rawValue, default: gesture != .space && legacy)
        })
    }
    func toggleSpacingGesture(_ gesture: InkEditingGestures.Spacing) {
        defaults.set(!spacingGestures.contains(gesture), forKey: "spacingGesture." + gesture.rawValue)
    }
    var lassoGesture: Bool { get { bool("lassoGesture", default: true) } set { defaults.set(newValue, forKey: "lassoGesture") } }
    var suggestionSize: Int {
        get { let n = defaults.integer(forKey: "suggestionSize"); return [0, 1, 2].contains(n) ? n : 0 }
        set { defaults.set(newValue, forKey: "suggestionSize") }
    }
    var mathEditorReturn: String {
        get { let value = defaults.string(forKey: "mathEditorReturn") ?? "suggestions"; return ["suggestions", "ink"].contains(value) ? value : "suggestions" }
        set { defaults.set(newValue, forKey: "mathEditorReturn") }
    }
    var formulaDelimiters: String {
        get { let value = defaults.string(forKey: "formulaDelimiters") ?? "raw"; return ["raw", "inline", "display"].contains(value) ? value : "raw" }
        set { defaults.set(newValue, forKey: "formulaDelimiters") }
    }
    var windowFrame: String? { get { defaults.string(forKey: "windowFrame") } set { defaults.set(newValue, forKey: "windowFrame") } }
    var outputType: String {
        get { let value = defaults.string(forKey: "outputType") ?? "auto"; return ["auto", "text", "number", "alphanumeric", "inline-math", "formula"].contains(value) ? value : "auto" }
        set { defaults.set(newValue, forKey: "outputType") }
    }
    var delay: Double {
        get { let n = defaults.double(forKey: "delay"); return [0.8, 1.2, 2.0, 3.0].contains(n) ? n : 1.2 }
        set { defaults.set(newValue, forKey: "delay") }
    }
    var paper: String { get { defaults.string(forKey: "paper") ?? "lines" } set { defaults.set(newValue, forKey: "paper") } }
    var guideSize: Int {
        get { let n = defaults.integer(forKey: "guideSize"); return [16, 30, 48].contains(n) ? n : 30 }
        set { defaults.set(newValue, forKey: "guideSize") }
    }
}
