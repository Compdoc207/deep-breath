import AVFoundation

/// Soft synthesized chimes. No voice, no text-to-speech.
final class Chimes {
    static let shared = Chimes()
    var enabled = true

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let sampleRate = 44_100.0
    private lazy var format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
    private var ready = false

    private init() {}

    private func prepare() {
        guard !ready else { return }
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        ready = true
    }

    /// One chime when a run starts.
    func start() { play([523.25]) }
    /// A gentle two-note chime when it finishes.
    func finish() { play([659.25, 783.99]) }
    /// A low single tone when something needs Kev.
    func needsYou() { play([196.0], level: 0.10) }
    /// The guided breath's count: a very soft, short, low tone each second.
    func breathCount() { play([349.23], level: 0.028, length: 0.35) }
    /// A slightly higher, clearer tone at each change: breathe in, hold, breathe out.
    func breathChange() { play([523.25], level: 0.055, length: 0.9) }

    func play(_ notes: [Double], gap: Double = 0.2, level: Float = 0.12, length: Double = 1.4) {
        guard enabled, !notes.isEmpty else { return }
        prepare()
        let noteLength = length
        let decay = 3.2 * 1.4 / length
        let total = gap * Double(notes.count - 1) + noteLength + 0.1
        let frames = AVAudioFrameCount(total * sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let data = buffer.floatChannelData?[0] else { return }
        buffer.frameLength = frames
        for i in 0..<Int(frames) { data[i] = 0 }
        for (n, freq) in notes.enumerated() {
            let start = Int(gap * Double(n) * sampleRate)
            for j in 0..<Int(noteLength * sampleRate) {
                let idx = start + j
                if idx >= Int(frames) { break }
                let t = Double(j) / sampleRate
                let env = t < 0.03 ? t / 0.03 : exp(-(t - 0.03) * decay)
                data[idx] += Float(sin(2 * .pi * freq * t) * env) * level
            }
        }
        do {
            if !engine.isRunning { try engine.start() }
            player.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
            player.play()
        } catch {
            // No audio output available: stay silent.
        }
    }
}
