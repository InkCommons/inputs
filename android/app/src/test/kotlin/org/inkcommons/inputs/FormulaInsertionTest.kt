package org.inkcommons.inputs

import org.junit.Assert.assertEquals
import org.junit.Test

class FormulaInsertionTest {
    @Test fun onlyStandaloneFormulaModeReceivesTheSelectedDelimiters() {
        assertEquals("x+1", FormulaInsertion.format("x+1", "formula", "raw"))
        assertEquals("\$x+1\$", FormulaInsertion.format("x+1", "formula", "inline"))
        assertEquals("\$\$x+1\$\$", FormulaInsertion.format("x+1", "formula", "display"))
        assertEquals("text \$x\$", FormulaInsertion.format("text \$x\$", "auto", "display"))
        assertEquals("", FormulaInsertion.format("", "formula", "inline"))
        assertEquals("x", FormulaInsertion.format("x", "formula", "unknown"))
    }
}
