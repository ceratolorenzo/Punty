//
//  RecordingStatus.swift
//  RecordingStatus
//
//  Created by Lorenzo Cerato on 04/08/25.
//

import WidgetKit
import SwiftUI
import ActivityKit

@main
struct RecordingStatus: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(
            for: RecordingAttributes.self,
            content: { context in
                RecordingUI(time: context.state.time)
            },
            dynamicIsland: { context in
                DynamicIsland {
                    // Expanded UI
                    DynamicIslandExpandedRegion(.leading) {
                        VStack {
                            Spacer(minLength: 0)
                            Image("Punty")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 28, height: 28)
                                .padding(.vertical)
                            Spacer(minLength: 0)
                        }
                        .frame(height: 100)
                    }

                    DynamicIslandExpandedRegion(.trailing) {
                        VStack(spacing: 2) {
                            Spacer(minLength: 0)
                            Text("REGISTRANDO")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.pink)
                                .textCase(.uppercase)

                            Text(context.state.time)
                                .font(.system(size: 28, weight: .bold))
                                .monospacedDigit()
                                .contentTransition(.numericText())
                                .animation(.easeInOut, value: context.state.time)
                            Spacer(minLength: 0)
                        }
                        .frame(height: 100)
                    }
                } compactLeading: {
                    Image("Punty")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 16, height: 16)
                        .padding(.horizontal, 8)
                } compactTrailing: {
                    Text(context.state.time)
                        .font(.caption2)
                        .contentTransition(.numericText())
                        .monospacedDigit()
                        .animation(.easeInOut, value: context.state.time)
                        .foregroundStyle(.pink)
                        .fontWeight(.semibold)
                } minimal: {
                    Image("Punty")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 16, height: 16)
                        .padding(.horizontal, 8)
                }
            }
        )
    }
}

struct RecordingUI: View {
    let time: String
    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text("PUNTY – REGISTRANDO")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.black.opacity(0.3))
                    .textCase(.uppercase)

                Text(time)
                    .font(.system(size: 32, weight: .semibold))
                    .contentTransition(.numericText())
                    .monospacedDigit()
                    .foregroundStyle(.black)
                    .animation(.easeInOut, value: time)
            }
            .padding(.leading, 8)

            Spacer()

            HStack(spacing: 8) {
                Capsule()
                    .fill(Color(red: 0.9, green: 0.9, blue: 0.92))
                    .frame(width: 44, height: 54)
                    .overlay(
                        Image(systemName: "pause")
                            .fontWeight(.semibold)
                            .foregroundColor(.black)
                    )

                Capsule()
                    .fill(.black)
                    .frame(width: 44, height: 54)
                    .overlay(
                        Image(systemName: "hand.raised.fill")
                            .foregroundColor(.white)
                    )
            }
        }
        .padding()
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(.white)
        )
    }
}


#Preview("Recording", as: .content, using: RecordingAttributes()) {
    RecordingStatus()
} contentStates: {
    RecordingAttributes.ContentState(time: "00:42")
}

#Preview("Dynamic Island", as: .dynamicIsland(.compact), using: RecordingAttributes()) {
    RecordingStatus()
} contentStates: {
    RecordingAttributes.ContentState(time: "00:42")
}

#Preview("Dynamic Island Expanded", as: .dynamicIsland(.expanded), using: RecordingAttributes()) {
    RecordingStatus()
} contentStates: {
    RecordingAttributes.ContentState(time: "00:42")
}
