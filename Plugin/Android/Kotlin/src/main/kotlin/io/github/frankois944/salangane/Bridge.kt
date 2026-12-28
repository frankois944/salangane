package io.github.frankois944.salangane

/** The Swift app. The same names are in `AndroidBridge/Bridge.swift`: change them together, package included. */
internal object Bridge {
    external fun prepare(system: AndroidSystem, library: String, files: String, cache: String, resources: String, languages: String)
    external fun resize(width: Float, height: Float, left: Float, top: Float, right: Float, bottom: Float, isStill: Boolean, isDark: Boolean, isGlass: Boolean, text: Float)
    /** The first number says whether another frame is needed; the drawings follow, if they changed. */
    external fun image(time: Double): IntArray?
    external fun finger(kind: Int, id: Int, x: Float, y: Float, time: Double)
    external fun back(): Boolean
    external fun typed(text: String)
    external fun submitted()
    external fun phase(phase: Int)
    external fun close()
    external fun viewResized(view: Int)
    external fun keepFingers(areKept: Boolean)
    external fun answer(id: Long, status: Int, body: ByteArray?)
}
