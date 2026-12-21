import AppKit
import WebKit

@main struct MathCandidateRowTests {
    static func main() {
        _ = NSApplication.shared
        let window = NSPanel(contentRect: NSRect(x: -10000, y: -10000, width: 400, height: 80), styleMask: [.nonactivatingPanel], backing: .buffered, defer: false)
        let row = MathCandidateRow(frame: NSRect(x: 0, y: 0, width: 400, height: 40))
        window.contentView?.addSubview(row)
        window.orderFrontRegardless()
        let latex = "\\frac { 1 } { x }", candidate = "word $\\frac { 1 } { x }$"
        let math = "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mfrac><mn>1</mn><mi>x</mi></mfrac></math>"
        var selected: Int?
        var mathLaidOut = false
        row.onChoose = { selected = $0 }
        precondition(row.show([candidate], mathmls: [latex: math], formulaMode: false, stale: false))
        let deadline = Date(timeIntervalSinceNow: 8)
        var requested = false
        while Date() < deadline && selected == nil {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
            if !row.isLoading && !requested {
                requested = true
                row.evaluateJavaScript("(() => { const f=document.querySelector('mfrac'); const a=f.children[0].getBoundingClientRect(), b=f.children[1].getBoundingClientRect(); return a.width > 0 && b.width > 0 && a.top < b.top; })()") { value, _ in
                    mathLaidOut = (value as? Bool) == true
                    row.evaluateJavaScript("document.querySelector('a').click()") { _, _ in }
                }
            }
        }
        precondition(selected == 0, "The rendered suggestion did not deliver its native action")
        precondition(mathLaidOut, "The fraction was not laid out vertically")
        precondition(!row.acceptsFirstResponder && !row.needsPanelToBecomeKey)
        print("Rendered MathML suggestion routes to its original candidate")
    }
}
