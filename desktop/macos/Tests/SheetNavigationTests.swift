import CoreGraphics

@main struct SheetNavigationTests {
    static func main() {
        func near(_ a: CGFloat?, _ b: CGFloat) -> Bool { a.map { abs($0 - b) < 0.001 } ?? false }
        precondition(SheetNavigation.automaticTarget(strokeX: 79, scrollX: 0, viewportWidth: 100) == nil)
        precondition(near(SheetNavigation.automaticTarget(strokeX: 80, scrollX: 0, viewportWidth: 100), 60))
        precondition(near(SheetNavigation.automaticTarget(strokeX: 100, scrollX: 0, viewportWidth: 100), 80))
        precondition(near(SheetNavigation.automaticTarget(strokeX: 430, scrollX: 350, viewportWidth: 100), 410))
        precondition(SheetNavigation.automaticTarget(strokeX: 80, scrollX: 0, viewportWidth: 0) == nil)
        precondition(SheetNavigation.automaticTarget(strokeX: .nan, scrollX: 0, viewportWidth: 100) == nil)
        print("SheetNavigation tests passed")
    }
}
