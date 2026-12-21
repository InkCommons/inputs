package org.inkcommons.inputs

import android.content.Context
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.ColorDrawable
import android.icu.text.BreakIterator
import android.inputmethodservice.InputMethodService
import android.os.Handler
import android.os.Looper
import android.text.InputType
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection
import android.view.inputmethod.InputMethodManager
import android.webkit.WebView
import android.widget.Button
import android.widget.CheckBox
import android.widget.FrameLayout
import android.widget.HorizontalScrollView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Spinner
import android.widget.ArrayAdapter
import android.widget.TextView
import android.widget.Toast
import java.util.Locale
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min

/** Native Kotlin handwriting input view backed by the local Wasm recognizer. */
class InkInputMethod : InputMethodService() {
    private data class PaperChoice(val id: String, val label: String) { override fun toString(): String = label }
    private val handler = Handler(Looper.getMainLooper())
    private val document = InkDocument()
    private var engine: RecognitionEngine? = null
    private var web: WebView? = null
    private var ink: InkView? = null
    private var sheet: HorizontalScrollView? = null
    private var normal: View? = null
    private var sensitivePanel: View? = null
    private var settingsPanel: View? = null
    private var candidates: LinearLayout? = null
    private var readButton: TextView? = null
    private var previewTask: Runnable? = null
    private var revision = 0
    private var lastResultRevision = -1
    private var errorRevision = -1
    private var sensitive = false
    private var pageWidth = 1800
    private var paperSerial = 0
    private var catalogue: List<PaperChoice> = emptyList()
    private val prefs by lazy { getSharedPreferences("input-preferences", Context.MODE_PRIVATE) }
    private val landscape get() = resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
    private fun dp(value: Int): Int = (value * resources.displayMetrics.density + 0.5f).toInt()

    override fun onEvaluateFullscreenMode(): Boolean = false

    override fun onCreateInputView(): View {
        val previousScroll = sheet?.scrollX ?: 0
        previewTask?.let(handler::removeCallbacks)
        engine?.stop()
        destroyEngineView()
        revision++
        lastResultRevision = -1
        val targetHeight = dp(if (landscape) 275 else 400)
        val root = object : FrameLayout(this) {
            override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
                val mode = View.MeasureSpec.getMode(heightMeasureSpec)
                val available = View.MeasureSpec.getSize(heightMeasureSpec)
                val height = if (mode == View.MeasureSpec.UNSPECIFIED) targetHeight else min(targetHeight, available)
                super.onMeasure(widthMeasureSpec, View.MeasureSpec.makeMeasureSpec(height, View.MeasureSpec.EXACTLY))
            }
        }.apply {
            setBackgroundColor(Color.rgb(23, 25, 27))
            layoutParams = FrameLayout.LayoutParams(-1, targetHeight)
        }
        val normalView = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(4), dp(4), dp(4), dp(if (landscape) 4 else 56))
        }
        normal = normalView
        root.addView(normalView, FrameLayout.LayoutParams(-1, -1))
        val nav = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
        nav.addView(action("← Back", "Move back") { moveSheet(-1) })
        nav.addView(action("Continue →", "Continue writing") { moveSheet(1) })
        nav.addView(View(this), LinearLayout.LayoutParams(0, 1, 1f))
        nav.addView(action("⌫", "Delete previous character") { deletePrevious() })
        nav.addView(action("⚙", "Settings") { showSettings(true) })
        normalView.addView(nav, LinearLayout.LayoutParams(-1, dp(40)))

        val suggestions = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
        candidates = suggestions
        val suggestionScroll = HorizontalScrollView(this).apply {
            isHorizontalScrollBarEnabled = false
            addView(suggestions, FrameLayout.LayoutParams(-2, -1))
        }
        val drawing = InkView(this, document).apply {
            minimumHeight = dp(if (landscape) 120 else 170)
            paper = prefs.getString("paper", "lines") ?: "lines"
            onInkChanged = { inkChanged() }
            onStrokeEnded = { x ->
                if (prefs.getBoolean("advance", false)) maybeAdvance(x)
                schedulePreview()
            }
        }
        ink = drawing
        val drawingScroll = HorizontalScrollView(this).apply {
            isHorizontalScrollBarEnabled = true
            isFillViewport = false
            addView(drawing, FrameLayout.LayoutParams(dp(pageWidth), -1))
        }
        drawing.addOnLayoutChangeListener { _, left, top, right, bottom, oldLeft, oldTop, oldRight, oldBottom ->
            if (right - left != oldRight - oldLeft || bottom - top != oldBottom - oldTop) refreshPaper()
        }
        sheet = drawingScroll
        drawingScroll.post { drawingScroll.scrollTo(previousScroll, 0) }
        val buttons = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
        buttons.addView(action("Undo stroke", "Undo last stroke") { ink?.undo() })
        buttons.addView(action("Clear ink", "Clear all ink") { clearInk() })
        buttons.addView(View(this), LinearLayout.LayoutParams(0, 1, 1f))
        val recognize = action("Recognize", "Recognize handwriting") { requestRecognition() }
        readButton = recognize
        buttons.addView(recognize)

        if (landscape) {
            val row = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
            row.addView(drawingScroll, LinearLayout.LayoutParams(0, -1, 3f))
            row.addView(suggestionScroll, LinearLayout.LayoutParams(0, -1, 2f))
            normalView.addView(row, LinearLayout.LayoutParams(-1, 0, 1f))
        } else {
            // A fixed suggestion row keeps the writing surface stationary.
            normalView.addView(suggestionScroll, LinearLayout.LayoutParams(-1, dp(40)))
            normalView.addView(drawingScroll, LinearLayout.LayoutParams(-1, 0, 1f))
        }
        normalView.addView(buttons, LinearLayout.LayoutParams(-1, dp(40)))
        val spaceRow = FrameLayout(this)
        spaceRow.addView(action("Space", "Insert a space") { insertSpace() },
            FrameLayout.LayoutParams(dp(220), -1, Gravity.CENTER))
        normalView.addView(spaceRow, LinearLayout.LayoutParams(-1, dp(40)))

        val fallback = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(12), dp(12), dp(12), dp(32))
            addView(TextView(context).apply { setTextColor(Color.WHITE); text = "Use another keyboard for password fields." })
            addView(Button(context).apply { text = "Choose another keyboard"; setOnClickListener { showKeyboardPicker() } })
        }
        sensitivePanel = fallback
        root.addView(fallback, FrameLayout.LayoutParams(-1, -1))
        settingsPanel = makeSettings().also { root.addView(it, FrameLayout.LayoutParams(-1, -1)) }

        val hiddenWeb = WebView(this).apply { visibility = View.INVISIBLE }
        web = hiddenWeb
        root.addView(hiddenWeb, FrameLayout.LayoutParams(1, 1))
        engine = RecognitionEngine(hiddenWeb, { ready, error ->
            readButton?.isEnabled = ready
            if (error != null) notifyUser(error)
            if (ready) schedulePreview()
        }, { requestRevision, result, error ->
            if (requestRevision == revision && !sensitive && ink?.isDrawing == false) {
                if (error != null) { errorRevision = revision; notifyUser(error) }
                else showCandidates(requestRevision, result.orEmpty())
            }
            schedulePreview()
        }, { legacy ->
            migratePreferences(legacy)
            loadPaperCatalogue()
            refreshPaper()
        }).also { it.start() }
        readButton?.isEnabled = false
        updateField()
        return root
    }

    private fun action(label: String, description: String, click: () -> Unit): TextView = TextView(this).apply {
        text = label
        contentDescription = description
        textSize = 13f
        setTextColor(Color.rgb(245, 238, 228))
        gravity = Gravity.CENTER
        val horizontal = dp(7)
        setPadding(horizontal, 0, horizontal, 0)
        background = GradientDrawable().apply {
            setColor(Color.rgb(48, 52, 56)); cornerRadius = dp(6).toFloat(); setStroke(dp(1), Color.GRAY)
        }
        isClickable = true
        isFocusable = true
        setOnClickListener { click() }
        layoutParams = LinearLayout.LayoutParams(-2, -1).apply { marginEnd = dp(4) }
    }

    private fun makeSettings(): View {
        val inner = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(12), dp(8), dp(12), dp(80))
            setBackgroundColor(Color.rgb(36, 39, 41))
        }
        val header = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
        header.addView(TextView(this).apply {
            text = "Settings"; setTextColor(Color.WHITE); textSize = 18f; setTypeface(null, Typeface.BOLD)
        }, LinearLayout.LayoutParams(0, -2, 1f))
        header.addView(Button(this).apply { text = "Switch"; setOnClickListener { showKeyboardPicker() } })
        header.addView(Button(this).apply { text = "Done"; setOnClickListener { showSettings(false) } })
        inner.addView(header)
        fun check(label: String, key: String, default: Boolean) {
            inner.addView(CheckBox(this).apply {
                text = label; setTextColor(Color.WHITE); isChecked = prefs.getBoolean(key, default)
                setOnCheckedChangeListener { _, checked -> prefs.edit().putBoolean(key, checked).apply(); schedulePreview() }
            })
        }
        check("Advance sheet after writing near the edge", "advance", false)
        check("Recognize after a pause", "preview", true)
        check("Add a space after a single word", "space", true)
        inner.addView(TextView(this).apply { text = "Paper"; setTextColor(Color.WHITE) })
        val common = listOf(
            PaperChoice("plain", "Plain"), PaperChoice("baseline", "Baseline"),
            PaperChoice("lines", "Writing lines"), PaperChoice("grid", "Grid"),
            PaperChoice("fr-seyes-2", "Seyès ruling"),
        )
        val selectedPaper = prefs.getString("paper", "lines") ?: "lines"
        val papers = (common + catalogue.filter { it.id !in common.map(PaperChoice::id) }).toMutableList()
        if (papers.none { it.id == selectedPaper }) papers.add(PaperChoice(selectedPaper, selectedPaper))
        inner.addView(Spinner(this).apply {
            adapter = darkSpinnerAdapter(papers)
            setPopupBackgroundDrawable(ColorDrawable(Color.rgb(36, 39, 41)))
            setSelection(papers.indexOfFirst { it.id == selectedPaper }.coerceAtLeast(0))
            onItemSelectedListener = object : android.widget.AdapterView.OnItemSelectedListener {
                override fun onNothingSelected(parent: android.widget.AdapterView<*>?) = Unit
                override fun onItemSelected(parent: android.widget.AdapterView<*>?, view: View?, position: Int, id: Long) {
                    prefs.edit().putString("paper", papers[position].id).apply()
                    refreshPaper()
                }
            }
        })
        inner.addView(TextView(this).apply { text = "Pause before recognition"; setTextColor(Color.WHITE) })
        val delays = listOf(800, 1200, 2000, 3000)
        inner.addView(Spinner(this).apply {
            adapter = darkSpinnerAdapter(listOf("0.8 seconds", "1.2 seconds", "2 seconds", "3 seconds"))
            setPopupBackgroundDrawable(ColorDrawable(Color.rgb(36, 39, 41)))
            setSelection(delays.indexOf(prefs.getInt("delay", 1200)).coerceAtLeast(0))
            onItemSelectedListener = object : android.widget.AdapterView.OnItemSelectedListener {
                override fun onNothingSelected(parent: android.widget.AdapterView<*>?) = Unit
                override fun onItemSelected(parent: android.widget.AdapterView<*>?, view: View?, position: Int, id: Long) {
                    prefs.edit().putInt("delay", delays[position]).apply(); schedulePreview()
                }
            }
        })
        return ScrollView(this).apply { addView(inner); visibility = View.GONE }
    }

    private fun <T> darkSpinnerAdapter(items: List<T>): ArrayAdapter<T> =
        object : ArrayAdapter<T>(this, android.R.layout.simple_spinner_dropdown_item, items) {
            override fun getView(position: Int, convertView: View?, parent: ViewGroup): View =
                super.getView(position, convertView, parent).also { (it as TextView).setTextColor(Color.WHITE) }
            override fun getDropDownView(position: Int, convertView: View?, parent: ViewGroup): View =
                super.getDropDownView(position, convertView, parent).also { (it as TextView).setTextColor(Color.WHITE) }
        }

    private fun showSettings(show: Boolean) {
        if (show) {
            val old = settingsPanel
            val parent = old?.parent as? FrameLayout
            if (old != null && parent != null) {
                parent.removeView(old)
                settingsPanel = makeSettings().also { parent.addView(it, FrameLayout.LayoutParams(-1, -1)) }
            }
        }
        settingsPanel?.visibility = if (show && !sensitive) View.VISIBLE else View.GONE
        normal?.visibility = if (show || sensitive) View.GONE else View.VISIBLE
    }

    private fun migratePreferences(legacy: org.json.JSONObject?) {
        if (prefs.getBoolean("migrated", false)) return
        val edit = prefs.edit()
        if (legacy != null) {
            for ((old, key) in listOf("advance" to "advance", "preview" to "preview", "spaceAfterWord" to "space")) {
                if (!prefs.contains(key) && legacy.opt(old) is Boolean) edit.putBoolean(key, legacy.getBoolean(old))
            }
            val delay = legacy.optString("delay").toIntOrNull()
            if (!prefs.contains("delay") && delay in listOf(800, 1200, 2000, 3000)) edit.putInt("delay", delay!!)
        }
        edit.putBoolean("migrated", true).apply()
        schedulePreview()
    }

    private fun loadPaperCatalogue() {
        engine?.papers { entries ->
            if (entries == null) return@papers
            val choices = mutableListOf<PaperChoice>()
            for (i in 0 until entries.length()) {
                val entry = entries.optJSONObject(i) ?: continue
                val id = entry.optString("id")
                val name = entry.optString("name")
                val region = entry.optString("region")
                val level = entry.optString("level")
                if (id.isNotEmpty() && name.isNotEmpty()) choices.add(PaperChoice(id, "$region · $name — $level"))
            }
            catalogue = choices
        }
    }

    private fun refreshPaper() {
        val drawing = ink ?: return
        val id = prefs.getString("paper", "lines") ?: "lines"
        drawing.paper = id
        val serial = ++paperSerial
        if (id in setOf("plain", "baseline", "lines", "grid")) return
        val density = resources.displayMetrics.density
        val width = (drawing.width / density).toInt()
        val height = (drawing.height / density).toInt()
        if (width <= 0 || height <= 0) return
        engine?.paperGeometry(id, width, height) { geometry ->
            if (serial != paperSerial || drawing !== ink || prefs.getString("paper", "lines") != id || geometry == null) return@paperGeometry
            try { drawing.applyPaper(PaperGeometry.fromJson(geometry)) }
            catch (_: Exception) { notifyUser("Could not display this paper") }
        }
    }

    override fun onStartInput(info: EditorInfo, restarting: Boolean) {
        super.onStartInput(info, restarting)
        val variation = info.inputType and (InputType.TYPE_MASK_CLASS or InputType.TYPE_MASK_VARIATION)
        sensitive = variation == (InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD) ||
            variation == (InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD) ||
            variation == (InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD) ||
            variation == (InputType.TYPE_CLASS_NUMBER or InputType.TYPE_NUMBER_VARIATION_PASSWORD)
        if (!restarting) clearInk(force = true)
        engine?.start()
        updateField()
    }

    private fun updateField() {
        settingsPanel?.visibility = View.GONE
        normal?.visibility = if (sensitive) View.GONE else View.VISIBLE
        sensitivePanel?.visibility = if (sensitive) View.VISIBLE else View.GONE
    }

    private fun showKeyboardPicker() = (getSystemService(INPUT_METHOD_SERVICE) as InputMethodManager).showInputMethodPicker()
    private fun notifyUser(text: String) = Toast.makeText(this, text, Toast.LENGTH_SHORT).show()

    private fun moveSheet(direction: Int) {
        val scroller = sheet ?: return
        val drawing = ink ?: return
        if (drawing.isDrawing) return
        val next = max(0, scroller.scrollX + (scroller.width * 0.75f * direction).toInt())
        if (direction > 0 && next + scroller.width > dp(pageWidth) && pageWidth < 6000) {
            pageWidth = min(6000, max(pageWidth + 900, ceil((next + scroller.width) / resources.displayMetrics.density).toInt()))
            drawing.layoutParams = drawing.layoutParams.apply { width = dp(pageWidth) }
            scroller.post { scroller.scrollTo(next, 0) }
        } else {
            if (next >= dp(pageWidth) - scroller.width && pageWidth >= 6000) notifyUser("End of sheet; insert this part before continuing")
            scroller.scrollTo(next, 0)
        }
    }

    private fun maybeAdvance(x: Float) {
        val scroller = sheet ?: return
        if (x * resources.displayMetrics.density - scroller.scrollX >= scroller.width * 0.8f) moveSheet(1)
    }

    private fun clearInk(force: Boolean = false) {
        val drawing = ink ?: return
        if (drawing.isDrawing && !force) return
        drawing.clear(force)
        pageWidth = 1800
        drawing.layoutParams = drawing.layoutParams.apply { width = dp(pageWidth) }
        sheet?.scrollTo(0, 0)
    }

    private fun inkChanged() {
        revision++
        lastResultRevision = -1
        errorRevision = -1
        candidates?.removeAllViews()
        previewTask?.let(handler::removeCallbacks)
        if (ink?.isDrawing == false) schedulePreview()
    }

    private fun schedulePreview() {
        previewTask?.let(handler::removeCallbacks)
        val drawing = ink ?: return
        val reader = engine ?: return
        if (sensitive || !prefs.getBoolean("preview", true) || !reader.ready || reader.busy || drawing.isDrawing || drawing.isEmpty || lastResultRevision == revision || errorRevision == revision) return
        previewTask = Runnable { requestRecognition() }.also { handler.postDelayed(it, prefs.getInt("delay", 1200).toLong()) }
    }

    private fun requestRecognition() {
        previewTask?.let(handler::removeCallbacks)
        val drawing = ink ?: return
        val reader = engine ?: return
        if (sensitive || drawing.isDrawing || drawing.isEmpty || reader.busy) return
        if (!reader.ready) { notifyUser("Model not ready"); return }
        errorRevision = -1
        reader.submit(drawing.toJson(), revision)
    }

    private fun showCandidates(requestRevision: Int, values: List<String>) {
        val row = candidates ?: return
        row.removeAllViews()
        lastResultRevision = requestRevision
        if (values.isEmpty()) { notifyUser("No reading found"); return }
        values.forEachIndexed { index, candidate ->
            val button = action(candidate, "Insert $candidate") { insertCandidate(requestRevision, candidate) }
            if (index == 0) {
                button.setTextColor(Color.rgb(24, 24, 24))
                button.background = GradientDrawable().apply { setColor(Color.rgb(245, 238, 228)); cornerRadius = dp(6).toFloat() }
                button.setTypeface(null, Typeface.BOLD)
            }
            row.addView(button)
        }
    }

    private fun insertCandidate(requestRevision: Int, candidate: String) {
        val connection = currentInputConnection ?: return
        if (sensitive || ink?.isDrawing != false || revision != requestRevision || lastResultRevision != requestRevision) return
        var result = candidate
        val singleWord = Regex("^[\\p{L}\\p{M}\\p{N}]+(?:['’\\-][\\p{L}\\p{M}\\p{N}]+)*$").matches(result)
        if (singleWord && prefs.getBoolean("space", true)) {
            val selection = connection.getSelectedText(0)
            val after = connection.getTextAfterCursor(1, 0)
            if (selection.isNullOrEmpty() && after != null && after.isEmpty()) result += " "
        }
        if (connection.commitText(result, 1)) clearInk() else notifyUser("Could not insert text")
    }

    private fun insertSpace() {
        val connection = currentInputConnection ?: return
        if (!sensitive && !connection.commitText(" ", 1)) notifyUser("Could not insert space")
    }

    private fun deletePrevious() {
        val connection: InputConnection = currentInputConnection ?: return
        if (sensitive) return
        connection.beginBatchEdit()
        try {
            val selection = connection.getSelectedText(0)
            if (!selection.isNullOrEmpty()) { connection.commitText("", 1); return }
            val before = connection.getTextBeforeCursor(128, 0)?.toString() ?: return
            if (before.isEmpty()) return
            val boundaries = BreakIterator.getCharacterInstance(Locale.ROOT).apply { setText(before) }
            val previous = boundaries.preceding(before.length)
            if (previous != BreakIterator.DONE) connection.deleteSurroundingText(before.length - previous, 0)
        } finally { connection.endBatchEdit() }
    }

    override fun onFinishInput() {
        previewTask?.let(handler::removeCallbacks)
        engine?.stop()
        super.onFinishInput()
    }

    override fun onDestroy() {
        previewTask?.let(handler::removeCallbacks)
        engine?.stop()
        destroyEngineView()
        super.onDestroy()
    }

    private fun destroyEngineView() {
        val old = web ?: return
        (old.parent as? ViewGroup)?.removeView(old)
        old.destroy()
        web = null
    }
}
