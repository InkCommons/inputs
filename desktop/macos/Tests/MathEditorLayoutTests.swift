import AppKit
import WebKit

@main struct MathEditorLayoutTests {
    static func main() {
        _ = NSApplication.shared
        let editor = MathEditor(resourceURL: URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true))
        editor.open(latex: "x^2") { _, _, _ in true }
        guard let panel = NSApp.windows.first(where: { $0.title == "Edit formula" && $0.isVisible }),
              let web = panel.contentView as? WKWebView else { fatalError("No editor") }
        func evaluate(_ script: String) -> Any? {
            var finished = false, result: Any?
            web.evaluateJavaScript(script) { value, _ in result = value; finished = true }
            let deadline = Date().addingTimeInterval(5)
            while !finished && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
            return result
        }
        let deadline = Date().addingTimeInterval(15)
        while Date() < deadline && (evaluate("typeof window.setFormula === 'function' && window.mathVirtualKeyboard.visible") as? Bool) != true {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        func measure() -> [String: NSNumber] {
            RunLoop.current.run(until: Date().addingTimeInterval(0.6))
            let script = #"""
            (() => {
              const keyboard = window.mathVirtualKeyboard.boundingRect;
              const actions = document.querySelector('.buttons').getBoundingClientRect();
              return { width: document.documentElement.clientWidth, keyboardWidth: keyboard.width,
                keyboardHeight: keyboard.height, keyboardTop: keyboard.top, actionTop: actions.top, actionBottom: actions.bottom,
                scrollY: window.scrollY, sourceTop: document.querySelector('#latex-source').getBoundingClientRect().top,
                sourceBottom: document.querySelector('#latex-source').getBoundingClientRect().bottom,
                sourceVisible: document.querySelector('#latex-source').hidden ? 0 : 1 };
            })()
            """#
            guard let result = evaluate(script) as? [String: NSNumber] else { fatalError("No layout metrics") }
            return result
        }
        func number(_ values: [String: NSNumber], _ key: String) -> Double { values[key]!.doubleValue }
        for size in [NSSize(width: 750, height: 600), NSSize(width: 600, height: 450)] {
            panel.setContentSize(size)
            _ = evaluate("document.querySelector('#show-source').checked && document.querySelector('#show-source').click()")
            let hidden = measure()
            _ = evaluate("document.querySelector('#show-source').click()")
            let visible = measure()
            _ = evaluate("document.querySelector('#show-source').click()")
            let hiddenAgain = measure()
            precondition(number(hidden, "sourceVisible") == 0 && number(visible, "sourceVisible") == 1 && number(hiddenAgain, "sourceVisible") == 0)
            precondition(abs(number(hiddenAgain, "scrollY") - number(hidden, "scrollY")) < 1, "Closing the source must restore the prior viewport")
            precondition(number(hidden, "keyboardHeight") > 0, "Math keyboard must be visible")
            precondition(number(visible, "sourceTop") >= 0 && number(visible, "sourceBottom") <= number(visible, "actionTop") + 1, "Source must not be hidden behind the action bar")
            for other in [visible, hiddenAgain] {
                precondition(abs(number(hidden, "width") - number(other, "width")) < 1, "Source toggle must not change viewport width")
                precondition(abs(number(hidden, "keyboardWidth") - number(other, "keyboardWidth")) < 1, "Math keyboard width must stay stable")
                precondition(abs(number(hidden, "keyboardHeight") - number(other, "keyboardHeight")) < 1, "Math keyboard height must stay stable")
                precondition(number(other, "actionBottom") <= number(other, "keyboardTop") + 1, "Actions must remain above the keyboard")
            }
            precondition(number(hidden, "actionBottom") <= number(hidden, "keyboardTop") + 1)
        }
        _ = evaluate("window.mathVirtualKeyboard.hide()")
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        let hiddenKeyboard = evaluate("!window.mathVirtualKeyboard.visible && document.querySelector('.buttons').getBoundingClientRect().bottom <= innerHeight") as? Bool
        precondition(hiddenKeyboard == true, "Actions must remain visible when the math keyboard is hidden")
        panel.close()
        print("Math editor source toggle and keyboard layout tests passed")
    }
}
