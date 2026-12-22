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
        selected = nil
        let clickPoint = row.convert(NSPoint(x: 20, y: 20), to: nil)
        func clickEvent(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: clickPoint, modifierFlags: [], timestamp: 0,
                               windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
        }
        row.mouseDown(with: clickEvent(.leftMouseDown)); row.mouseUp(with: clickEvent(.leftMouseUp))
        let clickDeadline = Date(timeIntervalSinceNow: 3)
        while Date() < clickDeadline && selected == nil { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1)) }
        precondition(selected == 0, "A click on a rendered suggestion must still select it")
        selected = nil
        var edited: Int?
        row.onEdit = { edited = $0 }
        row.mouseDown(with: clickEvent(.leftMouseDown))
        let holdDeadline = Date(timeIntervalSinceNow: 2)
        while Date() < holdDeadline && edited == nil { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1)) }
        row.mouseUp(with: clickEvent(.leftMouseUp))
        precondition(edited == 0 && selected == nil, "Holding rendered math must edit without inserting")
        edited = nil
        row.mouseDown(with: clickEvent(.leftMouseDown))
        precondition(row.show(["x"], mathmls: ["x": math], formulaMode: true, stale: false))
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.8))
        row.mouseUp(with: clickEvent(.leftMouseUp))
        precondition(edited == nil && selected == nil, "Refreshing the row cancels an active press")
        precondition(!row.acceptsFirstResponder && !row.needsPanelToBecomeKey)
        print("Rendered MathML suggestion routes to its original candidate")
    }
}
