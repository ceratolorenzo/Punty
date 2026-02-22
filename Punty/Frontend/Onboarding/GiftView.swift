//
//  GiftView.swift
//  Punty
//
//  Created by Lorenzo Cerato on 17/09/25.
//

import SwiftUI
import ConfettiSwiftUI
import RevenueCat
import RevenueCatUI

struct GiftView: View {
    var onContinue: () -> Void

    @State private var showPaywallView: Bool = false

    @State private var titleProgress: CGFloat = 0
    @State private var descriptionProgress: CGFloat = 0
    @State private var opacityProgress: CGFloat = 0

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

    // small tap animation state for the gift image
    @State private var imageScale: CGFloat = 1.0

    // total duration of the staged sequence (last dispatch is at +1.2)
    private let sequenceDuration: TimeInterval = 1.2
    // small safety buffer before allowing retrigger
    private let buffer: TimeInterval = 0.3

    var body: some View {
        ZStack {
            VStack(spacing: 12) {
                Image("gift")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 190)
                    .padding(.top, 12)
                    .scaleEffect(imageScale)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        // ignore taps while firing
                        guard !isFiring else { return }

                        // small tap animation
                        withAnimation(.interactiveSpring(response: 0.25, dampingFraction: 0.6, blendDuration: 0)) {
                            imageScale = 0.9
                        }
                        withAnimation(.easeOut(duration: 0.18).delay(0.06)) {
                            imageScale = 1.0
                        }

                        // trigger confetti sequence
                        fireConfetti()
                    }

                HStack(spacing: 2) {
                    Image(systemName: "laurel.leading")
                        .font(.system(size: 24))
                        .fontWeight(.black)

                    Text("10")
                        .font(.system(size: 28))
                        .fontWeight(.semibold)

                    Image(systemName: "laurel.trailing")
                        .font(.system(size: 24))
                        .fontWeight(.black)
                }
                .foregroundStyle(.black)
                .opacity(0.5)
                .padding(.vertical, 16)
                .padding(.horizontal, 12)
                .background {
                    Capsule()
                        .goldenMaterial(border: 4)
                }
                .padding(.top)
                .opacity(opacityProgress)

                Text("Hai sbloccato 10 ore gratuite!")
                    .textRenderer(TitleTextRenderer(progress: titleProgress))
                    .font(.largeTitle)
                    .fontWeight(.semibold)
                    .multilineTextAlignment(.center)

                Text("Inizia subito con 10 ore di registrazione gratuite. Da qui in avanti riceverai 5 ore in regalo ogni mese per continuare a prendere appunti senza pensieri.")
                    .multilineTextAlignment(.center)
                    .fontWeight(.semibold)
                    .font(.system(size: 14))
                    .frame(width: min(UIScreen.main.bounds.width * 0.9, 340))
                    .opacity(descriptionProgress)

                Spacer()
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal)
            .background(Color(hex: "f4f4f4"))
            .overlay(alignment: .bottom) {
                VStack(spacing: 20) {
                    Button {
                        onContinue()
                    } label: {
                        HStack {
                            Spacer()
                            Text("Inizia subito")
                                .fontWeight(.semibold)
                            Spacer()
                        }
                        .foregroundStyle(.white)
                        .fontWeight(.medium)
                        .frame(height: 54)
                        .background {
                            Capsule()
                                .skyMaterial()
                        }
                        .padding(.horizontal)
                    }

                    Button {
                        showPaywallView = true
                    } label: {
                        Text("Scopri i piani premium")
                            .foregroundStyle(.black)
                            .fontWeight(.medium)
                    }
                }
                .padding(.bottom)
            }
            .task {
                withAnimation(.smooth(duration: 2)) {
                    titleProgress = 1
                }

                withAnimation(.smooth(duration: 1).delay(0.2)) {
                    descriptionProgress = 0.3
                }

                withAnimation(.smooth(duration: 1).delay(0.4)) {
                    opacityProgress = 1
                }
            }

            // Confetti layers on top (same staged setup as GiftStreakView)
            VStack {
                HStack {
                    ConfettiCannon(trigger: $counter1,
                                   num: 20,
                                   confettis: [.text("💎"), .text("🎁")],
                                   openingAngle: Angle(degrees: 0),
                                   closingAngle: Angle(degrees: 360),
                                   radius: 200)
                    Spacer()
                    ConfettiCannon(trigger: $counter2,
                                   num: 20,
                                   confettis: [.text("⭐"), .text("🎁")],
                                   openingAngle: Angle(degrees: 0),
                                   closingAngle: Angle(degrees: 360),
                                   radius: 200)
                }
                Spacer()
                HStack {
                    ConfettiCannon(trigger: $counter4,
                                   num: 20,
                                   confettis: [.text("⭐"), .text("🎁")],
                                   openingAngle: Angle(degrees: 0),
                                   closingAngle: Angle(degrees: 360),
                                   radius: 200)
                    Spacer()
                    ConfettiCannon(trigger: $counter3,
                                   num: 20,
                                   confettis: [.text("💎"), .text("🎁")],
                                   openingAngle: Angle(degrees: 0),
                                   closingAngle: Angle(degrees: 360),
                                   radius: 200)
                }
            }
            .padding(40)

            ConfettiCannon(trigger: $counter5,
                           num: 80,
                           confettis: [.text("💎"), .text("⭐"), .text("🎁")],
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
        .sheet(isPresented: $showPaywallView) {
            PaywallView()
                .presentationCornerRadius(42)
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

#Preview {
    GiftView(onContinue: {})
}
