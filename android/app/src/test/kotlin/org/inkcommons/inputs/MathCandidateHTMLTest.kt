package org.inkcommons.inputs

import org.junit.Assert.*
import org.junit.Test

class MathCandidateHTMLTest {
    @Test fun rendersMathWithoutChangingInsertionTextAndEscapesPlainText() {
        val formula = "\\frac { 1 } { x }"
        val mathml = "<math><mfrac><mn>1</mn><mi>x</mi></mfrac></math>"
        val candidate = "a < b \$" + formula + "\$"
        val html = MathCandidateHTML.page(listOf(candidate), mapOf(formula to mathml), false, 42)!!
        assertTrue(html.contains("a &lt; b"))
        assertTrue(html.contains("<mfrac>"))
        assertTrue(html.contains("/__candidate/42/0"))
        assertNull(MathCandidateHTML.page(listOf(candidate), emptyMap(), false, 42))
        assertEquals(mathml, MathCandidateHTML.content(formula, mapOf(formula to mathml), true))
    }
}
