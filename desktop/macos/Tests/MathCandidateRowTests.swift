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
        let many = (0..<16).map { "x_\($0)" }
        let mathmls = Dictionary(uniqueKeysWithValues: many.map { ($0, math) })
        selected = nil
        precondition(row.show(many, mathmls: mathmls, formulaMode: true, stale: false))
        var allVisibleInDOM = false, requestedLater = false
        let laterDeadline = Date(timeIntervalSinceNow: 8)
        while Date() < laterDeadline && selected == nil {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
            if !row.isLoading && !requestedLater {
                requestedLater = true
                row.evaluateJavaScript("document.querySelectorAll('a').length === 16 && document.body.scrollWidth > document.body.clientWidth") { value, _ in
                    allVisibleInDOM = (value as? Bool) == true
                    func mouse(_ type: NSEvent.EventType, _ x: CGFloat) -> NSEvent {
                        NSEvent.mouseEvent(with: type, location: row.convert(NSPoint(x: x, y: 20), to: nil), modifierFlags: [], timestamp: 0,
                                           windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
                    }
                    row.mouseDown(with: mouse(.leftMouseDown, 300))
                    row.mouseDragged(with: mouse(.leftMouseDragged, 100))
                    row.mouseUp(with: mouse(.leftMouseUp, 100))
                    row.evaluateJavaScript("document.scrollingElement.scrollLeft > 0") { value, _ in
                        allVisibleInDOM = allVisibleInDOM && (value as? Bool) == true && selected == nil
                        row.evaluateJavaScript("document.querySelectorAll('a')[14].click()") { _, _ in }
                    }
                }
            }
        }
        precondition(allVisibleInDOM && selected == 14, "Later candidates must remain available and selectable (scrollable: \(allVisibleInDOM), selected: \(String(describing: selected)))")
        let system = #"\begin{cases}"# + Array(repeating: "x = 1", count: 6).joined(separator: #" \\ "#) + #"\end{cases}"#
        let markup = #"<math xmlns="http://www.w3.org/1998/Math/MathML"><mrow><mo stretchy="true">{</mo><mtable>"#
            + String(repeating: "<mtr><mtd><mi>x</mi><mo>=</mo><mn>1</mn></mtd></mtr>", count: 6)
            + "</mtable></mrow></math>"
        selected = nil
        precondition(row.show([system], mathmls: [system: markup], formulaMode: true, stale: false))
        var inspected = false
        let systemDeadline = Date(timeIntervalSinceNow: 8)
        while Date() < systemDeadline && selected == nil {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
            if !row.isLoading && !inspected {
                inspected = true
                row.evaluateJavaScript("""
                    (() => {
                      const box = document.querySelector('.system-scroll');
                      const lines = document.querySelectorAll('mtd');
                      if (!box || lines.length !== 6 || document.querySelectorAll('a').length !== 1) return false;
                      const first = lines[0].getBoundingClientRect();
                      if (first.top < 0 || first.bottom > innerHeight || first.width <= 0) return false;
                      box.scrollTop = box.scrollHeight;
                      const last = lines[5].getBoundingClientRect();
                      return box.scrollTop > 0 && last.top >= 0 && last.bottom <= innerHeight;
                    })()
                    """) { value, _ in
                    precondition(value as? Bool == true, "The first and last equations must both be reachable")
                    row.evaluateJavaScript("document.querySelector('a').click()") { _, _ in }
                }
            }
        }
        precondition(selected == 0, "The whole system is one suggestion")
        precondition(!row.acceptsFirstResponder && !row.needsPanelToBecomeKey)
        print("Rendered MathML suggestion routes to its original candidate")
    }
}
