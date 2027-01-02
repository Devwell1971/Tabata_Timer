import SwiftUI
import AVFoundation
import UserNotifications
import ActivityKit

@MainActor
final class Cues: NSObject, AVAudioPlayerDelegate {
    private var player: AVAudioPlayer?
    private var speaker: AVSpeechSynthesizer?
    private var pendingSpeech: (String, Float)?
    private var speechTask: Task<Void, Never>?
    private var generation = 0
    // Audio-session activation/deactivation can block while iOS negotiates routing.
    // Keep those calls on one background queue, independent of SwiftUI and playback state.
    private let audioQueue = DispatchQueue(label: "net.flyingmile.workouttimerpro.audio-session", qos: .userInitiated)
    private var sessionGeneration = 0
    private var audioReady = false
    private var activating = false
    private var outputLatency: TimeInterval = 0
    private var waitingPlayback: (() -> Void)?
    private var activity: Activity<WorkoutAttributes>?
    private lazy var centre = UNUserNotificationCenter.current()
    private var alertTask: Task<Void, Never>?
    private var liveTask: Task<Void, Never>?
    var report: ((String) -> Void)?

    func activate() {
        guard !audioReady, !activating else { return }
        activating = true
        sessionGeneration += 1
        let token = sessionGeneration
        audioQueue.async {
            let audio = AVAudioSession.sharedInstance()
            let success: Bool
            let latency: TimeInterval
            do {
                try audio.setCategory(.playback, mode: .default, options: [.mixWithOthers])
                try audio.setActive(true)
                latency = audio.outputLatency
                success = true
            } catch {
                success = false
                latency = 0
            }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.sessionGeneration == token else { return }
                self.activating = false
                self.audioReady = success
                self.outputLatency = latency
                let action = self.waitingPlayback
                self.waitingPlayback = nil
                if success { action?() }
                else { self.report?("Unable to activate workout audio. Check your audio output.") }
            }
        }
    }

    private func whenAudioReady(_ action: @escaping () -> Void) {
        if audioReady { action(); return }
        waitingPlayback = action
        activate()
    }

    private func cancelPending() {
        generation += 1
        waitingPlayback = nil
        speechTask?.cancel(); speechTask = nil; pendingSpeech = nil
        player?.stop(); player = nil
        speaker?.stopSpeaking(at: .immediate)
    }

    @discardableResult
    private func startSound(_ tone: Tone, volume: Float) -> Bool {
        guard volume > 0 else { return false }
        guard let url = Bundle.main.url(forResource: tone.file, withExtension: nil) else {
            report?("Sound file unavailable."); return false
        }
        do {
            let next = try AVAudioPlayer(contentsOf: url)
            next.delegate = self; next.volume = volume
            player = next
            return next.play()
        } catch { report?("Unable to play this sound."); return false }
    }

    func play(_ tone: Tone, volume: Float = 0.65) {
        cancelPending()
        guard volume > 0 else { return }
        whenAudioReady { [weak self] in
            _ = self?.startSound(tone, volume: volume)
        }
    }
    func tick(options: Options) {
        // Very short phases never interrupt the transition horn or the words.
        guard player?.isPlaying != true, speaker?.isSpeaking != true,
              pendingSpeech == nil, speechTask == nil, waitingPlayback == nil,
              options.soundLevel > 0 else { return }
        whenAudioReady { [weak self] in
            _ = self?.startSound(.beep, volume: options.soundLevel)
        }
    }
    private func speak(_ label: String, volume: Float) {
        guard volume > 0 else { return }
        let voice = speaker ?? AVSpeechSynthesizer()
        speaker = voice
        voice.stopSpeaking(at: .immediate)
        let words = AVSpeechUtterance(string: label)
        words.voice = AVSpeechSynthesisVoice(language: "en-GB")
        words.volume = volume
        words.rate = AVSpeechUtteranceDefaultSpeechRate * 1.08
        words.pitchMultiplier = 1.05
        voice.speak(words)
    }
    func cue(_ label: String, options: Options) {
        if options.haptics { UIImpactFeedbackGenerator(style: .heavy).impactOccurred() }
        cancelPending()
        let needsVoice = options.voice && options.speechLevel > 0
        let needsSound = options.sound && options.soundLevel > 0
        guard needsVoice || needsSound else { return }
        whenAudioReady { [weak self] in
            guard let self else { return }
            if needsVoice { self.pendingSpeech = (label, options.speechLevel) }
            if !needsSound || !self.startSound(options.tone, volume: options.soundLevel) {
                if let pending = self.pendingSpeech {
                    self.pendingSpeech = nil
                    self.speak(pending.0, volume: pending.1)
                }
            }
        }
    }

    func testVoice(options: Options) {
        activate()
        var test = options
        test.sound = true; test.voice = true; test.haptics = false
        cue("Warm up. Work. Rest. Rest between sets. Cool down. Workout complete. Great job!", options: test)
    }

    // The delegate fires once the actual cue finishes, regardless of selected sound length.
    // Marshal back to the main actor and ignore callbacks from replaced/stopped players.
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let identifier = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            self?.soundFinished(identifier, successful: flag)
        }
    }
    private func soundFinished(_ identifier: ObjectIdentifier, successful: Bool) {
        guard let player, ObjectIdentifier(player) == identifier else { return }
        self.player = nil
        guard let pending = pendingSpeech else { return }
        pendingSpeech = nil
        let token = generation
        let latency = max(0.06, min(0.5, outputLatency + 0.04))
        speechTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(latency * 1_000_000_000))
            guard !Task.isCancelled, let self, self.generation == token else { return }
            self.speechTask = nil
            self.speak(pending.0, volume: pending.1)
        }
    }
    func stop() {
        cancelPending()
        let hadSession = audioReady || activating
        sessionGeneration += 1
        audioReady = false
        activating = false
        guard hadSession else { return }
        audioQueue.async {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    func alertAuthorization() async -> UNAuthorizationStatus {
        await centre.notificationSettings().authorizationStatus
    }

    func requestAlerts() async -> Bool {
        (try? await centre.requestAuthorization(options: [.alert, .sound])) == true
    }

    // Rebuild the queue on each user action. Serialising replacements avoids a late
    // request from an earlier session surviving a pause or reset.
    func schedule(_ session: Session?, options: Options) {
        let previous = alertTask
        previous?.cancel()
        alertTask = Task {
            await previous?.value
            guard !Task.isCancelled else { return }
            centre.removeAllPendingNotificationRequests()
            centre.removeAllDeliveredNotifications()
            guard let session, options.alerts, session.running else { return }
            for i in session.pendingBoundaries(Date()) {
                guard !Task.isCancelled else { return }
                guard let deadline = session.boundary(session.phases[i].end) else { continue }
                let delay = deadline.timeIntervalSinceNow
                guard delay > 0.1 else { continue }
                let note = UNMutableNotificationContent()
                note.title = session.workout.name
                if i + 1 < session.phases.count {
                    let next = session.phases[i+1]
                    note.body = next.label + " · " + clockText(Double(next.duration))
                } else { note.body = "Workout complete" }
                if options.sound && options.soundLevel > 0 { note.sound = UNNotificationSound(named: UNNotificationSoundName(rawValue: options.tone.file)) }
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
                let request = UNNotificationRequest(identifier: "phase-\(i)", content: note, trigger: trigger)
                do { try await centre.add(request) }
                catch { if !Task.isCancelled { report?("Some Lock Screen alerts could not be scheduled.") }; break }
            }
        }
    }
    func display(_ session: Session?, enabled: Bool) {
        let previous = liveTask
        liveTask = Task {
            await previous?.value
            guard enabled, let s = session, ActivityAuthorizationInfo().areActivitiesEnabled,
                  !s.complete(Date()) else {
                for existing in Activity<WorkoutAttributes>.activities {
                    await existing.end(nil, dismissalPolicy: .immediate)
                }
                activity = nil
                return
            }
            let now = Date()
            let seconds = s.stopwatch ? s.elapsed(now) : s.total - s.elapsed(now)
            let state = WorkoutAttributes.ContentState(reference: now, seconds: seconds, countUp: s.stopwatch, running: s.running)
            let content = ActivityContent(state: state, staleDate: s.running && !s.stopwatch ? now.addingTimeInterval(seconds) : nil)
            if let existing = activity ?? Activity<WorkoutAttributes>.activities.first {
                activity = existing
                await existing.update(content)
            } else if UIApplication.shared.applicationState == .active {
                do {
                    activity = try Activity.request(attributes: WorkoutAttributes(name: s.workout.name), content: content, pushType: nil)
                } catch { report?("Live Activity unavailable. The timer will keep running.") }
            }
        }
    }
}
