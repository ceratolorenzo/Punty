//
//  OnboardingFlow.swift
//  Punty
//
//  Created by Lorenzo Cerato on 17/09/25.
//

import Foundation
import SwiftUI

enum OnboardingStep {
    case landing
    case survey
    case notifications
    case gift
}

struct OnboardingFlow: View {
    @Binding var onboardingCompleted: Bool
    
    @EnvironmentObject private var authManager: AuthManager
    @EnvironmentObject private var purchaseManager: PurchaseManager
    
    @State private var currentStep: OnboardingStep = .landing
    @State private var showLoginSheet = false
    
    var body: some View {
        Group {
            switch currentStep {
            case .landing:
                LandingView(onContinueTapped: {
                    if authManager.isSignedIn {
                        // User is already signed in, skip login
                        withAnimation(.smooth(duration: 0.5)) {
                            currentStep = .survey
                        }
                    } else {
                        // Show login sheet
                        showLoginSheet = true
                    }
                })
                .sheet(isPresented: $showLoginSheet) {
                    LoginView(onContinue: {
                        // User successfully logged in or dismissed login
                        showLoginSheet = false
                        
                        if authManager.isSignedIn {
                            // Move to next step only if logged in
                            withAnimation(.smooth(duration: 0.5)) {
                                currentStep = .survey
                            }
                        }
                        // If not logged in, stay on landing page
                    })
                    .environmentObject(authManager)
                    .environmentObject(purchaseManager)
                    .presentationDetents([.medium])
                    .presentationCornerRadius(42)
                    .presentationDragIndicator(.hidden)
                }
                
            case .survey:
                SurveyView(onContinue: {
                    withAnimation(.smooth(duration: 0.5)) {
                        currentStep = .notifications
                    }
                })
                
            case .notifications:
                notificationOnboardingView()
                
            case .gift:
                GiftView(onContinue: {
                    Task {
                        await CoreDataManager.shared.createWelcomeNoteIfNeeded()

                        await MainActor.run {
                            withAnimation(.smooth(duration: 0.5)) {
                                onboardingCompleted = true
                            }
                        }
                    }
                })
            }
        }
        .onChange(of: authManager.isSignedIn) { isSignedIn in
            // If user signs out during onboarding, reset to landing
            if !isSignedIn && currentStep != .landing {
                withAnimation(.smooth(duration: 0.5)) {
                    currentStep = .landing
                }
            }
        }
    }
    
    @ViewBuilder
    private func notificationOnboardingView() -> some View {
        let config = NotificationOnboardingConfig(
            title: "Attiva le notifiche",
            content: "Ti avviseremo quando i tuoi appunti saranno pronti e ti avvertiremo se la registrazione si interrompe.",
            notifications: [
                (title: "Registrazione interrotta!", content: "Apri l'app per non perdere nulla."),
                (title: "Gli appunti sono pronti!", content: "Apri l'app per visualizzarli.")
            ],
            notificationTime: "Adesso",
            primaryButtonTitle: "Attiva notifiche",
            primaryButtonTitleAuthorized: "Notifiche già attive!",
            primaryButtonTitleDenied: "Vai a impostazioni",
            secondaryButtonTitle: "Più tardi"
        )
        
        NotificationOnboarding(config: config) {
            Image("SmallLogo")
                .resizable()
                .foregroundStyle(.background)
                .frame(width: 20, height: 20)
                .padding(10)
                .background(.primary)
                .clipShape(.rect(cornerRadius: 12))
        } onPermissionChanged: { isApproved in
            print("Notification permission changed: \(isApproved)")
        } onPrimaryButtonTap: {
            // Continue to gift screen
            withAnimation(.smooth(duration: 0.5)) {
                currentStep = .gift
            }
        } onSecondaryButtonTap: {
            // Skip notifications and continue to gift screen
            withAnimation(.smooth(duration: 0.5)) {
                currentStep = .gift
            }
        }
    }
}
