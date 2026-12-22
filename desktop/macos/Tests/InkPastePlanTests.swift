import Foundation

@main struct InkPastePlanTests {
    static func main() {
        precondition(InkPastePlan.classify("bonjour", outputType: "auto") == .text)
        precondition(InkPastePlan.classify("x^2", outputType: "auto") == .formula)
        precondition(InkPastePlan.classify("1/(1-x)", outputType: "auto") == .formula)
        precondition(InkPastePlan.classify("x^2", outputType: "text") == .text)
        precondition(InkPastePlan.classify("x+1", outputType: "formula") == .formula)
        precondition(InkPastePlan.classify("<?xml version='1.0'?><ink/>", outputType: "text") == .inkML)
        precondition(InkPastePlan.formulaSource("$$ x^2 $$") == " x^2 ")
        precondition(InkPastePlan.formulaSource("$x$") == "x")
        print("Paste format selection tests passed")
    }
}
