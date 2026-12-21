package org.inkcommons.inputs

/** MathML has already passed the engine's allowlist. Text is escaped separately. */
internal object MathCandidateHTML {
    private fun escape(s: String) = s.replace("&", "&amp;").replace("<", "&lt;")
        .replace(">", "&gt;").replace("\"", "&quot;")

    fun content(candidate: String, mathml: Map<String, String>, formulaMode: Boolean): String? {
        if (formulaMode && mathml.containsKey(candidate)) return mathml[candidate]
        val parts = candidate.split('$')
        if (parts.size < 3 || parts.size % 2 != 1) return null
        return parts.mapIndexed { index, part ->
            if (index % 2 == 0) escape(part) else mathml[part] ?: return null
        }.joinToString("")
    }

    fun page(values: List<String>, mathml: Map<String, String>, formulaMode: Boolean, serial: Int): String? {
        val rendered = values.map { content(it, mathml, formulaMode) }
        if (rendered.none { it != null }) return null
        val links = values.mapIndexed { index, value ->
            "<a href=\"https://inputs.inkcommons.invalid/__candidate/$serial/$index\" aria-label=\"${escape(value)}\" class=\"${if (index == 0) "best" else ""}\">${rendered[index] ?: escape(value)}</a>"
        }.joinToString("")
        return """<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'"><style>html,body{margin:0;background:#17191b;color:white;height:100%;font:13px sans-serif}body{display:flex;align-items:center;gap:4px;overflow-x:auto;white-space:nowrap}a{display:inline-flex;align-items:center;flex:none;height:34px;padding:0 7px;border:1px solid #888;border-radius:6px;color:#fff;background:#303438;text-decoration:none}a.best{background:#f5eee4;color:#181818;font-weight:bold}math{font-size:16px}</style>$links"""
    }
}
