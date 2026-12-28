import AVFoundation

@MainActor final class Speaker {
    /// Kept while it plays: without it, the sound stops at once.
    private var player: AVAudioPlayer?
    /// The player does not keep it.
    private var end: End?
    private var watcher: (any NSObjectProtocol)?

    func play(_ samples: [Int16], rate: Int, onEnd: @escaping @MainActor () -> Void) throws {
        let next = try AVAudioPlayer(data: wave(samples, rate: rate))
        end = End(action: onEnd)
        next.delegate = end
        next.play()
        player = next
    }

    /// Never called on the Mac, which has no `AVAudioSession`.
    func watchOutputs(_ onChange: @escaping @MainActor ([String]) -> Void) {
        #if !os(macOS)
        if let watcher { NotificationCenter.default.removeObserver(watcher) }
        let report: @MainActor () -> Void = { onChange(AVAudioSession.sharedInstance().currentRoute.outputs.map(\.portName)) }
        report()
        watcher = NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { report() } }
        #endif
    }

    private final class End: NSObject, AVAudioPlayerDelegate {
        private let action: @MainActor () -> Void
        init(action: @escaping @MainActor () -> Void) { self.action = action }

        func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
            let action = action
            Task { @MainActor in action() }
        }
    }

    /// A WAV file in memory: `AVAudioPlayer` only reads files.
    private func wave(_ samples: [Int16], rate: Int) -> Data {
        var data = Data()
        func add(_ value: some FixedWidthInteger) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let size = UInt32(samples.count * 2)
        data.append(contentsOf: "RIFF".utf8)
        add(36 + size)
        data.append(contentsOf: "WAVEfmt ".utf8)
        // 16 bytes that follow, plain samples, one channel, bytes per second, bytes per sample, bits per sample.
        add(UInt32(16))
        add(UInt16(1))
        add(UInt16(1))
        add(UInt32(rate))
        add(UInt32(rate * 2))
        add(UInt16(2))
        add(UInt16(16))
        data.append(contentsOf: "data".utf8)
        add(size)
        samples.forEach { add($0) }
        return data
    }
}
