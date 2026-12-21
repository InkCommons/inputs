package org.inkcommons.inputs

internal object FormulaInsertion {
    fun format(text: String, outputType: String, delimiters: String): String {
        if (outputType != "formula" || text.isEmpty()) return text
        return when (delimiters) {
            "inline" -> "\$$text\$"
            "display" -> "\$\$$text\$\$"
            else -> text
        }
    }
}
