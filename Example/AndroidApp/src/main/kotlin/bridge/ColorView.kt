package bridge

import android.content.Context
import android.view.View

/** A view of one color, which `NativeColor.swift` shows in a SwiftUI page. */
class ColorView(context: Context) : View(context) {
    fun show(color: Int) = setBackgroundColor(color)
}
