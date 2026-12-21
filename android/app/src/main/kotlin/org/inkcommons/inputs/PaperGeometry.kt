package org.inkcommons.inputs

import android.graphics.Canvas
import android.graphics.Color
import android.graphics.DashPathEffect
import android.graphics.Paint
import android.graphics.Path
import org.json.JSONObject

/** Native rendering of geometry produced by InkCommons Core's rulingGeometry. */
internal class PaperGeometry private constructor(
    val background: Int,
    private val fills: List<Layer>,
    private val strokes: List<Layer>,
) {
    private data class Layer(val path: Path, val paint: Paint)

    fun draw(canvas: Canvas) {
        for (layer in fills) canvas.drawPath(layer.path, layer.paint)
        for (layer in strokes) canvas.drawPath(layer.path, layer.paint)
    }

    companion object {
        fun fromJson(json: JSONObject): PaperGeometry {
            val scale = json.getDouble("scale").toFloat()
            require(scale.isFinite() && scale > 0)
            val fills = mutableListOf<Layer>()
            val strokes = mutableListOf<Layer>()
            val fillGroups = json.getJSONArray("fills")
            for (i in 0 until fillGroups.length()) {
                val group = fillGroups.getJSONObject(i)
                val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    color = Color.parseColor(group.getString("colour")); style = Paint.Style.FILL
                }
                val path = Path()
                val rects = group.getJSONArray("rects")
                for (j in 0 until rects.length()) {
                    val rect = rects.getJSONArray(j)
                    val x = rect.getDouble(0).toFloat() * scale
                    val y = rect.getDouble(1).toFloat() * scale
                    val w = rect.getDouble(2).toFloat() * scale
                    val h = rect.getDouble(3).toFloat() * scale
                    path.addRect(x, y, x + w, y + h, Path.Direction.CW)
                }
                fills.add(Layer(path, paint))
            }
            val strokeGroups = json.getJSONArray("strokes")
            for (i in 0 until strokeGroups.length()) {
                val group = strokeGroups.getJSONObject(i)
                val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    color = Color.parseColor(group.getString("colour")); style = Paint.Style.STROKE
                    // Printed line weights are expressed in millimetres. Scaling
                    // the paper up for finger input must not make its lines heavy.
                    strokeWidth = (group.getDouble("weight").toFloat() * scale).coerceIn(0.35f, 0.8f)
                    strokeCap = Paint.Cap.BUTT
                    val values = group.optJSONArray("dash")
                    if (values != null && values.length() > 0) {
                        val count = if (values.length() % 2 == 0) values.length() else values.length() * 2
                        val intervals = FloatArray(count) { values.getDouble(it % values.length()).toFloat() * scale }
                        if (intervals.all { it.isFinite() && it > 0 }) pathEffect = DashPathEffect(intervals, 0f)
                    }
                }
                val path = Path()
                val segments = group.getJSONArray("segments")
                for (j in 0 until segments.length()) {
                    val line = segments.getJSONArray(j)
                    path.moveTo(line.getDouble(0).toFloat() * scale, line.getDouble(1).toFloat() * scale)
                    path.lineTo(line.getDouble(2).toFloat() * scale, line.getDouble(3).toFloat() * scale)
                }
                strokes.add(Layer(path, paint))
            }
            return PaperGeometry(Color.parseColor(json.getString("background")), fills, strokes)
        }
    }
}
