import SwiftUI
import ActivityKit

struct RecordingAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var status: Status = .recording
        var time: String = "00:00"
    }
}

enum Status: String, CaseIterable, Codable, Equatable {
    case recording = "record.circle"
}
