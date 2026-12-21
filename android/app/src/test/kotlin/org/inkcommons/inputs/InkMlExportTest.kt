package org.inkcommons.inputs

import org.junit.Assert.*
import org.junit.Test
import org.xml.sax.InputSource
import java.io.StringReader
import javax.xml.parsers.DocumentBuilderFactory

class InkMlExportTest {
    @Test fun preservesOrderPointsAndOptionalPressurePerStroke() {
        val xml = InkMlExport.serialize(listOf(
            listOf(InkPoint(1.25f, -2f, 900L, null), InkPoint(3f, 4f, 901L, null)),
            listOf(InkPoint(5f, 6f, 902L, .4f), InkPoint(7f, 8f, 910L, .6f))))
        val factory = DocumentBuilderFactory.newInstance().apply { isNamespaceAware = true }
        val document = factory.newDocumentBuilder().parse(InputSource(StringReader(xml)))
        val traces = document.getElementsByTagNameNS("http://www.w3.org/2003/InkML", "trace")
        assertEquals(2, traces.length)
        assertEquals("#xyt", traces.item(0).attributes.getNamedItem("contextRef").nodeValue)
        assertEquals("1.25 -2.0 900, 3.0 4.0 901", traces.item(0).textContent)
        assertEquals("#xytf", traces.item(1).attributes.getNamedItem("contextRef").nodeValue)
        assertEquals("5.0 6.0 902 0.4, 7.0 8.0 910 0.6", traces.item(1).textContent)
        assertFalse(xml.contains("truth"))
    }

    @Test fun refusesEmptyOrIntermittentOrNonFiniteInk() {
        fun rejected(strokes: List<List<InkPoint>>) {
            try { InkMlExport.serialize(strokes); fail("Expected a rejection") } catch (_: IllegalArgumentException) { }
        }
        rejected(emptyList())
        rejected(listOf(emptyList()))
        rejected(listOf(listOf(InkPoint(1f, 2f, 1, null), InkPoint(2f, 3f, 2, .5f))))
        rejected(listOf(listOf(InkPoint(Float.NaN, 2f, 1, null))))
    }
}
