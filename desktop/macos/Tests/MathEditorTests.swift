import AppKit
import WebKit

@main struct MathEditorTests {
    static func main() {
        _ = NSApplication.shared
        var copiedLatex: String?
        let editor = MathEditor(resourceURL: URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true), copyLatex: { copiedLatex = $0; return true })
        var result: String?
        var resultMathML: String?
        editor.open(latex: "\\frac{1}{1+x}") { result = $0; resultMathML = $1; _ = $2; return true }
        guard let panel = NSApp.windows.first(where: { $0.title == "Edit formula" }), let web = panel.contentView as? WKWebView else {
            fatalError("No local editor window")
        }
        precondition(!panel.canBecomeKey && !web.needsPanelToBecomeKey && !web.acceptsFirstResponder, "The editor must not take keyboard focus from the input client")
        let deadline = Date(timeIntervalSinceNow: 15)
        var checked = false, probing = false, good = false
        while Date() < deadline && result == nil {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
            if !web.isLoading && !checked && !probing {
                probing = true
                web.evaluateJavaScript("document.querySelector('math-field').value === '\\\\frac{1}{1+x}' && window.mathVirtualKeyboard.visible") { value, _ in
                    probing = false
                    guard (value as? Bool) == true else { return }
                    checked = true; good = true
                    let showSource = #"""
                    (() => {
                      const box = document.querySelector('#show-source');
                      const source = document.querySelector('#latex-source');
                      const formula = document.querySelector('math-field');
                      const original = formula.value;
                      box.click();
                      const shown = !source.hidden && source.value === original;
                      box.click();
                      return shown && source.hidden && formula.value === original;
                    })()
                    """#
                    web.evaluateJavaScript(showSource) { value, _ in
                        good = good && (value as? Bool) == true && panel.isVisible
                        let probe = #"""
                        (() => {
                          const field = document.querySelector('math-field');
                          const source = document.querySelector('#latex-source');
                          const buttons = [...document.querySelectorAll('.symbols button')];
                          return buttons.length === 7 && buttons.every(button => {
                            field.value = '';
                            button.click();
                            const exact = ['\\forall', '\\exists', '\\in', '\\mathbb{R}'];
                            return field.value.length > 0 && field.errors.length === 0 &&
                              source.value === field.value &&
                              (!exact.includes(button.dataset.latex) || field.value.includes(button.dataset.latex));
                          });
                        })()
                        """#
                        web.evaluateJavaScript(probe) { value, _ in
                            good = good && (value as? Bool) == true
                            web.evaluateJavaScript("document.querySelector('math-field').value='x^2';document.querySelector('math-field').dispatchEvent(new Event('input'));document.querySelector('#copy').click();document.querySelector('#apply').click()", completionHandler: nil)
                        }
                    }
                }
            }
        }
        if !good { web.evaluateJavaScript("JSON.stringify({ready:document.readyState, defined:!!customElements.get(\"math-field\"), setter:typeof window.setFormula, value:document.querySelector(\"math-field\")?.value, keyboard:window.mathVirtualKeyboard?.visible})") { value, error in FileHandle.standardError.write(Data("DEBUG \(String(describing: value)) \(String(describing: error))\n".utf8)) }; RunLoop.current.run(until: Date(timeIntervalSinceNow: 1)) }
        precondition(good && copiedLatex == "x^2" && result == "x^2" && resultMathML?.contains("<msup>") == true, "Local MathField did not copy and return the edited formula and MathML")
        let staleEditor = MathEditor(resourceURL: URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true))
        var rejected = false
        staleEditor.open(latex: "x") { value, _, _ in if value != nil { rejected = true; return false }; return true }
        guard let stalePanel = NSApp.windows.first(where: { $0.title == "Edit formula" && $0.isVisible }), let staleWeb = stalePanel.contentView as? WKWebView else { fatalError("No second editor window") }
        let secondDeadline = Date(timeIntervalSinceNow: 15)
        var attempted = false, verified = false
        while Date() < secondDeadline && !verified {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
            if !staleWeb.isLoading && !attempted {
                staleWeb.evaluateJavaScript("typeof window.setFormula === 'function' && document.querySelector('math-field').value === 'x'") { value, _ in
                    guard (value as? Bool) == true, !attempted else { return }
                    attempted = true
                    staleWeb.evaluateJavaScript("document.querySelector('#apply').click()", completionHandler: nil)
                }
            }
            if rejected {
                staleWeb.evaluateJavaScript("document.querySelector('#status').textContent.includes('session may have changed')") { value, _ in verified = (value as? Bool) == true }
            }
        }
        precondition(rejected && verified && stalePanel.isVisible, "A changed session must keep the edited formula visible")
        stalePanel.close()
        let inkEditor = MathEditor(resourceURL: URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true))
        var inkResult: [[[String: Double]]]?
        inkEditor.open(latex: "\\frac{1}{1+x}", mode: "ink") { value, _, strokes in
            if value != nil { inkResult = strokes }
            return true
        }
        guard let inkPanel = NSApp.windows.first(where: { $0.title == "Edit formula" && $0.isVisible }), let inkWeb = inkPanel.contentView as? WKWebView else { fatalError("No handwriting editor") }
        let inkDeadline = Date(timeIntervalSinceNow: 20)
        var drawingRequested = false
        while Date() < inkDeadline && inkResult == nil {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
            if !inkWeb.isLoading && !drawingRequested {
                inkWeb.evaluateJavaScript("typeof window.setFormula === 'function' && document.querySelector('math-field').value.length > 0") { value, _ in
                    guard (value as? Bool) == true, !drawingRequested else { return }
                    drawingRequested = true
                    inkWeb.evaluateJavaScript("document.querySelector('#apply').click()", completionHandler: nil)
                }
            }
        }
        precondition((inkResult?.count ?? 0) > 1, "A formula must return separate synthetic strokes")
        inkPanel.close()
        let keyboardEditor = MathEditor(resourceURL: URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true))
        keyboardEditor.open(latex: "x") { _, _, _ in true }
        guard let keyboardPanel = NSApp.windows.first(where: { $0.title == "Edit formula" && $0.isVisible }),
              let keyboardWeb = keyboardPanel.contentView as? WKWebView else { fatalError("No keyboard editor") }
        var requested = false, delivered = false, typed = false, focusConfirmed = false, checkingFocus = false
        let keyboardDeadline = Date(timeIntervalSinceNow: 15)
        while Date() < keyboardDeadline && !typed {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
            if !keyboardWeb.isLoading && !requested {
                keyboardWeb.evaluateJavaScript("typeof window.focusFormulaForKeyboard === 'function' && document.querySelector('math-field').value === 'x'") { value, _ in
                    guard (value as? Bool) == true, !requested else { return }
                    requested = true
                    keyboardWeb.evaluateJavaScript("document.querySelector('#physical-keyboard').click()", completionHandler: nil)
                }
            }
            let responder = keyboardPanel.firstResponder as? NSView
            if requested && !focusConfirmed && !checkingFocus {
                checkingFocus = true
                keyboardWeb.evaluateJavaScript("document.querySelector('#keyboard-status').textContent === 'Physical keyboard ready.'") { value, _ in
                    checkingFocus = false; focusConfirmed = (value as? Bool) == true
                }
            }
            if requested && focusConfirmed && !delivered && keyboardPanel.isKeyWindow &&
                (responder === keyboardWeb || (responder?.isDescendant(of: keyboardWeb) ?? false)) {
                delivered = true
                let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                    windowNumber: keyboardPanel.windowNumber, context: nil, characters: "y", charactersIgnoringModifiers: "y", isARepeat: false, keyCode: 16)!
                NSApp.sendEvent(key)
            }
            if delivered {
                keyboardWeb.evaluateJavaScript("document.querySelector('math-field').value.includes('y')") { value, _ in typed = (value as? Bool) == true }
            }
        }
        if !typed {
            let metadata = "focus debug: key=\(keyboardPanel.isKeyWindow), responder=\(String(describing: keyboardPanel.firstResponder)), canBecomeKey=\(keyboardPanel.canBecomeKey)\n"
            FileHandle.standardError.write(Data(metadata.utf8))
            keyboardWeb.evaluateJavaScript("JSON.stringify({active:document.activeElement?.tagName,status:document.querySelector('#keyboard-status').textContent,fieldFocus:document.querySelector('math-field').matches(':focus')})") { value, _ in FileHandle.standardError.write(Data("focus DOM: \(String(describing: value))\n".utf8)) }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 1))
        }
        precondition(typed, "A key targeted to the key editor must reach MathLive")
        var positionBefore: Int?, positionAfter: Int?, arrowInserted = false
        keyboardWeb.evaluateJavaScript("document.querySelector('math-field').position") { value, _ in positionBefore = (value as? NSNumber)?.intValue }
        let arrowDeadline = Date(timeIntervalSinceNow: 5)
        while Date() < arrowDeadline && positionBefore == nil { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05)) }
        guard let before = positionBefore, before > 0 else { fatalError("No cursor position to test") }
        let left = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: keyboardPanel.windowNumber, context: nil, characters: "\u{f702}", charactersIgnoringModifiers: "\u{f702}", isARepeat: false, keyCode: 123)!
        NSApp.sendEvent(left)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            keyboardWeb.evaluateJavaScript("document.querySelector('math-field').position") { value, _ in positionAfter = (value as? NSNumber)?.intValue }
        }
        while Date() < arrowDeadline && positionAfter == nil { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05)) }
        precondition(positionAfter == before - 1, "Left arrow must move the MathLive caret")
        let z = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: keyboardPanel.windowNumber, context: nil, characters: "z", charactersIgnoringModifiers: "z", isARepeat: false, keyCode: 6)!
        NSApp.sendEvent(z)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            keyboardWeb.evaluateJavaScript("document.querySelector('math-field').value.includes('z')") { value, _ in arrowInserted = (value as? Bool) == true }
        }
        while Date() < arrowDeadline && !arrowInserted { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05)) }
        precondition(arrowInserted, "Typing after navigation must edit the formula")
        keyboardPanel.orderOut(nil)
        let resignDeadline = Date(timeIntervalSinceNow: 3)
        while Date() < resignDeadline && keyboardPanel.canBecomeKey { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05)) }
        precondition(!keyboardPanel.isKeyWindow && !keyboardPanel.canBecomeKey, "Physical mode must be disabled after focus loss")
        keyboardPanel.close()
        print("Local MathField editor test passed")
    }
}
