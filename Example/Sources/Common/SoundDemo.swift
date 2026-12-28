import SwiftUI

/// Computes a few notes, and lets the platform play them: `AudioTrack` on Android, `AVAudioPlayer` elsewhere. Both call back: when a note ends, and when headphones are plugged in.
struct SoundDemo: View {
    @State private var playing: Note?
    @State private var finished = 0
    @State private var outputs: [String] = []
    @State private var failure = ""

    var body: some View {
        List {
            Section("Play a note") {
                ForEach(Note.allCases, id: \.self) { note in
                    Button { play(note) } label: { Label { Text(verbatim: note.rawValue) } icon: { Image(systemName: "play.fill") } }
                }
            }
            Section("Called back by the system") {
                HStack { Text("Playing"); Spacer(); Text(verbatim: playing?.rawValue ?? "—").foregroundStyle(.secondary) }
                HStack { Text("Notes played to the end"); Spacer(); Text(verbatim: "\(finished)").foregroundStyle(.secondary) }
                if !outputs.isEmpty {
                    HStack { Text("Outputs"); Spacer(); Text(verbatim: outputs.joined(separator: ", ")).foregroundStyle(.secondary) }
                }
            }
            if !failure.isEmpty { Text(verbatim: failure) }
        }
        .pageTitle("Sound")
        .onAppear { platform.watchSoundOutputs { outputs = $0 } }
    }

    private func play(_ note: Note) {
        do {
            try platform.play(note.samples(rate: 44100), rate: 44100) {
                playing = nil
                finished += 1
            }
            playing = note
            failure = ""
        } catch { failure = "\(error)" }
    }
}

enum Note: String, CaseIterable {
    case c = "C", e = "E", g = "G", highC = "C′"

    private var frequency: Double {
        switch self {
        case .c: 261.63
        case .e: 329.63
        case .g: 392
        case .highC: 523.25
        }
    }

    /// Half a second of the note, on one channel. It starts and fades gently: cut short, it would click.
    func samples(rate: Int) -> [Int16] {
        let count = rate / 2
        return (0..<count).map { index in
            let time = Double(index) / Double(rate)
            let strength = min(1, time / 0.01) * (1 - Double(index) / Double(count))
            return Int16(sin(2 * .pi * frequency * time) * strength * 0.5 * Double(Int16.max))
        }
    }
}
