package org.inkcommons.inputs

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.DashPathEffect
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Rect
import android.graphics.Typeface
import android.view.MotionEvent
import android.view.View
import org.json.JSONArray
import org.json.JSONObject

/** Stores input coordinates in density-independent pixels, in capture order. */
internal class InkView(context: Context, document: InkDocument) : View(context) {
    private val density = resources.displayMetrics.density
    private val ink = document.strokes
    private var pointer = -1
    private var rejectingGesture = false
    private var settleRevision = 0
    private var settling = false
    var onInkChanged: (() -> Unit)? = null
    var onStrokeEnded: ((Float) -> Unit)? = null
    var paper: String = "lines"
        set(value) {
            if (field == value) return
            field = value
            geometry = null
            setBackgroundColor(Color.rgb(36, 39, 41))
            invalidate()
        }
    private var geometry: PaperGeometry? = null
    var guideSize: Float = 30f
        set(value) { field = value.coerceIn(8f, 64f); invalidate() }
    val isDrawing: Boolean get() = pointer != -1
    val isEmpty: Boolean get() = ink.isEmpty()
    fun applyPaper(value: PaperGeometry) {
        geometry = value
        setBackgroundColor(value.background)
        invalidate()
    }
    private val strokePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.rgb(245, 238, 228)
        strokeWidth = 3.5f
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
        style = Paint.Style.STROKE
    }
    private val guidePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.rgb(105, 127, 166)
        strokeWidth = 1f
        style = Paint.Style.STROKE
    }
    private val overlayPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(150, 0, 0, 0) }
    private val overlayText = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE; textSize = 14f; typeface = Typeface.DEFAULT_BOLD; textAlign = Paint.Align.CENTER
    }

    fun settleFor(milliseconds: Long) {
        val revision = ++settleRevision
        settling = true
        contentDescription = "Sheet moved; wait briefly before writing"
        invalidate()
        postDelayed({
            if (settleRevision == revision) {
                settling = false; contentDescription = "Handwriting area"; invalidate()
            }
        }, milliseconds)
    }

    fun cancelSettling() {
        settleRevision++
        settling = false; contentDescription = "Handwriting area"; invalidate()
    }

    init {
        setBackgroundColor(Color.rgb(36, 39, 41))
        contentDescription = "Handwriting area"
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        // HorizontalScrollView measures its child with an unspecified width.
        // Honor the requested sheet width rather than View's zero minimum.
        val requestedWidth = layoutParams?.width?.takeIf { it > 0 } ?: suggestedMinimumWidth
        setMeasuredDimension(resolveSize(requestedWidth, widthMeasureSpec), getDefaultSize(suggestedMinimumHeight, heightMeasureSpec))
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val save = canvas.save()
        canvas.scale(density, density)
        val w = width / density
        val h = height / density
        when (paper) {
            "lines" -> {
                guidePaint.pathEffect = DashPathEffect(floatArrayOf(8f, 8f), 0f)
                canvas.drawLine(0f, h * 0.67f - guideSize, w, h * 0.67f - guideSize, guidePaint)
                guidePaint.pathEffect = null
                canvas.drawLine(0f, h * 0.67f, w, h * 0.67f, guidePaint)
            }
            "grid" -> {
                guidePaint.pathEffect = null
                var x = 0f
                while (x <= w) { canvas.drawLine(x, 0f, x, h, guidePaint); x += guideSize }
                var y = (h * 0.67f) % guideSize
                while (y <= h) { canvas.drawLine(0f, y, w, y, guidePaint); y += guideSize }
            }
            "baseline" -> {
                guidePaint.pathEffect = null
                canvas.drawLine(0f, h * 0.67f, w, h * 0.67f, guidePaint)
            }
            else -> geometry?.draw(canvas)
        }
        for (stroke in ink) {
            if (stroke.isEmpty()) continue
            val first = stroke.first()
            val path = Path().apply { moveTo(first.x, first.y) }
            var moved = false
            for (p in stroke.drop(1)) {
                path.lineTo(p.x, p.y)
                moved = moved || p.x != first.x || p.y != first.y
            }
            if (moved) canvas.drawPath(path, strokePaint)
            else {
                strokePaint.style = Paint.Style.FILL
                canvas.drawCircle(first.x, first.y, strokePaint.strokeWidth / 2f, strokePaint)
                strokePaint.style = Paint.Style.STROKE
            }
        }
        if (settling) {
            val visible = Rect()
            if (getLocalVisibleRect(visible)) {
                val left = visible.left / density; val top = visible.top / density
                val right = visible.right / density; val bottom = visible.bottom / density
                canvas.drawRect(left, top, right, bottom, overlayPaint)
                val y = (top + bottom) / 2f - (overlayText.ascent() + overlayText.descent()) / 2f
                canvas.drawText("Sheet moved — wait briefly", (left + right) / 2f, y, overlayText)
            }
        }
        canvas.restoreToCount(save)
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (event.actionMasked != MotionEvent.ACTION_DOWN && rejectingGesture) {
            if (event.actionMasked == MotionEvent.ACTION_UP || event.actionMasked == MotionEvent.ACTION_CANCEL) rejectingGesture = false
            return true
        }
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                rejectingGesture = false
                if (settling) {
                    rejectingGesture = true
                    parent?.requestDisallowInterceptTouchEvent(true)
                    return true
                }
                if (pointer != -1) return false
                pointer = event.getPointerId(0)
                parent?.requestDisallowInterceptTouchEvent(true)
                ink.add(mutableListOf())
                addPoint(event, 0)
                onInkChanged?.invoke()
                return true
            }
            MotionEvent.ACTION_MOVE -> {
                val index = event.findPointerIndex(pointer)
                if (index < 0 || ink.isEmpty()) return true
                for (i in 0 until event.historySize) {
                    val pen = event.getToolType(index) == MotionEvent.TOOL_TYPE_STYLUS
                    ink.last().add(InkPoint(event.getHistoricalX(index, i) / density,
                        event.getHistoricalY(index, i) / density, event.getHistoricalEventTime(i),
                        if (pen) event.getHistoricalPressure(index, i) else null))
                }
                addPoint(event, index)
                return true
            }
            MotionEvent.ACTION_UP -> {
                val index = event.findPointerIndex(pointer)
                if (index < 0 || ink.isEmpty()) return true
                addPoint(event, index)
                val x = ink.last().last().x
                pointer = -1
                onInkChanged?.invoke()
                onStrokeEnded?.invoke(x)
                return true
            }
            MotionEvent.ACTION_CANCEL -> {
                if (pointer != -1 && ink.isNotEmpty()) ink.removeAt(ink.lastIndex)
                pointer = -1
                invalidate()
                onInkChanged?.invoke()
                return true
            }
        }
        return true
    }

    private fun addPoint(event: MotionEvent, index: Int) {
        val pressure = if (event.getToolType(index) == MotionEvent.TOOL_TYPE_STYLUS) event.getPressure(index) else null
        ink.last().add(InkPoint(event.getX(index) / density, event.getY(index) / density, event.eventTime, pressure))
        invalidate()
    }

    fun undo() {
        if (isDrawing || ink.isEmpty()) return
        ink.removeAt(ink.lastIndex)
        invalidate()
        onInkChanged?.invoke()
    }

    fun clear(force: Boolean = false) {
        if (isDrawing && !force) return
        pointer = -1
        ink.clear()
        invalidate()
        onInkChanged?.invoke()
    }

    fun toJson(): JSONArray = JSONArray().apply {
        for (stroke in ink) put(JSONArray().apply {
            for (p in stroke) put(JSONObject().apply {
                put("x", p.x.toDouble()); put("y", p.y.toDouble()); put("t", p.time)
                if (p.pressure != null) put("pressure", p.pressure.toDouble())
            })
        })
    }
}
