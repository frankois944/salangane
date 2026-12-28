import AndroidSDK
import KotlinImporter
import SalanganeKotlin

/// Android's own `AudioTrack` and `AudioManager`, called from Swift without any Kotlin, and answered with `callback`.
@MainActor final class Speaker {
    private var track: AudioTrack?
    private var devices: AudioDeviceCallback?
    private let manager = try? JavaClass<Salangane>().getContext()?.getSystemService("audio")?.as(AudioManager.self)
    /// Android calls back on the main thread.
    private let main = Handler(try? JavaClass<Looper>().getMainLooper())

    func play(_ samples: [Int16], rate: Int, onEnd: @escaping @MainActor () -> Void) throws {
        // Android only has a few of them for the whole device: the last one is given back.
        track?.release()
        track = nil
        let formats = try JavaClass<AudioFormat>(), uses = try JavaClass<AudioAttributes>()
        let format = try AudioFormat.Builder().setSampleRate(Int32(rate)).setEncoding(formats.ENCODING_PCM_16BIT).setChannelMask(formats.CHANNEL_OUT_MONO).build()
        let attributes = AudioAttributes.Builder().setUsage(uses.USAGE_MEDIA).setContentType(uses.CONTENT_TYPE_MUSIC).build()
        // The whole sound is given at once, two bytes per sample. 0: Android chooses the session.
        let next = try AudioTrack(attributes, format, Int32(samples.count * 2), JavaClass<AudioTrack>().MODE_STATIC, 0)
        _ = next.write(samples, 0, Int32(samples.count))
        // An interface with several functions: the name says which one Android calls.
        let listener: AudioTrack.OnPlaybackPositionUpdateListener = callback { name, _ in
            if name == "onMarkerReached" { Task { @MainActor in onEnd() } }
            return nil
        }
        next.setPlaybackPositionUpdateListener(listener, main)
        // The marker is on the last sample.
        _ = next.setNotificationMarkerPosition(Int32(samples.count))
        try next.play()
        track = next
    }

    /// Android calls at once with the outputs that are there, then each time one is plugged in or removed.
    func watchOutputs(_ onChange: @escaping @MainActor ([String]) -> Void) {
        if let devices { manager?.unregisterAudioDeviceCallback(devices) }
        // An abstract class: the build wrote the subclass that calls this function. Both of its functions mean the same here.
        let devices: AudioDeviceCallback = callback { (_: [JavaObject?]) in
            Task { @MainActor [weak self] in if let self { onChange(self.outputs) } }
        }
        manager?.registerAudioDeviceCallback(devices, main)
        self.devices = devices
    }

    private var outputs: [String] {
        guard let manager, let managers = try? JavaClass<AudioManager>(), let types = try? JavaClass<AudioDeviceInfo>() else { return [] }
        let names = manager.getDevices(managers.GET_DEVICES_OUTPUTS).compactMap { device -> String? in
            guard let device else { return nil }
            switch device.getType() {
            case types.TYPE_BUILTIN_SPEAKER: return "Speaker"
            case types.TYPE_WIRED_HEADSET, types.TYPE_WIRED_HEADPHONES, types.TYPE_USB_HEADSET: return "Headphones"
            case types.TYPE_BLUETOOTH_A2DP: return device.getProductName()?.toString() ?? "Bluetooth"
            // The earpiece, the telephone line…: not for music.
            default: return nil
            }
        }
        return Set(names).sorted()
    }
}
