import AVFoundation

// Only real foreground cues, not silent audio or a background keep-alive.
@MainActor
final class WatchVoiceCoach {
    private let speaker = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var pending: Task<Void, Never>?
    func cue(_ phrase: String?, sound: Bool, tone: Tone = .horn, volume: Float = 0.65) {
        stop()
        guard sound || phrase != nil else { return }
        // Mix where the Watch audio route supports it; never interrupt deliberately.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        if sound, volume > 0, let url = Bundle.main.url(forResource: tone.file, withExtension: nil),
           let newPlayer = try? AVAudioPlayer(contentsOf: url) {
            newPlayer.volume = volume
            player = newPlayer
            if newPlayer.play(), let phrase {
                pending = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(newPlayer.duration + 0.08)) }
                    catch { return }
                    guard !Task.isCancelled else { return }
                    self?.speakNow(phrase, volume: min(1, volume * 1.6))
                }
                return
            }
        }
        if let phrase { speakNow(phrase, volume: min(1, volume * 1.6)) }
    }
    private func speakNow(_ phrase: String, volume: Float) {
        guard volume > 0 else { return }
        let words = AVSpeechUtterance(string: phrase)
        words.voice = AVSpeechSynthesisVoice(language: "en-GB")
        words.rate = AVSpeechUtteranceDefaultSpeechRate
        words.volume = volume
        speaker.speak(words)
    }
    func stop() {
        pending?.cancel()
        pending = nil
        player?.stop()
        player = nil
        speaker.stopSpeaking(at: .immediate)
    }
}
