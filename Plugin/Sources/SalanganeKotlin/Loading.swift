import SwiftJava

/// Java calls it when opening the library. swift-java keeps the app's class loader from it: without it, only Android's classes are found.
///
/// swift-java has its own, but linked from an archive, it would not be visible to Java.
@_cdecl("JNI_OnLoad")
public func onLoad(_ machine: JavaVMPointer, _ reserved: UnsafeMutableRawPointer?) -> jint {
    SwiftJava_JNI_OnLoad(javaVM: machine, reserved: reserved ?? UnsafeMutableRawPointer(machine))
}
