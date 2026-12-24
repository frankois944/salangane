// The equivalent of expect/actual: here, what the screens expect; in the folder of each
// platform, a `CurrentPlatform` that provides it, with the functions of its system. `Apple` serves all of Apple's platforms.

@MainActor protocol Platform {
    /// The name and version of the system, such as "iPadOS 27".
    var system: String { get }
    /// The model of the device.
    var model: String { get }
    /// Gives the battery level, from 0 to 100, then again on every change. Never, if the device does not know it.
    func watchBattery(_ onChange: @escaping @MainActor (Int) -> Void)
}

/// If a `CurrentPlatform`, or one of its functions, is missing, the app does not build on that side.
@MainActor let platform: any Platform = CurrentPlatform()
