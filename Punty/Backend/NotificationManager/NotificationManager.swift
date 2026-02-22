import Foundation
import UserNotifications

#if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
import ActivityKit
import WidgetKit
#endif

/*
     Use case:
     NotificationManager.shared.scheduleLocalNotification(
         title: "La tua nota è pronta!",
         body: "Apri l'app per visualizzarla.",
         inSeconds: 2
     )
     
     Live Activity usage:
     NotificationManager.shared.startRecordingActivity()
     NotificationManager.shared.updateActivityStatus(.transcribing)
     NotificationManager.shared.endRecordingActivity()
*/

class NotificationManager {
    static let shared = NotificationManager()
    
    // Track the current activity - only available on iOS 16.1+
    #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
    @available(iOS 16.1, *)
    private var currentActivity: Activity<RecordingAttributes>?
    #endif

    private init() {} // Previene istanziazioni esterne
    
    // Metodo per ottenere lo stato attuale delle notifiche
    func getNotificationSettings(completion: @escaping (UNAuthorizationStatus) -> Void) {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            completion(settings.authorizationStatus)
        }
    }

    // Metodo per cancellare tutte le notifiche programmate
    func cancelAllNotifications() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        print("🔔 Tutte le notifiche sono state cancellate")
    }

    /// Invia una notifica locale dopo un certo numero di secondi
    func scheduleLocalNotification(title: String, body: String, inSeconds: TimeInterval) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: inSeconds, repeats: false)

        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: trigger
        )

        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("Errore nell'aggiungere la notifica: \(error.localizedDescription)")
            } else {
                print("✅ Notifica programmata in \(inSeconds) secondi")
            }
        }
    }
    
    func scheduleWeeklyNotification(
        title: String,
        body: String,
        weekday: Int,
        hour: Int,
        minute: Int
    ) {
        var dateComponents = DateComponents()
        dateComponents.weekday = weekday      // 1 = Sunday, 2 = Monday, ..., 7 = Saturday
        dateComponents.hour = hour
        dateComponents.minute = minute

        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: trigger
        )

        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("❌ Errore nella notifica settimanale: \(error.localizedDescription)")
            } else {
                print("✅ Notifica settimanale schedulata per il giorno \(weekday) alle \(hour):\(minute)")
            }
        }
    }
    
    // MARK: - Live Activity Management (iOS 16.1+ only)
    
    /// Starts a new recording Live Activity
    func startRecordingActivity() {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        guard #available(iOS 16.1, *) else {
            print("⚠️ Live Activities require iOS 16.1+")
            return
        }
        
        // Check if Live Activities are supported and enabled
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            print("❌ Live Activities are not enabled")
            return
        }
        
        // End any existing activity first
        endRecordingActivity()
        
        let recordingAttributes = RecordingAttributes()
        let initialContentState = RecordingAttributes.ContentState(status: .recording)
        
        do {
            let activity = try Activity<RecordingAttributes>.request(
                attributes: recordingAttributes,
                contentState: initialContentState
            )
            self.currentActivity = activity
            print("✅ Live Activity started successfully. ID: \(activity.id)")
        } catch {
            print("❌ Error starting Live Activity: \(error.localizedDescription)")
        }
        #else
        print("⚠️ Live Activities not available on this platform")
        #endif
    }
    
    /// Updates the current Live Activity status
    func updateActivityStatus(_ status: Status) {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        guard #available(iOS 16.1, *) else {
            print("⚠️ Live Activities require iOS 16.1+")
            return
        }
        
        guard let activity = currentActivity else {
            print("❌ No active Live Activity to update")
            return
        }
        
        let updatedContentState = RecordingAttributes.ContentState(status: status)
        
        Task {
            await activity.update(using: updatedContentState)
            print("✅ Live Activity updated to status: \(status.rawValue)")
        }
        #else
        print("⚠️ Live Activities not available on this platform")
        #endif
    }
    
    /// Ends the current Live Activity
    func endRecordingActivity() {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        guard #available(iOS 16.1, *) else {
            return
        }
        
        guard let activity = currentActivity else {
            return // No activity to end
        }
        
        Task {
            await activity.end(dismissalPolicy: .immediate)
            print("✅ Live Activity ended")
        }
        
        currentActivity = nil
        #endif
    }
    
    func endAllActivities() {
            #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
            guard #available(iOS 16.1, *) else {
                return
            }
            
            Task {
                // Iterate over all active activities for the RecordingAttributes type
                for activity in Activity<RecordingAttributes>.activities {
                    // End each activity immediately
                    await activity.end(dismissalPolicy: .immediate)
                    print("✅ Cleaned up stale Live Activity: \(activity.id)")
                }
                
                // Also ensure the in-memory reference is cleared
                self.currentActivity = nil
            }
            #endif
    }
    
    /// Check if there's an active Live Activity
    var hasActiveActivity: Bool {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        if #available(iOS 16.1, *) {
            return currentActivity != nil
        }
        #endif
        return false
    }
    
    /// Get the current activity status
    var currentActivityStatus: Status? {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
        if #available(iOS 16.1, *) {
            return currentActivity?.contentState.status
        }
        #endif
        return nil
    }
}
