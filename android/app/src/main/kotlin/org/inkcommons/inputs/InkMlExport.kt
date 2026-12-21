package org.inkcommons.inputs

/** A new, unlabelled InkML document. Coordinates stay in the captured dp units. */
internal object InkMlExport {
    fun serialize(strokes: List<List<InkPoint>>): String {
        require(strokes.isNotEmpty()) { "No ink to export" }
        for (stroke in strokes) {
            require(stroke.isNotEmpty()) { "An empty stroke cannot be exported" }
            val hasPressure = stroke.first().pressure != null
            require(stroke.all { it.x.isFinite() && it.y.isFinite() && (it.pressure == null || it.pressure.isFinite()) }) { "Non-finite point" }
            require(stroke.all { (it.pressure != null) == hasPressure }) { "Intermittent pressure cannot be represented without changing the stroke" }
        }
        fun format(id: String, pressure: Boolean): String = buildString {
            append("    <context xml:id=\"").append(id).append("\"><traceFormat>")
            append("<channel name=\"X\" type=\"decimal\"/><channel name=\"Y\" type=\"decimal\"/>")
            append("<channel name=\"T\" type=\"decimal\" units=\"ms\"/>")
            if (pressure) append("<channel name=\"F\" type=\"decimal\"/>")
            append("</traceFormat></context>\n")
        }
        return buildString {
            append("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<ink xmlns=\"http://www.w3.org/2003/InkML\">\n")
            append("  <definitions>\n"); append(format("xyt", false)); append(format("xytf", true)); append("  </definitions>\n")
            strokes.forEachIndexed { index, stroke ->
                val pressure = stroke.first().pressure != null
                append("  <trace xml:id=\"t").append(index).append("\" contextRef=\"#").append(if (pressure) "xytf" else "xyt").append("\">")
                stroke.forEachIndexed { pointIndex, point ->
                    if (pointIndex != 0) append(", ")
                    append(point.x).append(' ').append(point.y).append(' ').append(point.time)
                    if (pressure) append(' ').append(point.pressure!!)
                }
                append("</trace>\n")
            }
            append("</ink>\n")
        }
    }
}
