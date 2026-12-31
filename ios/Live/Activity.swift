import SwiftUI
import WidgetKit
import ActivityKit

private struct Clock: View {
    let state: WorkoutAttributes.ContentState
    var body: some View {
        Group {
            if !state.running {
                Text(clockText(state.seconds, countUp: state.countUp))
            } else if state.countUp {
                Text(timerInterval: state.reference.addingTimeInterval(-state.seconds)...Date.distantFuture, countsDown: false)
            } else {
                Text(timerInterval: state.reference...state.reference.addingTimeInterval(max(0, state.seconds)), countsDown: true)
            }
        }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
    }
}

@main
struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutAttributes.self) { context in
            HStack(spacing: 12) {
                Image(systemName: "timer").font(.largeTitle).foregroundStyle(.cyan)
                VStack(alignment: .leading) {
                    Text(context.attributes.name).bold().lineLimit(1)
                    Text(caption(context.state)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Clock(state: context.state).font(.title.bold()).frame(width: 136)
            }
            .padding().foregroundStyle(.white).activityBackgroundTint(Color(red: 0.08, green: 0.03, blue: 0.20))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.attributes.name, systemImage: "timer").lineLimit(1).foregroundStyle(.cyan)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Clock(state: context.state).frame(width: 110)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(caption(context.state)).font(.caption)
                }
            } compactLeading: {
                Image(systemName: context.state.running ? "timer" : "pause.fill").foregroundStyle(.cyan)
            } compactTrailing: {
                Clock(state: context.state).frame(width: 64)
            } minimal: {
                Image(systemName: context.state.running ? "timer" : "pause.fill").foregroundStyle(.cyan)
            }
        }
    }
    private func caption(_ state: WorkoutAttributes.ContentState) -> String {
        state.running ? (state.countUp ? "Elapsed time" : "Workout remaining") : "Paused"
    }
}
