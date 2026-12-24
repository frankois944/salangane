import SwiftJava

/// Java l'appelle en ouvrant la bibliothèque. swift-java y retient le chargeur de classes de l'app : sans lui, il ne trouve que les classes d'Android.
///
/// swift-java a la sienne, mais reliée depuis une archive, elle ne serait pas visible de Java.
@_cdecl("JNI_OnLoad")
public func charger(_ machine: JavaVMPointer, _ reserve: UnsafeMutableRawPointer?) -> jint {
    SwiftJava_JNI_OnLoad(javaVM: machine, reserved: reserve ?? UnsafeMutableRawPointer(machine))
}
