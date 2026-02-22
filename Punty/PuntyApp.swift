//
//  PuntyApp.swift
//  Punty
//
//  Created by Lorenzo Cerato on 01/05/25.
//

import SwiftUI
import SwiftWhisper
import GoogleSignIn
import UserNotifications
import BackgroundTasks

import RevenueCat

@main
struct PuntyApp: App {
    @StateObject private var transcriptionManager = TranscriptionManager()
    @StateObject private var coreDataManager = CoreDataManager.shared
    @StateObject private var authManager = AuthManager.shared
    
    @StateObject private var purchaseManager: PurchaseManager
    
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @State private var isCheckingAuth = true
    
    @AppStorage("onboardingCompleted") private var onboardingCompleted = false
    
    init() {
        let purchaseManager = PurchaseManager.shared
        self._purchaseManager = StateObject(wrappedValue: purchaseManager)
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                if isCheckingAuth {
                    LoadingView()
                } else if !authManager.isSignedIn || !onboardingCompleted {
                    // Show onboarding flow for non-logged in users or users who haven't completed onboarding
                    OnboardingFlow(
                        onboardingCompleted: $onboardingCompleted
                    )
                    .environmentObject(authManager)
                    .environmentObject(purchaseManager)
                } else if authManager.isSignedIn && onboardingCompleted {
                    // Main app content for logged in users who completed onboarding
                    if coreDataManager.isStoreLoaded {
                        ContentView()
                            .environment(\.managedObjectContext, coreDataManager.context)
                            .environmentObject(transcriptionManager)
                            .environmentObject(authManager)
                            .environmentObject(purchaseManager)
                            .environmentObject(StreakManager.shared)
                            .onAppear {
                                transcriptionManager.viewContext = coreDataManager.context
//                                Task {
//                                    await transcriptionManager.recoverPendingNotes()
//                                }
                            }
                    } else {
                        LoadingView()
                    }
                }
            }
            .animation(.smooth(duration: 0.3), value: isCheckingAuth)
            .animation(.smooth(duration: 0.3), value: authManager.isSignedIn)
            .animation(.smooth(duration: 0.3), value: onboardingCompleted)
            .animation(.smooth(duration: 0.3), value: coreDataManager.isStoreLoaded)
            .task {
                // Check authentication status on app launch
                await checkAuthStatus()
            }
        }
    }
    
    private func checkAuthStatus() async {
        // Add any initial auth checks here if needed
        // For now, just end the loading state
        try? await Task.sleep(for: .milliseconds(100))
        await MainActor.run {
            isCheckingAuth = false
        }
    }
}

class AppDelegate: NSObject, UIApplicationDelegate {
    var transcriptionManager: TranscriptionManager?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        NotificationManager.shared.endAllActivities() //End all live activities
        
        transcriptionManager = TranscriptionManager()

        // RevenueCat configuration
        Purchases.logLevel = .debug
        
        // IMPORTANT: Always start with nil appUserID, let RevenueCat generate anonymous ID first
        // We'll call Purchases.shared.logIn() later when user authenticates
        print("Configuring RevenueCat with anonymous user (appUserID: nil)")
        Purchases.configure(withAPIKey: "appl_vEdXkYhsrMokIqubivwuuPOKYWS", appUserID: nil)
        
        // Log the initial appUserID that RevenueCat generates
        let initialAppUserId = Purchases.shared.appUserID
        print("RevenueCat initial anonymous appUserID: \(initialAppUserId)")
        
        // If user is already logged in, identify them with RevenueCat immediately
        if let serverUserId = IdentityStore.getServerUserId() {
            print("User already logged in, calling RevenueCat logIn for serverUserId: \(serverUserId)")
            Task {
                do {
                    let (customerInfo, created) = try await Purchases.shared.logIn(serverUserId)
                    let newAppUserId = Purchases.shared.appUserID
                    print("RevenueCat logIn result: created=\(created), new appUserID=\(newAppUserId)")
                    
                    // Send the mapping to server
                    await PurchaseManager.shared.sendRevenueCatAppUserIdToServer(appUserId: newAppUserId)
                } catch {
                    print("RevenueCat logIn failed during app launch: \(error)")
                }
            }
        }

        // Register background tasks (unchanged)
        BGTaskScheduler.shared.register(forTaskWithIdentifier: "com.punty.transcription", using: nil) { task in
            self.handleTranscriptionTask(task: task as! BGProcessingTask)
        }

        BGTaskScheduler.shared.register(forTaskWithIdentifier: "com.punty.audioProcessing", using: nil) { task in
            self.handleAudioProcessingTask(task: task as! BGProcessingTask)
        }

        return true
    }

    // MARK: - URL handling for Google Sign-In
    // This lets the Google SDK handle the incoming OAuth redirect.
    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey : Any] = [:]) -> Bool {
        // Let the Google SDK try to handle the URL first.
        if GIDSignIn.sharedInstance.handle(url) {
            return true
        }

        // Add other URL handlers here if you have them (e.g., deep links).
        return false
    }

    // MARK: - BG task handlers (unchanged)
    private func handleTranscriptionTask(task: BGProcessingTask) {
        transcriptionManager?.scheduleTranscriptionTask()
        task.expirationHandler = { [weak self] in
            self?.transcriptionManager?.abortProcessing()
        }
        Task {
            await transcriptionManager?.resumeRecordingIfNeeded()
            task.setTaskCompleted(success: true)
        }
    }

    private func handleAudioProcessingTask(task: BGProcessingTask) {
        transcriptionManager?.scheduleAudioProcessingTask()
        task.expirationHandler = { [weak self] in
            self?.transcriptionManager?.abortProcessing()
        }
        Task {
            await transcriptionManager?.resumeFileProcessingIfNeeded()
            task.setTaskCompleted(success: true)
        }
    }
}
