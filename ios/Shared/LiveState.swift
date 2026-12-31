import ActivityKit
import Foundation

struct WorkoutAttributes: ActivityAttributes {
    let name: String
    struct ContentState: Codable, Hashable {
        var reference: Date
        var seconds: Double
        var countUp: Bool
        var running: Bool
    }
}
