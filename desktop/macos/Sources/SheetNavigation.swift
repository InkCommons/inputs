import CoreGraphics

enum SheetNavigation {
    /// Keep the end of the last stroke near the start, with some preceding ink visible.
    static func automaticTarget(strokeX: CGFloat, scrollX: CGFloat, viewportWidth: CGFloat) -> CGFloat? {
        guard strokeX.isFinite, scrollX.isFinite, viewportWidth.isFinite,
              strokeX >= 0, scrollX >= 0, viewportWidth > 0 else { return nil }
        let visibleX = strokeX - scrollX
        guard visibleX >= viewportWidth * 0.8 else { return nil }
        let shift = min(viewportWidth * 0.8, max(0, visibleX - viewportWidth * 0.2))
        return scrollX + shift
    }
}
