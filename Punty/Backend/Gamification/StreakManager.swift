//
//  StreakManager.swift
//  Punty
//
//  Created by Lorenzo Cerato on 26/09/25.
//

import Foundation
import Combine

@MainActor
final class StreakManager: ObservableObject {
    static let shared = StreakManager()

    // MARK: - Published (for future UI binding)
    @Published private(set) var currentStreak: Int = 0
    @Published private(set) var lastRecordedWeekStart: Date? = nil

    // MARK: - Persistence keys
    private let defaults = UserDefaults.standard
    private let kStreakCount = "weeklyStreak_count"
    private let kLastWeekStart = "weeklyStreak_lastWeekStart"
    
    private let kPendingGiftAmount = "weeklyStreak_pendingGiftAmount"
    private let kPendingGiftDate = "weeklyStreak_pendingGiftDate"

    // Use ISO calendar so weeks start on Monday
    private let calendar: Calendar = {
        var c = Calendar(identifier: .iso8601)
        c.timeZone = TimeZone.current
        return c
    }()

    private init() {
        loadFromDefaults()
    }

    // MARK: - Public API
    /// Call this whenever a recording/file is finalized.
    /// Only recordings with duration >= 600 seconds (10 minutes) will affect streak.
    /// - Parameters:
    ///   - duration: duration in seconds
    ///   - date: date when the recording was finalized (defaults to now)
    @discardableResult
    func recordIfEligible(duration: TimeInterval, at date: Date = Date()) async -> Bool {
        // Only count recordings of at least 10 minutes
        guard duration >= 600 else {
            // not eligible
            return false
        }

        let thisWeekStart = startOfWeek(for: date)

        if let lastWeek = lastRecordedWeekStart {
            // If same week -> already counted, no change
            if calendar.isDate(thisWeekStart, inSameDayAs: lastWeek) {
                return false
            }

            // compute number of whole weeks between lastWeek and thisWeekStart
            let daysBetween = calendar.dateComponents([.day], from: lastWeek, to: thisWeekStart).day ?? 0
            let weekDifference = daysBetween / 7

            if weekDifference == 1 {
                // consecutive week -> increment streak
                currentStreak += 1
                lastRecordedWeekStart = thisWeekStart
                saveToDefaults()
                
                // check if eligible for a gift
                Task {
                    let streak = self.currentStreak
                    if streak == 4 {
                        await PurchaseManager.shared.addCredits(amount: 120)
                        // register pending gift to be shown later in UI
                        self.registerPendingGift(amount: 120)
                    } else if streak > 4 && streak % 4 == 0 {
                        await PurchaseManager.shared.addCredits(amount: 240)
                        // register pending gift to be shown later in UI
                        self.registerPendingGift(amount: 240)
                    }
                }
                
                return true
            } else if weekDifference > 1 {
                // gap -> reset streak to 1 (this week counts as first)
                currentStreak = 1
                lastRecordedWeekStart = thisWeekStart
                saveToDefaults()
                return true
            } else if weekDifference < 0 {
                // user recorded an earlier week (backdated) -> don't change streak
                return false
            } else {
                // fallback
                currentStreak = 1
                lastRecordedWeekStart = thisWeekStart
                saveToDefaults()
                return true
            }
        } else {
            // First-ever eligible week
            currentStreak = 1
            lastRecordedWeekStart = thisWeekStart
            saveToDefaults()
            return true
        }
    }

    /// Forcefully reset the streak to zero.
    func reset() {
        currentStreak = 0
        lastRecordedWeekStart = nil
        saveToDefaults()
    }

    /// For admin/testing: set a specific streak and last week start
    func forceSet(streak: Int, lastWeekStart: Date?) {
        currentStreak = max(0, streak)
        lastRecordedWeekStart = lastWeekStart
        saveToDefaults()
    }

    // MARK: - Helpers

    private func startOfWeek(for date: Date) -> Date {
        // dateInterval(of: .weekOfYear, ...) with iso8601 calendar yields a start on Monday
        if let interval = calendar.dateInterval(of: .weekOfYear, for: date) {
            // normalize to start of day for consistency
            return calendar.startOfDay(for: interval.start)
        }
        return calendar.startOfDay(for: date)
    }
    
    // MARK: - Pending gift helpers
    /// Persist a pending gift so UI can show it later (when user returns to ContentView or app becomes active).
    func registerPendingGift(amount: Int) {
        defaults.set(amount, forKey: kPendingGiftAmount)
        defaults.set(Date().timeIntervalSince1970, forKey: kPendingGiftDate)
        // do not publish or show UI here — we only mark it as pending
    }

    /// Returns the currently pending gift amount (or nil if none)
    var pendingGiftAmount: Int? {
        if defaults.object(forKey: kPendingGiftAmount) != nil {
            return defaults.integer(forKey: kPendingGiftAmount)
        }
        return nil
    }

    /// Consume (read + clear) the pending gift. Returns the amount consumed (or nil).
    @discardableResult
    func consumePendingGift() -> Int? {
        guard let amount = pendingGiftAmount else { return nil }
        defaults.removeObject(forKey: kPendingGiftAmount)
        defaults.removeObject(forKey: kPendingGiftDate)
        return amount
    }

    // MARK: - Persistence

    private func saveToDefaults() {
        defaults.set(currentStreak, forKey: kStreakCount)
        if let last = lastRecordedWeekStart {
            defaults.set(last.timeIntervalSince1970, forKey: kLastWeekStart)
        } else {
            defaults.removeObject(forKey: kLastWeekStart)
        }
    }

    private func loadFromDefaults() {
        let savedCount = defaults.integer(forKey: kStreakCount)
        currentStreak = savedCount

        if defaults.object(forKey: kLastWeekStart) != nil {
            let ts = defaults.double(forKey: kLastWeekStart)
            lastRecordedWeekStart = Date(timeIntervalSince1970: ts)
        } else {
            lastRecordedWeekStart = nil
        }
    }
}
