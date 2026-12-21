package org.inkcommons.inputs

internal data class InkPoint(val x: Float, val y: Float, val time: Long, val pressure: Float?)
internal class InkDocument { val strokes = mutableListOf<MutableList<InkPoint>>() }
