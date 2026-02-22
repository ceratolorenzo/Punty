//  GiftStreakView.swift
//  Punty
//
//  Created by Lorenzo Cerato on 26/09/25.
//

import SwiftUI
import ConfettiSwiftUI

struct GiftStreakView: View {
    let amount: Int
    var onDismiss: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    // Confetti triggers (matching the example pattern)
    @State private var counter1 = 0
    @State private var counter2 = 0
    @State private var counter3 = 0
    @State private var counter4 = 0
    @State private var counter5 = 0

    // ensure the automatic onAppear fire happens only once
    @State private var didAutoFire = false

    // firing lock to avoid retriggers until the sequence completes
    @State private var isFiring = false

    // small tap/press animation state
    @State private var hstackScale: CGFloat = 1.0

    // total duration of the staged sequence (last dispatch is at +1.2)
    private let sequenceDuration: TimeInterval = 1.2
    // small safety buffer before allowing retrigger
    private let buffer: TimeInterval = 0.3

    var body: some View {
        ZStack {
            // Background / content
            VStack {
                WeekBadge(week: 0, type: .gift)

                VStack(spacing: 0) {
                    Text("\(StreakManager.shared.currentStreak) settimane di streak!")
                        .foregroundStyle(.black)
                    Text("Ritira il tuo premio:")
                        .foregroundStyle(.black.opacity(0.3))
                }
                .font(.system(size: 24))
                .fontWeight(.medium)
                .frame(width: 300)
                .multilineTextAlignment(.center)
                .padding(.top)

                Spacer()

                // Tappable HStack: tapping retriggers confetti (but locked during firing)
                HStack(spacing: 4) {
                    Image(systemName: "laurel.leading")
                        .font(.system(size: 30))

                    Text("\(amount/60)h")
                        .font(.largeTitle)
                        .fontWeight(.medium)

                    Image(systemName: "laurel.trailing")
                        .font(.system(size: 30))
                }
                .foregroundStyle(.white.opacity(0.9))
                .padding(20)
                .padding(.horizontal, 4)
                .background {
                    Capsule()
                        .skyMaterial()
                }
                .scaleEffect(hstackScale)
                .contentShape(Capsule())
                .opacity(isFiring ? 0.75 : 1.0)
                .animation(.smooth(duration: 0.3), value: isFiring)
                .onTapGesture {
                    // if already firing, ignore tap
                    guard !isFiring else { return }

                    // small tap animation only when not firing
                    withAnimation(.interactiveSpring(response: 0.25, dampingFraction: 0.6, blendDuration: 0)) {
                        hstackScale = 0.92
                    }
                    withAnimation(.easeOut(duration: 0.2).delay(0.06)) {
                        hstackScale = 1.0
                    }

                    // retrigger confetti sequence (locked inside)
                    fireConfetti()
                }

                Text("Di registrazione extra!")
                    .foregroundStyle(.black)
                    .opacity(0.3)
                    .fontWeight(.medium)
                    .padding(.top, 8)

                Spacer()

                Button(action: {
                    onDismiss?()
                    dismiss()
                }) {
                    Text("Ritira")
                        .foregroundStyle(.white)
                        .fontWeight(.medium)
                        .frame(height: 54)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 26)
                        .background {
                            Capsule()
                                .fill(.black)
                                .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
                        }
                }
            }
            .padding()

            // Confetti layers on top
            VStack {
                HStack {
                    ConfettiCannon(trigger: $counter1,
                                   num: 20,
                                   confettis: [.text("💎")],
                                   openingAngle: Angle(degrees: 0),
                                   closingAngle: Angle(degrees: 360),
                                   radius: 200)
                    Spacer()
                    ConfettiCannon(trigger: $counter2,
                                   num: 20,
                                   confettis: [.text("⭐")],
                                   openingAngle: Angle(degrees: 0),
                                   closingAngle: Angle(degrees: 360),
                                   radius: 200)
                }
                Spacer()
                HStack {
                    ConfettiCannon(trigger: $counter4,
                                   num: 20,
                                   confettis: [.text("⭐")],
                                   openingAngle: Angle(degrees: 0),
                                   closingAngle: Angle(degrees: 360),
                                   radius: 200)
                    Spacer()
                    ConfettiCannon(trigger: $counter3,
                                   num: 20,
                                   confettis: [.text("💎")],
                                   openingAngle: Angle(degrees: 0),
                                   closingAngle: Angle(degrees: 360),
                                   radius: 200)
                }
            }
            .padding(40)

            // big final fireworks in the center
            ConfettiCannon(trigger: $counter5,
                           num: 80,
                           confettis: [.text("💎"), .text("⭐")],
                           openingAngle: Angle(degrees: 0),
                           closingAngle: Angle(degrees: 360),
                           radius: 300)
        }
        .onAppear {
            // auto-fire once per appearance
            if !didAutoFire {
                didAutoFire = true
                fireConfetti()
            }
        }
    }

    /// Triggers the staged confetti sequence (0s, +0.3s, +0.6s, +0.9s, +1.2s)
    /// Locks further triggers until the whole sequence + buffer has completed.
    private func fireConfetti() {
        // guard: do not re-enter if already firing
        guard !isFiring else { return }

        // lock
        isFiring = true

        // ensure increments happen on main thread
        DispatchQueue.main.async {
            counter1 += 1 // immediate
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            counter4 += 1
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            counter2 += 1
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            counter3 += 1
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            counter5 += 1
        }

        // release lock after full sequence + buffer
        DispatchQueue.main.asyncAfter(deadline: .now() + sequenceDuration + buffer) {
            isFiring = false
        }
    }
}

struct GiftStreakView_Previews: PreviewProvider {
    static var previews: some View {
        GiftStreakView(amount: 120) { }
            .previewLayout(.sizeThatFits)
    }
}
