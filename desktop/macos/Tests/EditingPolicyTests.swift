import Foundation

@main struct EditingPolicyTests {
    static func main() {
        func candidate(_ text: String, _ enabled: Bool, _ selection: NSRange, _ length: Int) -> String {
            EditingPolicy.candidate(text, appendSpace: enabled, selection: selection, documentLength: length)
        }
        precondition(candidate("bonjour", true, NSRange(location: 0, length: 0), 0) == "bonjour ")
        precondition(candidate("l’été", true, NSRange(location: 5, length: 0), 5) == "l’été ")
        precondition(candidate("hello world", true, NSRange(location: 0, length: 0), 0) == "hello world")
        precondition(candidate("word", true, NSRange(location: 2, length: 0), 4) == "word")
        precondition(candidate("word", true, NSRange(location: 0, length: 2), 2) == "word")
        precondition(candidate("word", true, NSRange(location: NSNotFound, length: 0), NSNotFound) == "word")
        precondition(candidate("word", true, NSRange(location: 0, length: 0), NSNotFound) == "word")
        precondition(candidate("word", false, NSRange(location: 0, length: 0), 0) == "word")
        precondition(EditingPolicy.formula("x+1", outputType: "formula", delimiters: "raw") == "x+1")
        precondition(EditingPolicy.formula("x+1", outputType: "formula", delimiters: "inline") == "$x+1$")
        precondition(EditingPolicy.formula("x+1", outputType: "formula", delimiters: "display") == "$$x+1$$")
        precondition(EditingPolicy.formula("text $x$", outputType: "auto", delimiters: "display") == "text $x$")
        precondition(EditingPolicy.formula("", outputType: "formula", delimiters: "inline") == "")
        let system = #"\begin{cases}x = 1 \\ y = 2\end{cases}"#
        let display = EditingPolicy.formula(system, outputType: "formula", delimiters: "display")
        precondition(display == "$$" + system + "$$")
        precondition(candidate(display, true, NSRange(location: 0, length: 0), 0) == display)
        let combined = "ae\u{301}"
        precondition(EditingPolicy.backspaceRange(selection: NSRange(location: 3, length: 0), preceding: combined, precedingStart: 0) == NSRange(location: 1, length: 2))
        precondition(EditingPolicy.backspaceRange(selection: NSRange(location: 1, length: 2), preceding: "", precedingStart: 0) == NSRange(location: 1, length: 2))
        precondition(EditingPolicy.backspaceRange(selection: NSRange(location: 3, length: 0), preceding: "a👩", precedingStart: 0) == NSRange(location: 1, length: 2))
        precondition(EditingPolicy.backspaceRange(selection: NSRange(location: 9, length: 0), preceding: "a", precedingStart: 8) == nil)
        print("EditingPolicy tests passed")
    }
}
