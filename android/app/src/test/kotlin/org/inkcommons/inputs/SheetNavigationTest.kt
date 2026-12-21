package org.inkcommons.inputs

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class SheetNavigationTest {
    @Test fun automaticMoveKeepsSomePreviousInkVisible() {
        assertNull(SheetNavigation.automaticTarget(79f, 0, 100))
        assertEquals(60, SheetNavigation.automaticTarget(80f, 0, 100))
        assertEquals(80, SheetNavigation.automaticTarget(100f, 0, 100))
        assertEquals(410, SheetNavigation.automaticTarget(430f, 350, 100))
    }

    @Test fun invalidGeometryNeverMovesTheSheet() {
        assertNull(SheetNavigation.automaticTarget(Float.NaN, 0, 100))
        assertNull(SheetNavigation.automaticTarget(80f, 0, 0))
        assertNull(SheetNavigation.automaticTarget(80f, -1, 100))
    }
}
