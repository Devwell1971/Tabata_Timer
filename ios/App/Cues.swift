import SwiftUI
import AVFoundation
import UserNotifications
import ActivityKit

enum Tone: String, CaseIterable, Codable {
    case horn = "Long horn", beep = "Beep", chime = "Chime"
    var file: String { "wtp-" + rawValue.lowercased().replacingOccurrences(of: " ", with: "-") + ".wav" }
}

struct Options: Codable {
    var theme = "System"
    var sound = true, voice = false, haptics = true, countdown = true, awake = true
    var alerts = false, live = true
    var tone: Tone = .horn
}

@MainActor
final class Cues {
    private var player: AVAudioPlayer?
    private var speaker: AVSpeechSynthesizer?
    private var activity: Activity<WorkoutAttributes>?
    private lazy var centre = UNUserNotificationCenter.current()
    private var alertTask: Task<Void, Never>?
    private var liveTask: Task<Void, Never>?
    var report: ((String) -> Void)?

    func activate() {
        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try audio.setActive(true)
        } catch { report?("Unable to activate workout audio. Check your audio output.") }
    }

    func play(_ tone: Tone) {
        guard let url = Bundle.main.url(forResource: tone.file, withExtension: nil) else {
            report?("Sound file unavailable."); return
        }
        do {
            player = try AVAudioPlayer(contentsOf: url)
            player?.play()
        } catch { report?("Unable to play this sound.") }
    }
    func cue(_ label: String, options: Options) {
        if options.haptics { UIImpactFeedbackGenerator(style: .heavy).impactOccurred() }
        guard options.sound else { return }
        play(options.tone)
        if options.voice {
            let voice = speaker ?? AVSpeechSynthesizer()
            speaker = voice
            voice.stopSpeaking(at: .immediate)
            let words = AVSpeechUtterance(string: label)
            words.voice = AVSpeechSynthesisVoice(language: "en-GB")
            words.preUtteranceDelay = options.tone == .horn ? 0.8 : 0.25
            voice.speak(words)
        }
    }
    func stop() {
        player?.stop()
        speaker?.stopSpeaking(at: .immediate)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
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
                if options.sound { note.sound = UNNotificationSound(named: UNNotificationSoundName(rawValue: options.tone.file)) }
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
