package org.inkcommons.inputs

import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

internal object SheetNavigation {
    /** Keep the end of the last stroke near the start, with some preceding ink visible. */
    fun automaticTarget(strokeX: Float, scrollX: Int, viewportWidth: Int): Int? {
        if (!strokeX.isFinite() || strokeX < 0 || scrollX < 0 || viewportWidth <= 0) return null
        val visibleX = strokeX - scrollX
        if (visibleX < viewportWidth * 0.8f) return null
        val shift = min(viewportWidth * 0.8f, max(0f, visibleX - viewportWidth * 0.2f))
        return scrollX + shift.roundToInt()
    }
}
