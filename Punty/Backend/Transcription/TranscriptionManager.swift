import Foundation
import AVFoundation
import Combine
import SwiftUI
import SwiftWhisper
import AudioKit
import CoreData
import UIKit
import UserNotifications
import ActivityKit
import BackgroundTasks

// MARK: - JSON Data Models
struct TranscriptionBlock: Codable {
    let start: Int
    let end: Int
    let text: String
}

struct TranscriptionData: Codable {
    let transcription_blocks: [TranscriptionBlock]
}

actor WhisperWorker {
    private let whisper: Whisper
    init(_ whisper: Whisper) { self.whisper = whisper }

    func transcribe(frames: [Float]) async throws -> String {
        let segments = try await whisper.transcribe(audioFrames: frames)
        return segments.map(\.text)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension Notification.Name {
    static let puntyNoMinutesLeft = Notification.Name("Punty.NoMinutesLeft")
    static let puntyMinutesExceeded = Notification.Name("Punty.MinutesExceeded")
    static let puntyContinueRecording = Notification.Name("puntyContinueRecording")
}

class TranscriptionManager: NSObject, ObservableObject {
    // Published Properties
    @Published var isRecording = false
    @Published var isPaused = false
    @Published var isProcessing = false
    @Published var accumulatedTranscript: String = ""
    @Published var recordingTime: TimeInterval = 0
    @Published var isFinalized = false
    @Published var isDataReady = false
    @Published var currentNoteID: UUID?
    @Published var isTranscriptionComplete = false
    @Published var audioSamples: [Float] = []
    @Published var recentlyCreatedNoteID: UUID? = nil
    
    @Published var isAudioFileMode = false
    @Published var audioFileName: String = ""
    @Published var audioFileDuration: TimeInterval = 0
    @Published var audioFileURL: URL?
    @Published var fileProcessingProgress: Double = 0.0
    @Published var isFileProcessing = false
    
    @Published var totalChunks: Int = 0
    @Published var processedChunks: Int = 0
    @Published var currentChunk: Int? = nil
    @Published var pendingNoteID: UUID? = nil
    
    @Published var minutesLeftAtRecordingStart: Int? = nil
    @Published var hasShown5MinuteWarning = false
    @Published var isCompletingFromNoteView = false
    
    @Published var selectedCategoryName: String? = nil
    @Published var selectedCategoryHue: Double = 0.0
    @Published var isCategorySelected = false
    
    @Published var isContinuingNote = false
    private var continuedNoteInitialTime: TimeInterval = 0
    
    @Published var isStreaming = false
    @Published var streamingText: String = ""

    private var minutesCheckTimer: Timer?
    
    @Published var wasInterrupted = false
    @Published var interruptionMessage: String = ""
    private var audioSessionObservers: [NSObjectProtocol] = []
    private var lastKnownRecordingState = false
    private var routeChangeObserver: NSObjectProtocol?
    
    var formattedDuration: String {
        let minutes = Int(audioFileDuration) / 60
        let seconds = Int(audioFileDuration) % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
    
    private var whisperWorker: WhisperWorker?
    private let transcribeLock = TranscribeLock()
    
    // Private Properties
    private var audioRecorder: AVAudioRecorder?
    private var recordingTimer: Timer?
    private var chunkTimer: Timer?
    private var audioLevelTimer: Timer?
    private let chunkDuration: TimeInterval = 30.0
    private var transcriptionGap: TimeInterval = 10.0
    private var savedAudioURLForCurrentNote: URL? = nil

    /// Timestamp bookkeeping for enforcing the gap
    private var lastTranscriptionStart: Date? = nil
    private var lastTranscriptionEnd: Date? = nil
    
    // Parallel processing approach
    private var processingChunks: [URL] = []
    private var audioChunks: [URL] = []
    private var currentlyTranscribingChunksCount: Int = 0
    
    // NEW: JSON transcription tracking
    private var transcriptionBlocks: [TranscriptionBlock] = []
    private var currentChunkNumber: Int = 0
    
    private var whisper: Whisper?
    private let modelBaseName = "small"
    private var isModelLoaded = false
    private var isAudioSessionSetup = false
    
    private var backgroundTaskIdentifier: UIBackgroundTaskIdentifier = .invalid
    
    // Storage for completed transcription and audio data
    private var completedTranscription: String = ""
    private var completedAudioFileURL: URL? = nil
    private var isTranscriptionReady = false
    
    var viewContext: NSManagedObjectContext?
    
    override init() {
        super.init()
        loadWhisperModel()
    }
    
    init(whisper: Whisper?) {
        super.init()
        self.whisper = whisper
        self.isModelLoaded = whisper != nil
    }
    
    deinit {
        removeAudioSessionObservers()
        stopRecordingMonitor()
        minutesCheckTimer?.invalidate()
    }
    
    var formattedRecordingTime: String {
        let minutes = Int(recordingTime) / 60
        let seconds = Int(recordingTime) % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
    
    var jsonTranscription: String {
        return generateJSONFromBlocks()
    }
    
    func getCompletedAudioFileURL() -> URL? {
        return completedAudioFileURL
    }
    
    private func generateJSONFromBlocks() -> String {
        let sortedBlocks = transcriptionBlocks.sorted { $0.start < $1.start }
        
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted]
            let jsonData = try encoder.encode(sortedBlocks)
            return String(data: jsonData, encoding: .utf8) ?? "[]"
        } catch {
            print("âš ï¸ JSON encoding failed: \(error.localizedDescription)")
            return "[]"
        }
    }
    
    private func loadWhisperModel() {
        do {
            if let modelURL = Bundle.main.url(forResource: modelBaseName, withExtension: "bin") {
                let params = WhisperParams(strategy: .greedy)
                params.language = .italian
                whisper = try Whisper(fromFileURL: modelURL, withParams: params)
                
                //whisper?.cancel()

                isModelLoaded = true
                whisperWorker = WhisperWorker(whisper!)
                print("âœ… Whisper model loaded successfully")
            } else {
                print("âŒ Base model file not found: \(modelBaseName).bin")
                whisper = nil
                isModelLoaded = false
            }
        } catch {
            print("âŒ Error loading Whisper model: \(error.localizedDescription)")
            whisper = nil
            isModelLoaded = false
        }
    }
    
    // EXACT COPY from old working version
    private func setupAudioSession() {
        guard !isAudioSessionSetup else { return }
        
        let session = AVAudioSession.sharedInstance()
        do {
            print("ðŸ”¥ Configuring audio session...")
            
            // First deactivate any existing session to avoid conflicts
            try session.setActive(false, options: .notifyOthersOnDeactivation)
            
            // Use the same configuration as your working MainViewModel
            try session.setCategory(.playAndRecord, mode: .default, options: [.allowBluetooth, .defaultToSpeaker])
            print("âœ… Audio session category set")
            
            // CRITICAL FIX: Use the same buffer duration and sample rate as MainViewModel
            try session.setPreferredIOBufferDuration(0.01)
            try session.setPreferredSampleRate(16000.0) // Match exactly with recording settings
            print("âœ… Audio session parameters set")
            
            // Activate with proper options
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            
            isAudioSessionSetup = true
            print("âœ… Audio session set up successfully")
            print("ðŸŽ¤ Actual sample rate after setup: \(session.sampleRate)")
            
        } catch {
            let errorCode = (error as NSError).code
            print("âŒ Failed to set up audio session: \(error.localizedDescription) (code: \(errorCode))")
            
            // Provide more specific error messages based on common error codes
            var errorMessage = "Failed to set up audio session: \(error.localizedDescription)"
            
            switch errorCode {
            case -50:
                errorMessage = "Audio session error: Another app might be using the audio. Please close other audio apps and try again."
            case -54:
                errorMessage = "Audio session error: Permission denied. Please check microphone permissions in Settings."
            case 561015905:
                errorMessage = "Audio session error: Hardware not available. Please check your device's audio settings."
            default:
                break
            }
            
            isAudioSessionSetup = false
        }
    }
    
    private func setupAudioSessionObservers() {
        // Remove any existing observers to prevent duplicates
        removeAudioSessionObservers()
        
        // Audio interruption observer
        let interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            self?.handleAudioSessionInterruption(notification)
        }
        
        // Route change observer (detects when audio route changes)
        let routeChangeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            self?.handleRouteChange(notification)
        }
        
        // Media services were reset observer
        let mediaServicesResetObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] _ in
            self?.handleMediaServicesReset()
        }
        
        // Silence secondary audio hint observer (when another app starts playing)
        let silenceObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.silenceSecondaryAudioHintNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            self?.handleSilenceHint(notification)
        }
        
        audioSessionObservers = [interruptionObserver, routeChangeObserver, mediaServicesResetObserver, silenceObserver]
        self.routeChangeObserver = routeChangeObserver
        
        print("âœ… Audio session observers set up")
    }
    
    private func saveAudioDataToDisk(_ data: Data, suggestedName: String? = nil, noteID: UUID? = nil) -> URL? {
        do {
            let fm = FileManager.default
            let docs = try fm.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            let dir = docs.appendingPathComponent("PuntyAudio", isDirectory: true)
            if !fm.fileExists(atPath: dir.path) {
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            }

            let filename: String
            if let id = noteID {
                filename = "\(id.uuidString).m4a"             // deterministic name tied to noteID
            } else if let suggested = suggestedName, !suggested.isEmpty {
                filename = suggested.hasSuffix(".m4a") ? suggested : suggested + ".m4a"
            } else {
                filename = UUID().uuidString + ".m4a"
            }

            let fileURL = dir.appendingPathComponent(filename)
            try data.write(to: fileURL, options: .atomic)

            print("✅ Saved audio to: \(fileURL.path)")
            print("   File size: \(data.count) bytes")
            return fileURL
        } catch {
            print("❌ saveAudioDataToDisk failed: \(error.localizedDescription)")
            return nil
        }
    }

    
    private func removeAudioSessionObservers() {
        audioSessionObservers.forEach {
            NotificationCenter.default.removeObserver($0)
        }
        audioSessionObservers.removeAll()
        
        if let routeObserver = routeChangeObserver {
            NotificationCenter.default.removeObserver(routeObserver)
            routeChangeObserver = nil
        }
    }
    
    private func handleAudioSessionInterruption(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let typeValue = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else {
            return
        }
        
        switch type {
        case .began:
            print("ðŸ”´ Audio session interruption began")
            handleInterruptionBegan()
            
        case .ended:
            print("ðŸŸ¢ Audio session interruption ended")
            if let optionsValue = userInfo[AVAudioSessionInterruptionOptionKey] as? UInt {
                let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue)
                handleInterruptionEnded(shouldResume: options.contains(.shouldResume))
            } else {
                handleInterruptionEnded(shouldResume: false)
            }
            
        @unknown default:
            print("âš ï¸ Unknown audio session interruption type")
        }
    }
    
    private func handleInterruptionBegan() {
        guard isRecording else { return }
        
        print("âš ï¸ Recording interrupted by another app")
        
        // Store the current state
        wasInterrupted = true
        lastKnownRecordingState = isRecording && !isPaused
        
        // Pause the recording to save current chunk
        if !isPaused {
            interruptionMessage = "Recording paused: Another app is using the microphone"
            
            // Force pause and save current chunk
            if let recorder = audioRecorder, recorder.isRecording {
                let chunkURL = recorder.url
                recorder.stop()
                audioRecorder = nil
                
                print("ðŸ’¾ Saving interrupted chunk: \(chunkURL.lastPathComponent)")
                audioChunks.append(chunkURL)
                processingChunks.append(chunkURL)
                processChunk(at: chunkURL)
            }
            
            isPaused = true
            updateLiveActivity()
            
            // Send notification to user
            NotificationManager.shared.scheduleLocalNotification(
                title: "Registrazione interrotta",
                body: "Il microfono è in uso da un'altra app. Tocca per riprendere la registrazione.",
                inSeconds: 1
            )
        }
    }

    private func handleInterruptionEnded(shouldResume: Bool) {
        guard wasInterrupted else { return }
        
        print("âœ… Audio interruption ended. Should resume: \(shouldResume)")
        
        wasInterrupted = false
        interruptionMessage = ""
        
        if shouldResume && lastKnownRecordingState && isRecording {
            // Notify user that they can resume
            NotificationManager.shared.scheduleLocalNotification(
                title: "Microfono disponibile",
                body: "La registrazione può essere ripresa.",
                inSeconds: 1
            )
        }
    }

    private func handleRouteChange(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let reasonValue = userInfo[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue) else {
            return
        }
        
        // Check if we're recording and if the route change might affect recording
        guard isRecording else { return }
        
        switch reason {
        case .newDeviceAvailable, .oldDeviceUnavailable:
            print("ðŸŽ§ Audio route changed: \(reason.rawValue)")
            // Verify recording is still active
            validateRecordingState()
            
        case .categoryChange:
            print("ðŸ“± Audio category changed")
            // Another app might have changed the audio category
            validateRecordingState()
            
        default:
            break
        }
    }

    private func handleMediaServicesReset() {
        print("ðŸ”„ Media services were reset")
        
        if isRecording {
            // Need to reconfigure everything
            isAudioSessionSetup = false
            setupAudioSession()
            
            if !isPaused {
                // Try to continue recording with a new chunk
                if audioRecorder == nil || !audioRecorder!.isRecording {
                    startNewChunkRecording()
                }
            }
        }
    }

    private func handleSilenceHint(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let typeValue = userInfo[AVAudioSessionSilenceSecondaryAudioHintTypeKey] as? UInt,
              let type = AVAudioSession.SilenceSecondaryAudioHintType(rawValue: typeValue) else {
            return
        }
        
        switch type {
        case .begin:
            print("ðŸ”‡ Another app started playing audio")
            // Don't necessarily pause, but validate our state
            validateRecordingState()
            
        case .end:
            print("ðŸ”Š Another app stopped playing audio")
            validateRecordingState()
            
        @unknown default:
            break
        }
    }

    func toggleRecording() {
        if isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }
    
    func startRecording() {
        self.startRecordingInternal()
    }
    
    // New internal start after minutes have been fetched/validated
    private func startRecordingInternal() {
        setupAudioSessionObservers()
        setupAudioSession()
        
        guard isAudioSessionSetup else {
            print("⚠️ Cannot start recording - audio session not setup")
            return
        }
        
        Task { @MainActor in
            wasInterrupted = false
            interruptionMessage = ""
            hasShown5MinuteWarning = false

            // Reset recording-related state (but preserve transcript if continuing)
            let preservedTranscript = isContinuingNote ? accumulatedTranscript : ""
            let preservedBlocks = isContinuingNote ? transcriptionBlocks : []
            let preservedChunkNumber = isContinuingNote ? currentChunkNumber : 0
            let preservedNoteID = isContinuingNote ? currentNoteID : nil
            
            resetRecordingState()
            
            if isContinuingNote {
                // Restore preserved data
                accumulatedTranscript = preservedTranscript
                transcriptionBlocks = preservedBlocks
                currentChunkNumber = preservedChunkNumber
                currentNoteID = preservedNoteID
            } else {
                // Only create a new pending note if NOT continuing
                accumulatedTranscript = ""
                await createPendingNote()
            }

            // Fetch available minutes
            await fetchAndStoreAvailableMinutes()

            // Proceed to start recording
            isRecording = true
            startLiveActivity()
            startNewChunkRecording()
            startTimers()
            startRecordingMonitor()
            scheduleTranscriptionTask()
        }
    }
    
    @MainActor
    private func createPendingNote() async {
        guard let context = viewContext else {
            print("❌ No viewContext available for creating pending note")
            return
        }
        
        let noteID = UUID()
        
        context.performAndWait {
            let newNote = Note(context: context)
            newNote.id = noteID
            newNote.createdAt = Date()
            newNote.updatedAt = Date()
            newNote.title = ""
            newNote.content = ""
            newNote.transcription = ""
            newNote.audioFileURL = nil
            newNote.isPending = true  // Mark as pending
            
            do {
                try context.save()
                print("✅ Created pending note with ID: \(noteID)")
                
                // Store the ID for this recording session
                self.currentNoteID = noteID
                self.pendingNoteID = noteID
                // DON'T SET: self.recentlyCreatedNoteID = noteID
            } catch {
                print("❌ Failed to create pending note: \(error.localizedDescription)")
            }
        }
    }
    
    @MainActor
    private func fetchAndStoreAvailableMinutes() async {
        guard let url = URL(string: "https://punty-server-ezyw.onrender.com/credits/status") else {
            print("fetchAndStoreAvailableMinutes -> invalid URL")
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 30

        // Prefer server JWT if present
        if let jwt = IdentityStore.getAuthJWT() {
            request.setValue("Bearer \(jwt)", forHTTPHeaderField: "Authorization")
            print("fetchAndStoreAvailableMinutes -> using JWT auth")
        } else if let fallback = IdentityStore.getServerUserId() {
            // Add userId as query parameter for fallback auth
            var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            components?.queryItems = [URLQueryItem(name: "userId", value: fallback)]
            if let newURL = components?.url {
                request.url = newURL
                print("fetchAndStoreAvailableMinutes -> using fallback userId: \(fallback)")
            }
        }

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                print("fetchAndStoreAvailableMinutes -> unexpected response type")
                return
            }

            let bodyStr = String(data: data, encoding: .utf8) ?? "<non-utf8>"

            switch http.statusCode {
            case 200..<300:
                if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let subscription = json["subscription"] as? [String: Any],
                   let creditsRemaining = subscription["creditsRemaining"] as? Int {
                    
                    self.minutesLeftAtRecordingStart = creditsRemaining
                    print("fetchAndStoreAvailableMinutes -> success: \(creditsRemaining) minutes available")
                }

            case 202:
                print("fetchAndStoreAvailableMinutes -> subscription pending")
                // Set a reasonable default or handle pending state
                self.minutesLeftAtRecordingStart = 0

            default:
                print("fetchAndStoreAvailableMinutes -> server error \(http.statusCode): \(bodyStr)")
            }
        } catch {
            print("fetchAndStoreAvailableMinutes -> network error: \(error.localizedDescription)")
        }
    }

    func stopRecording() {
        guard isRecording else { return }
        
        print("Stop recording requested.")
        isRecording = false
        stopLiveActivity()
        
        // Stop monitoring
        stopRecordingMonitor()
        
        // Remove audio session observers
        removeAudioSessionObservers()
        
        // Reset interruption state
        wasInterrupted = false
        interruptionMessage = ""

        DispatchQueue.main.async {
            print("Recording stopped by user. Setting isProcessing = true for post-processing.")
            self.isProcessing = true
        }

        recordingTimer?.invalidate()
        chunkTimer?.invalidate()

        if let recorder = audioRecorder, recorder.isRecording {
            let chunkURL = recorder.url
            recorder.stop()
            print("Finalizing last chunk due to stop: \(chunkURL.lastPathComponent)")
            audioChunks.append(chunkURL)
            processingChunks.append(chunkURL)
            processChunk(at: chunkURL)
        }
        audioRecorder = nil

        if processingChunks.isEmpty && currentlyTranscribingChunksCount == 0 {
            print("Stop recording: No chunks pending transcription, calling finalizeRecordingProcess directly.")
            finalizeRecordingProcess()
        }
        
        // Properly deactivate audio session
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            isAudioSessionSetup = false
        } catch {
            print("Warning: Failed to deactivate audio session: \(error.localizedDescription)")
        }
        
        if backgroundTaskIdentifier != .invalid {
            UIApplication.shared.endBackgroundTask(backgroundTaskIdentifier)
            backgroundTaskIdentifier = .invalid
        }
    }

    private func resetRecordingState() {
        audioRecorder?.stop()
        audioRecorder = nil
        recordingTimer?.invalidate()
        recordingTimer = nil
        chunkTimer?.invalidate()
        chunkTimer = nil
        isRecording = false
        isPaused = false
        isProcessing = false
        isFinalized = false
        
        // Only reset these if NOT continuing a note
        if !isContinuingNote {
            accumulatedTranscript = ""
            currentNoteID = nil
            transcriptionBlocks.removeAll()
            currentChunkNumber = 0
            recordingTime = 0
            completedTranscription = ""
            completedAudioFileURL = nil
            isTranscriptionReady = false
            isTranscriptionComplete = false
            savedAudioURLForCurrentNote = nil
        }
        
        audioChunks.removeAll()
        processingChunks.removeAll()
        currentlyTranscribingChunksCount = 0
        
        minutesLeftAtRecordingStart = nil
        hasShown5MinuteWarning = false
        minutesCheckTimer?.invalidate()
        minutesCheckTimer = nil
        
        audioSamples.removeAll()
    }
    
    @MainActor
    func continueRecording(from noteID: UUID, existingTranscription: String, existingAudioPath: String?) async {
        print("🔄 Continuing recording from pending note: \(noteID)")
        
        // Set the flag
        isContinuingNote = true
        
        // Restore the note context - CRITICAL: Use existing note, don't create new
        currentNoteID = noteID
        pendingNoteID = noteID
        
        // Parse existing transcription to restore blocks
        if let data = existingTranscription.data(using: .utf8),
           let blocks = try? JSONDecoder().decode([TranscriptionBlock].self, from: data) {
            transcriptionBlocks = blocks
            accumulatedTranscript = existingTranscription
            
            // Calculate initial recording time from last block
            if let lastBlock = blocks.last {
                continuedNoteInitialTime = TimeInterval(lastBlock.end)
                recordingTime = continuedNoteInitialTime
                currentChunkNumber = blocks.count // Start chunk numbering after existing blocks
            }
            
            print("✅ Restored \(blocks.count) transcription blocks")
            print("   Initial time: \(continuedNoteInitialTime)s")
            print("   Starting chunk number: \(currentChunkNumber)")
        }
        
        // Restore audio URL if available
        if let audioPath = existingAudioPath, !audioPath.isEmpty {
            let audioURL: URL
            if audioPath.hasPrefix("file://") {
                audioURL = URL(string: audioPath)!
            } else if audioPath.hasPrefix("/") {
                audioURL = URL(fileURLWithPath: audioPath)
            } else {
                audioURL = URL(fileURLWithPath: audioPath)
            }
            
            if FileManager.default.fileExists(atPath: audioURL.path) {
                savedAudioURLForCurrentNote = audioURL
                completedAudioFileURL = audioURL
                print("✅ Restored existing audio at: \(audioURL.path)")
            }
        }
        
        // Now start recording as normal
        startRecordingInternal()
    }

    
    private func validateRecordingState() {
        guard isRecording else { return }
        
        // Check if recorder is actually recording
        if let recorder = audioRecorder {
            if !recorder.isRecording && !isPaused {
                print("âš ï¸ Recorder stopped unexpectedly!")
                handleUnexpectedRecordingStop()
            }
        } else if !isPaused {
            print("âš ï¸ Recorder is nil while recording should be active!")
            handleUnexpectedRecordingStop()
        }
        
        // Additional check: verify we still have microphone permission
        checkMicrophoneAvailability()
    }
    
    private func handleUnexpectedRecordingStop() {
        print("ðŸ›‘ Handling unexpected recording stop")
        
        // Pause the recording
        isPaused = true
        wasInterrupted = true
        interruptionMessage = "Recording was interrupted. Tap to resume."
        
        updateLiveActivity()
        
        // Notify the user
        NotificationManager.shared.scheduleLocalNotification(
            title: "Registrazione interrotta",
            body: "Il microfono è in uso da un'altra app. Tocca per riprendere la registrazione.",
            inSeconds: 1
        )
    }
    
    private var recordingMonitorTimer: Timer?

    private func startRecordingMonitor() {
        recordingMonitorTimer?.invalidate()
        recordingMonitorTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            guard let self = self, self.isRecording, !self.isPaused else { return }
            self.validateRecordingState()
        }
    }

    private func stopRecordingMonitor() {
        recordingMonitorTimer?.invalidate()
        recordingMonitorTimer = nil
    }
    
    private func checkMicrophoneAvailability() {
        let session = AVAudioSession.sharedInstance()
        
        // Check if any input is available
        guard let availableInputs = session.availableInputs, !availableInputs.isEmpty else {
            print("âš ï¸ No audio inputs available")
            if !isPaused {
                handleUnexpectedRecordingStop()
            }
            return
        }
        
        // Check if we can actually access the microphone
        switch session.recordPermission {
        case .granted:
            // Permission is still granted
            break
        case .denied, .undetermined:
            print("âš ï¸ Microphone permission lost or not granted")
            if isRecording {
                stopRecording()
                interruptionMessage = "Microphone permission required"
            }
        @unknown default:
            break
        }
    }
    
    private func startTimers() {
        recordingTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self, self.isRecording, !self.isPaused else { return }
            self.recordingTime += 1
            self.updateLiveActivity()
            
            // Check minutes thresholds
            self.checkMinutesThresholds()
        }
        
        chunkTimer = Timer.scheduledTimer(withTimeInterval: chunkDuration, repeats: true) { [weak self] _ in
            guard let self = self, self.isRecording, !self.isPaused else { return }
            self.finalizeCurrentChunkAndStartNew()
        }
        
        // Make sure timer runs in background
        if let timer = recordingTimer {
            RunLoop.current.add(timer, forMode: .common)
        }
    }
    
    private func checkMinutesThresholds() {
        guard let availableMinutes = minutesLeftAtRecordingStart else { return }
        
        let recordingMinutes = recordingTime / 60.0
        let minutesRemaining = Double(availableMinutes) - recordingMinutes
        
        // Show 5-minute warning
        if !hasShown5MinuteWarning && minutesRemaining <= 5.0 && minutesRemaining > 0 {
            hasShown5MinuteWarning = true
            
            NotificationManager.shared.scheduleLocalNotification(
                title: "⚠️ 5 minuti rimanenti",
                body: "Ti restano solo 5 minuti di registrazione. Considera di terminare presto per non perdere contenuto.",
                inSeconds: 1
            )
            
            print("⚠️ 5-minute warning sent to user. Minutes remaining: \(minutesRemaining)")
        }
        
        // Auto-stop when minutes are exhausted
        if minutesRemaining <= 0 {
            print("⚠️ Minutes exhausted during recording. Auto-stopping...")
            DispatchQueue.main.async {
                self.handleMinutesExhausted()
            }
        }
    }

    // Called when local recording exceeds available minutes
    private func handleMinutesExhausted() {
        // Guard: only run once per recording session
        guard isRecording else { return }
        print("ðŸ›‘ handleMinutesExhausted: creating a note without category and stopping recording.")

        // Immediate user notification
        NotificationManager.shared.scheduleLocalNotification(
            title: "⚠️ Registrazione interrotta",
            body: "Hai raggiunto il limite del tuo piano. La registrazione è stata fermata automaticamente e gli appunti verranno generati.",
            inSeconds: 1
        )

        // Create placeholder note directly in the main view context (synchronously) to avoid races
        if let context = self.viewContext {
            var createdID: UUID = UUID()
            context.performAndWait {
                let noteID = createdID
                // mark local state BEFORE we stop recording so finalizeRecordingProcess can find it
                self.currentNoteID = noteID
                self.recentlyCreatedNoteID = noteID
                self.isFinalized = true // behave like user already finalized metadata

                // Create the Note in the parent (main) context to make it immediately visible to fetches
                let newNote = Note(context: context)
                newNote.id = noteID
                newNote.createdAt = Date()
                newNote.updatedAt = Date()
                newNote.content = ""
                newNote.title = "Nota generata automaticamente"
                newNote.transcription = "" // will be filled by finalizeRecordingProcess
                newNote.audioFileURL = nil
                // No category intentionally

                do {
                    try context.save()
                    print("âœ… Created placeholder Note (no category) in main context with id: \(noteID).")
                } catch {
                    print("âŒ Failed saving placeholder Note in main context: \(error.localizedDescription)")
                    // still continue â€” we'll try to attach later in finalizeRecordingProcess
                }
            }
        } else {
            print("âš ï¸ No viewContext available; cannot create placeholder Note synchronously.")
        }

        // 2) Dismiss UI sheets via notification so ContentView can close them
        NotificationCenter.default.post(name: .puntyMinutesExceeded, object: nil)

        // 3) Send follow-up notification about note generation
        NotificationManager.shared.scheduleLocalNotification(
            title: "Generazione nota in corso",
            body: "I tuoi appunti verranno elaborati e salvati automaticamente. Controlla l'app tra qualche momento.",
            inSeconds: 2
        )

        // 4) Stop recording (this will trigger chunk merging / transcription finalize)
        self.stopRecording()
    }


    
    
    private func finalizeCurrentChunkAndStartNew() {
        guard let recorder = audioRecorder, recorder.isRecording else {
            if isRecording && !isPaused {
                print("Recorder was not active during chunk finalization. Starting new chunk.")
                startNewChunkRecording()
            }
            return
        }
        let chunkURL = recorder.url
        recorder.stop()
        print("Finalized chunk: \(chunkURL.lastPathComponent)")
        audioChunks.append(chunkURL)
        processingChunks.append(chunkURL)
        processChunk(at: chunkURL)
        if isRecording && !isPaused {
            startNewChunkRecording()
        } else {
            audioRecorder = nil
        }
    }

    private var sampleRate: Double {
        return AVAudioSession.sharedInstance().sampleRate
    }

    // EXACT COPY from old working version
    private func startNewChunkRecording() {
        let recordingsDirectory = FileManager.default.temporaryDirectory
        let audioFilename = recordingsDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        let currentSampleRate = sampleRate
        print("[DEBUG] Sample rate from AVAudioSession: \(currentSampleRate)")
        let session = AVAudioSession.sharedInstance()
        print("[DEBUG] session.sampleRate: \(session.sampleRate)")
        print("[DEBUG] session.currentRoute: \(session.currentRoute)")
        print("[DEBUG] session.category: \(session.category)")
        print("[DEBUG] session.mode: \(session.mode)")
        if let builtInMic = session.availableInputs?.first(where: { $0.portType == .builtInMic }) {
            try? session.setPreferredInput(builtInMic)
            print("[DEBUG] Forzato input su builtInMic")
        }
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: 16000.0,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        print("[DEBUG] AVAudioRecorder settings: \(settings)")
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            if audioRecorder != nil && audioRecorder!.isRecording {
                 audioRecorder?.stop()
            }
            audioRecorder = try AVAudioRecorder(url: audioFilename, settings: settings)
            audioRecorder?.delegate = self
            audioRecorder?.isMeteringEnabled = true
            print("[DEBUG] AVAudioRecorder format: \(audioRecorder?.format)")
            let success = audioRecorder?.record() ?? false
            if success {
                print("Started new chunk recording: \(audioFilename.lastPathComponent)")
            } else {
                print("âŒ Failed to start recording - record() returned false")
                checkMicrophonePermission()
                throw NSError(domain: "com.punty.recording", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to start recording"])
            }
        } catch {
            print("Failed to start new chunk recording: \(error.localizedDescription)")
            checkMicrophonePermission()
            DispatchQueue.main.async {
                if self.isRecording {
                    self.isRecording = false
                }
                if self.processingChunks.isEmpty && self.currentlyTranscribingChunksCount == 0 {
                    self.isProcessing = false
                }
            }
        }
    }
    
    func loadAudioFile(from url: URL) {
        print("ðŸ“ Loading audio file: \(url.lastPathComponent)")
        
        // Reset any previous recording state
        resetRecordingState()
        
        // Set audio file mode
        isAudioFileMode = true
        audioFileURL = url
        audioFileName = url.lastPathComponent
        
        // Get audio file duration
        let asset = AVURLAsset(url: url)
        Task {
            do {
                let duration = try await asset.load(.duration)
                let durationSeconds = CMTimeGetSeconds(duration)
                
                await MainActor.run {
                    self.audioFileDuration = durationSeconds
                    print("ðŸ“ Audio file loaded: \(self.audioFileName) (\(self.formattedDuration))")
                }
            } catch {
                print("âŒ Error loading audio duration: \(error.localizedDescription)")
                await MainActor.run {
                    self.audioFileDuration = 0
                }
            }
        }
    }
    
    func startAudioFileProcessing() {
        guard let fileURL = audioFileURL, isAudioFileMode else {
            print("âŒ No audio file to process")
            return
        }
        
        print("ðŸš€ Starting audio file processing: \(audioFileName)")
        
        isFileProcessing = true
        isProcessing = true
        fileProcessingProgress = 0.0
        accumulatedTranscript = ""
        transcriptionBlocks.removeAll()
        currentChunkNumber = 0
        
        // Start background task
        scheduleAudioProcessingTask()
        
        Task {
            await processAudioFileInChunks(fileURL)
        }
    }
    
    private func processAudioFileInChunks(_ fileURL: URL) async {
        do {
            let asset = AVURLAsset(url: fileURL)
            let duration = try await asset.load(.duration)
            let totalDurationSeconds = CMTimeGetSeconds(duration)
            let chunkDuration: Double = 30.0
            
            print("ðŸ“ Processing file in chunks. Total duration: \(totalDurationSeconds)s")
            
            let numberOfChunks = Int(ceil(totalDurationSeconds / chunkDuration))
            var processedChunks = 0
            
            // Process chunks in parallel (but limit concurrency)
            let maxConcurrentChunks = 3
            var chunkTasks: [Task<Void, Error>] = []
            
            await MainActor.run {
                self.totalChunks = numberOfChunks
                self.processedChunks = 0
                self.currentChunk = nil
            }
            
            for chunkIndex in 0..<numberOfChunks {
                let startTime = Double(chunkIndex) * chunkDuration
                let endTime = min(startTime + chunkDuration, totalDurationSeconds)
                
                // Limit concurrent tasks
                if chunkTasks.count >= maxConcurrentChunks {
                    _ = await chunkTasks.removeFirst().result
                }
                
                let task = Task<Void, Error> {
                    // Segna questo chunk come "in corso"
                    await MainActor.run { self.currentChunk = chunkIndex }
                    
                    try await self.processAudioChunk(
                        asset: asset,
                        startTime: startTime,
                        endTime: endTime,
                        chunkIndex: chunkIndex
                    )
                    
                    // Aggiorna stato dopo che il chunk Ã¨ finito
                    await MainActor.run {
                        self.processedChunks += 1
                        
                        // Se il chunk corrente era questo, lo resettiamo
                        if self.currentChunk == chunkIndex {
                            self.currentChunk = nil
                        }
                        
                        self.fileProcessingProgress = Double(self.processedChunks) / Double(self.totalChunks)
                        print("ðŸ“Š Processing progress: \(Int(self.fileProcessingProgress * 100))%")
                    }
                }
                
                chunkTasks.append(task)
            }
            
            // Wait for all remaining tasks
            for task in chunkTasks {
                _ = await task.result
            }
            
            await MainActor.run {
                print("âœ… Audio file processing complete")
                self.isFileProcessing = false
                self.isProcessing = false
                self.fileProcessingProgress = 1.0
                self.isTranscriptionComplete = true
                
                // Copy the audio file data to completedAudioData
                if let audioData = try? Data(contentsOf: fileURL) {
                    self.completedAudioFileURL = fileURL
                    self.isTranscriptionReady = true
                    self.isDataReady = true

                    if let noteID = self.currentNoteID, let context = self.viewContext {
                        let fetchRequest: NSFetchRequest<Note> = Note.fetchRequest()
                        fetchRequest.predicate = NSPredicate(format: "id == %@", noteID as CVarArg)

                        if let note = try? context.fetch(fetchRequest).first {
                            note.audioFileURL = fileURL.path
                            note.transcription = self.accumulatedTranscript
                            try? context.save()
                            print("✅ Saved audioFileURL (path) into Note \(noteID): \(fileURL.path)")
                            note.updatedAt = Date()
                        }
                    }
                }
                
                // Clean up background task
                if self.backgroundTaskIdentifier != .invalid {
                    UIApplication.shared.endBackgroundTask(self.backgroundTaskIdentifier)
                    self.backgroundTaskIdentifier = .invalid
                }
            }
            
        } catch {
            await MainActor.run {
                print("âŒ Error processing audio file: \(error.localizedDescription)")
                self.isFileProcessing = false
                self.isProcessing = false
                
                if self.backgroundTaskIdentifier != .invalid {
                    UIApplication.shared.endBackgroundTask(self.backgroundTaskIdentifier)
                    self.backgroundTaskIdentifier = .invalid
                }
            }
        }
    }
    
    private func checkMicrophonePermission() {
        let permissionStatus = AVAudioSession.sharedInstance().recordPermission
        switch permissionStatus {
        case .granted:
            print("âœ… Microphone permission granted")
        case .denied:
            print("âŒ Microphone permission denied")
        case .undetermined:
            print("âš ï¸ Microphone permission undetermined - requesting permission")
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                DispatchQueue.main.async {
                    if granted {
                        print("âœ… Microphone permission granted after request")
                        if self.isRecording && self.audioRecorder == nil {
                            self.startNewChunkRecording()
                        }
                    } else {
                        print("âŒ Microphone permission denied after request")
                        self.isRecording = false
                    }
                }
            }
        @unknown default:
            print("âš ï¸ Unknown microphone permission status")
        }
    }
    
    func hasCompletedData() -> Bool {
        return isTranscriptionReady && !accumulatedTranscript.isEmpty
    }
    
    private func processChunk(at url: URL, completion: (() -> Void)? = nil) {
        DispatchQueue.main.async {
            self.currentlyTranscribingChunksCount += 1
        }
        Task {
            do {
                print("[CHUNK] 🚀 Sending \(url.lastPathComponent) to transcription (in-flight=\(currentlyTranscribingChunksCount))")
                
                // --- Enforce minimum gap between transcriptions ---
                if let lastEnd = self.lastTranscriptionEnd {
                    let since = Date().timeIntervalSince(lastEnd)
                    if since < self.transcriptionGap {
                        print("⚠️ Skipping transcription for \(url.lastPathComponent) because last transcription ended \(since)s ago < gap \(self.transcriptionGap)s")
                        
                        guard let chunkIndex = self.audioChunks.firstIndex(of: url) else {
                            print("⚠️ Could not find chunk index for URL while skipping (gap): \(url.lastPathComponent)")
                            DispatchQueue.main.async {
                                if let idx = self.processingChunks.firstIndex(of: url) {
                                    self.processingChunks.remove(at: idx)
                                }
                                self.currentlyTranscribingChunksCount -= 1
                                if !self.isRecording && self.processingChunks.isEmpty && self.currentlyTranscribingChunksCount == 0 {
                                    self.finalizeRecordingProcess()
                                }
                                completion?()
                            }
                            return
                        }
                        
                        let asset = AVURLAsset(url: url)
                        let chunkDuration = try await asset.load(.duration)
                        let chunkDurationSeconds = CMTimeGetSeconds(chunkDuration)
                        
                        // FIXED: Calculate previous durations correctly for continuation
                        var previousDurations: Double = self.continuedNoteInitialTime
                        for prevURL in self.audioChunks.prefix(chunkIndex) {
                            let prevAsset = AVURLAsset(url: prevURL)
                            let prevDuration = try await prevAsset.load(.duration)
                            previousDurations += CMTimeGetSeconds(prevDuration)
                        }
                        
                        let startTime = Int(previousDurations)
                        let endTime = Int(previousDurations + chunkDurationSeconds)
                        
                        let transcriptionBlock = TranscriptionBlock(
                            start: startTime,
                            end: endTime,
                            text: ""
                        )
                        
                        DispatchQueue.main.async {
                            self.transcriptionBlocks.append(transcriptionBlock)
                            self.accumulatedTranscript = self.generateJSONFromBlocks()
                            
                            if let index = self.processingChunks.firstIndex(of: url) {
                                self.processingChunks.remove(at: index)
                            }
                            self.currentlyTranscribingChunksCount -= 1
                            
                            NotificationManager.shared.scheduleLocalNotification(
                                title: "Chunk non trascritto",
                                body: "La trascrizione del chunk è stata saltata perché non è passato abbastanza tempo dall'ultima trascrizione.",
                                inSeconds: 1
                            )
                            
                            if !self.isRecording && self.processingChunks.isEmpty && self.currentlyTranscribingChunksCount == 0 {
                                self.finalizeRecordingProcess()
                            }
                            completion?()
                        }
                        
                        return
                    }
                }
                
                // Check if Whisper is busy
                if let w = self.whisper, (w.inProgress == true) {
                    print("⚠️ Whisper inProgress == true -> SKIPPING transcription for \(url.lastPathComponent)")
                    
                    guard let chunkIndex = self.audioChunks.firstIndex(of: url) else {
                        print("⚠️ Could not find chunk index for URL while skipping: \(url.lastPathComponent)")
                        DispatchQueue.main.async {
                            if let idx = self.processingChunks.firstIndex(of: url) {
                                self.processingChunks.remove(at: idx)
                            }
                            self.currentlyTranscribingChunksCount -= 1
                            if !self.isRecording && self.processingChunks.isEmpty && self.currentlyTranscribingChunksCount == 0 {
                                self.finalizeRecordingProcess()
                            }
                            completion?()
                        }
                        return
                    }
                    
                    let asset = AVURLAsset(url: url)
                    let chunkDuration = try await asset.load(.duration)
                    let chunkDurationSeconds = CMTimeGetSeconds(chunkDuration)
                    
                    // FIXED: Calculate previous durations correctly for continuation
                    var previousDurations: Double = self.continuedNoteInitialTime
                    for prevURL in self.audioChunks.prefix(chunkIndex) {
                        let prevAsset = AVURLAsset(url: prevURL)
                        let prevDuration = try await prevAsset.load(.duration)
                        previousDurations += CMTimeGetSeconds(prevDuration)
                    }
                    
                    let startTime = Int(previousDurations)
                    let endTime = Int(previousDurations + chunkDurationSeconds)
                    
                    let transcriptionBlock = TranscriptionBlock(
                        start: startTime,
                        end: endTime,
                        text: ""
                    )
                    
                    DispatchQueue.main.async {
                        self.transcriptionBlocks.append(transcriptionBlock)
                        self.accumulatedTranscript = self.generateJSONFromBlocks()
                        
                        if let index = self.processingChunks.firstIndex(of: url) {
                            self.processingChunks.remove(at: index)
                        }
                        self.currentlyTranscribingChunksCount -= 1
                        
                        NotificationManager.shared.scheduleLocalNotification(
                            title: "Chunk non trascritto",
                            body: "La trascrizione del chunk è stata saltata perché una trascrizione precedente è ancora in corso.",
                            inSeconds: 1
                        )
                        
                        if !self.isRecording && self.processingChunks.isEmpty && self.currentlyTranscribingChunksCount == 0 {
                            self.finalizeRecordingProcess()
                        }
                        completion?()
                    }
                    
                    return
                }
                
                // --- Normal transcription branch ---
                self.lastTranscriptionStart = Date()
                
                let transcript = try await transcribeAudio(at: url)
                
                guard let chunkIndex = self.audioChunks.firstIndex(of: url) else {
                    print("❌ Could not find chunk index for URL: \(url.lastPathComponent)")
                    self.lastTranscriptionEnd = Date()
                    return
                }
                
                let asset = AVURLAsset(url: url)
                let chunkDuration = try await asset.load(.duration)
                let chunkDurationSeconds = CMTimeGetSeconds(chunkDuration)
                
                // FIXED: Calculate previous durations correctly for continuation
                var previousDurations: Double = self.continuedNoteInitialTime
                for prevURL in self.audioChunks.prefix(chunkIndex) {
                    let prevAsset = AVURLAsset(url: prevURL)
                    let prevDuration = try await prevAsset.load(.duration)
                    previousDurations += CMTimeGetSeconds(prevDuration)
                }
                
                let startTime = Int(previousDurations)
                let endTime = Int(previousDurations + chunkDurationSeconds)
                
                let transcriptionBlock = TranscriptionBlock(
                    start: startTime,
                    end: endTime,
                    text: transcript
                )
                
                DispatchQueue.main.async {
                    self.transcriptionBlocks.append(transcriptionBlock)
                    self.accumulatedTranscript = self.generateJSONFromBlocks()
                    
                    // Save transcription to Core Data
                    if let noteID = self.currentNoteID, let context = self.viewContext {
                        context.perform {
                            let fetchRequest: NSFetchRequest<Note> = Note.fetchRequest()
                            fetchRequest.predicate = NSPredicate(format: "id == %@", noteID as CVarArg)
                            if let note = try? context.fetch(fetchRequest).first {
                                note.transcription = self.accumulatedTranscript
                                note.updatedAt = Date()
                                try? context.save()
                                print("💾 Flushed partial transcription to pending Note (\(self.accumulatedTranscript.count) chars)")
                            }
                        }
                    }
                    
                    self.saveAudioPeriodicSnapshot()
                    
                    print("Transcription for chunk \(url.lastPathComponent): \(transcript.prefix(50))...")
                    if let index = self.processingChunks.firstIndex(of: url) {
                        self.processingChunks.remove(at: index)
                    }
                    self.currentlyTranscribingChunksCount -= 1
                    
                    self.lastTranscriptionEnd = Date()
                    
                    if !self.isRecording && self.processingChunks.isEmpty && self.currentlyTranscribingChunksCount == 0 {
                        self.finalizeRecordingProcess()
                    }
                    completion?()
                }
            } catch {
                DispatchQueue.main.async {
                    print("Transcription failed for chunk \(url.lastPathComponent): \(error.localizedDescription)")
                    if let index = self.processingChunks.firstIndex(of: url) {
                        self.processingChunks.remove(at: index)
                    }
                    self.currentlyTranscribingChunksCount -= 1
                    
                    self.lastTranscriptionEnd = Date()
                    
                    if !self.isRecording && self.processingChunks.isEmpty && self.currentlyTranscribingChunksCount == 0 {
                        self.finalizeRecordingProcess()
                    }
                    completion?()
                }
            }
        }
    }
    
    private func saveAudioPeriodicSnapshot() {
        guard let noteID = self.currentNoteID, let context = self.viewContext else { return }
        
        // Only save if we haven't already saved audio for this note in this session
        // OR if we have new chunks to merge
        guard audioChunks.count > 0 else { return }
        
        // If we've already saved audio and no new chunks, skip
        if let savedURL = savedAudioURLForCurrentNote, audioChunks.count <= 1 {
            return
        }
        
        // Merge current chunks and save
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let mergedAudioData = try self.mergeAudioChunks(self.audioChunks)
                
                guard mergedAudioData.count > 0 else {
                    print("⚠️ Periodic audio merge produced empty data, skipping save")
                    return
                }
                
                let savedURL = self.saveAudioDataToDisk(
                    mergedAudioData,
                    suggestedName: noteID.uuidString
                )
                
                guard let savedURL = savedURL else {
                    print("⚠️ Failed to save periodic audio snapshot")
                    return
                }
                
                // Verify file exists
                guard FileManager.default.fileExists(atPath: savedURL.path) else {
                    print("⚠️ Audio file doesn't exist after periodic save: \(savedURL.path)")
                    return
                }
                
                // CRITICAL: Immediately persist to Core Data
                context.perform {
                    let fetchRequest: NSFetchRequest<Note> = Note.fetchRequest()
                    fetchRequest.predicate = NSPredicate(format: "id == %@", noteID as CVarArg)
                    
                    do {
                        if let note = try context.fetch(fetchRequest).first {
                            note.audioFileURL = savedURL.path
                            note.updatedAt = Date()
                            try context.save()
                            
                            // Update the in-memory reference
                            DispatchQueue.main.async {
                                self.savedAudioURLForCurrentNote = savedURL
                                self.completedAudioFileURL = savedURL
                            }
                            
                            print("✅ Periodic audio save to Core Data:")
                            print("   - Audio path: \(savedURL.path)")
                            print("   - File size: \(mergedAudioData.count) bytes")
                            print("   - Chunks merged: \(self.audioChunks.count)")
                        }
                    } catch {
                        print("❌ Failed to save periodic audio to Core Data: \(error.localizedDescription)")
                    }
                }
            } catch {
                print("❌ Periodic audio merge failed: \(error.localizedDescription)")
            }
        }
    }
    
    private func processAudioChunk(asset: AVURLAsset, startTime: Double, endTime: Double, chunkIndex: Int) async throws {
        do {
            // Export chunk to temporary file
            let chunkURL = await exportAudioChunk(asset: asset, startTime: startTime, endTime: endTime)
            
            // Transcribe the chunk
            let transcript = try await transcribeAudio(at: chunkURL)
            
            // Create transcription block
            let transcriptionBlock = TranscriptionBlock(
                start: Int(startTime),
                end: Int(endTime),
                text: transcript
            )
            
            await MainActor.run {
                self.transcriptionBlocks.append(transcriptionBlock)
                self.accumulatedTranscript = self.generateJSONFromBlocks()
                print("ðŸ“ Transcribed chunk \(chunkIndex + 1): \(transcript.prefix(50))...")
            }
            
            // Clean up temporary chunk file
            try? FileManager.default.removeItem(at: chunkURL)
            
        } catch {
            print("âŒ Error processing chunk \(chunkIndex): \(error.localizedDescription)")
        }
    }
    
    private func exportAudioChunk(asset: AVURLAsset, startTime: Double, endTime: Double) async -> URL {
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("chunk_\(UUID().uuidString).m4a")
        
        return await withCheckedContinuation { continuation in
            guard let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
                continuation.resume(returning: outputURL)
                return
            }
            
            exporter.outputURL = outputURL
            exporter.outputFileType = .m4a
            exporter.timeRange = CMTimeRangeMake(
                start: CMTime(seconds: startTime, preferredTimescale: 1000),
                duration: CMTime(seconds: endTime - startTime, preferredTimescale: 1000)
            )
            
            exporter.exportAsynchronously {
                continuation.resume(returning: outputURL)
            }
        }
    }
    
    private func looksLikeInternalUuid(_ s: String) -> Bool {
        // same heuristic used in PurchaseManager.swift
        return s.contains("-") && s.count >= 8
    }
    
    @MainActor
    private func consumeCreditsForRecording() async -> Bool {
        // If no recording time, treat as 1 minute (server requires positive integer)
        let computedMinutes = self.recordingTime / 60.0
        let minutes = max(1, Int(computedMinutes.rounded()))
        print("consumeCreditsForRecording -> attempting to consume \(minutes) minute(s)")

        guard let url = URL(string: "https://punty-server-ezyw.onrender.com/credits/consume") else {
            print("consumeCreditsForRecording -> invalid URL")
            return false
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30

        // Prefer server JWT if present
        if let jwt = IdentityStore.getAuthJWT() {
            request.setValue("Bearer \(jwt)", forHTTPHeaderField: "Authorization")
            print("consumeCreditsForRecording -> using JWT auth")
        }

        // Build request body
        var body: [String: Any] = [
            "amount": minutes,
            "reason": "transcription_minutes"
        ]

        if IdentityStore.getAuthJWT() == nil,
           let fallback = IdentityStore.getServerUserId(),
           looksLikeInternalUuid(fallback) {
            body["userId"] = fallback
            print("consumeCreditsForRecording -> using fallback server userId: \(fallback)")
        } else if IdentityStore.getAuthJWT() == nil {
            print("consumeCreditsForRecording -> no JWT and fallback userId not canonical")
        }

        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])
        } catch {
            print("consumeCreditsForRecording -> JSON encode error: \(error)")
            return false
        }

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                print("consumeCreditsForRecording -> unexpected response type")
                return false
            }

            let bodyStr = String(data: data, encoding: .utf8) ?? "<non-utf8>"

            switch http.statusCode {
            case 200..<300:
                print("consumeCreditsForRecording -> success: \(bodyStr)")
                // refresh local credits cache
                Task { @MainActor in await PurchaseManager.shared.fetchCreditsLeft() }
                return true

            case 402:
                print("consumeCreditsForRecording -> insufficient credits: \(bodyStr)")
                return false

            default:
                print("consumeCreditsForRecording -> server error \(http.statusCode): \(bodyStr)")
                return false
            }
        } catch {
            print("consumeCreditsForRecording -> network error: \(error.localizedDescription)")
            return false
        }
    }

    private func finalizeRecordingProcess() {
        guard !isRecording && processingChunks.isEmpty && currentlyTranscribingChunksCount == 0 else {
            return
        }

        DispatchQueue.main.async {
            if !self.isProcessing {
                print("FinalizeRecordingProcess: isProcessing was false, setting to true for merge/save.")
                self.isProcessing = true
            }
        }

        print("All chunks transcribed. Entering final merge/save.")
        print("Merge info: \(audioChunks.count) chunks to merge")

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                print("Starting merge of \(self.audioChunks.count) chunks...")
                let startTime = Date()
                
                // If continuing, merge new chunks with existing audio
                var finalAudioData: Data
                
                if self.isContinuingNote,
                   let existingAudioURL = self.savedAudioURLForCurrentNote,
                   FileManager.default.fileExists(atPath: existingAudioURL.path) {
                    print("🔄 Continuing note - merging with existing audio")
                    
                    // Create array with existing audio first, then new chunks
                    var allChunks = [existingAudioURL]
                    allChunks.append(contentsOf: self.audioChunks)
                    
                    finalAudioData = try self.mergeAudioChunks(allChunks)
                } else {
                    finalAudioData = try self.mergeAudioChunks(self.audioChunks)
                }
                
                let mergeTime = Date().timeIntervalSince(startTime)
                print("Merge completed in \(mergeTime)s, size: \(finalAudioData.count) bytes")
                
                guard finalAudioData.count > 0 else {
                    throw NSError(domain: "TranscriptionManager", code: 5,
                                userInfo: [NSLocalizedDescriptionKey: "Merged audio data is empty"])
                }
                
                // Save the merged audio
                guard let savedURL = self.saveAudioDataToDisk(
                    finalAudioData,
                    suggestedName: self.currentNoteID?.uuidString
                ) else {
                    throw NSError(domain: "TranscriptionManager", code: 6,
                                userInfo: [NSLocalizedDescriptionKey: "Failed to save audio to disk"])
                }
                
                self.completedAudioFileURL = savedURL
                
                guard FileManager.default.fileExists(atPath: savedURL.path) else {
                    throw NSError(domain: "TranscriptionManager", code: 7,
                                userInfo: [NSLocalizedDescriptionKey: "Audio file does not exist after save"])
                }
                
                print("✅ Audio file verified at: \(savedURL.path)")

                DispatchQueue.main.async {
                    self.completedTranscription = self.accumulatedTranscript

                    if let noteID = self.currentNoteID, let context = self.viewContext {
                        context.perform {
                            let fetchRequest: NSFetchRequest<Note> = Note.fetchRequest()
                            fetchRequest.predicate = NSPredicate(format: "id == %@", noteID as CVarArg)

                            do {
                                if let note = try context.fetch(fetchRequest).first {
                                    note.audioFileURL = savedURL.path
                                    note.transcription = self.accumulatedTranscript
                                    note.updatedAt = Date()
                                    
                                    try context.save()
                                    
                                    print("✅ Saved to pending Note:")
                                    print("   - Audio path: \(savedURL.path)")
                                    print("   - Transcription length: \(self.accumulatedTranscript.count)")
                                    print("   - Note ID: \(noteID)")
                                    print("   - Continued: \(self.isContinuingNote)")
                                }
                            } catch {
                                print("❌ Final save to Core Data failed: \(error.localizedDescription)")
                            }
                        }
                    }
                    
                    // Reset the continue flag
                    self.isContinuingNote = false
                    self.continuedNoteInitialTime = 0
                }

                NotificationManager.shared.scheduleLocalNotification(
                    title: "Trascrizione completata",
                    body: "Tocca per completare la nota e generare gli appunti.",
                    inSeconds: 1
                )

                Task { @MainActor in
                    let consumed = await self.consumeCreditsForRecording()
                    if !consumed {
                        print("finalizeRecordingProcess -> credits consumption failed")
                        NotificationCenter.default.post(name: .puntyNoMinutesLeft, object: nil)
                        NotificationManager.shared.scheduleLocalNotification(
                            title: "Minuti esauriti",
                            body: "Non ci sono abbastanza minuti per completare l'elaborazione della nota.",
                            inSeconds: 1
                        )
                        self.isProcessing = false
                        self.cleanupTemporaryChunks()
                        return
                    }

                    self.isTranscriptionReady = true
                    self.isDataReady = true
                    self.isTranscriptionComplete = true
                    
                    print("✅ Transcription finalized. Setting API check trigger for note \(self.currentNoteID?.uuidString ?? "nil")")
                    
                    Task {
                        await StreakManager.shared.recordIfEligible(duration: self.recordingTime, at: Date())
                    }

                    self.isProcessing = false
                    print("Recording finalized and saved. Credits consumed. Note remains PENDING, waiting for category selection.")
                    self.cleanupTemporaryChunks()
                }
            } catch {
                print("❌ MERGE ERROR: \(error.localizedDescription)")
                
                DispatchQueue.main.async {
                    self.isContinuingNote = false
                    self.continuedNoteInitialTime = 0
                    
                    if let noteID = self.currentNoteID, let context = self.viewContext {
                        context.perform {
                            let fetchRequest: NSFetchRequest<Note> = Note.fetchRequest()
                            fetchRequest.predicate = NSPredicate(format: "id == %@", noteID as CVarArg)
                            do {
                                if let note = try context.fetch(fetchRequest).first {
                                    note.transcription = self.accumulatedTranscript
                                    note.updatedAt = Date()
                                    try context.save()
                                    print("💾 Saved transcription to pending note after merge failure")
                                }
                            } catch {
                                print("❌ Failed to persist transcription: \(error.localizedDescription)")
                            }
                        }
                    }
                    
                    self.isProcessing = false
                }
            }
        }
    }

    @MainActor
    func completePendingNote(noteID: UUID, categoryName: String, categoryHue: Double) async {
        guard let context = viewContext else {
            print("❌ completePendingNote: viewContext is nil – cannot complete pending note \(noteID)")
            return
        }
        
        print("🔄 completePendingNote called for: \(noteID)")
        print("   - isProcessing: \(isProcessing)")
        print("   - processingChunks: \(processingChunks.count)")
        print("   - currentlyTranscribingChunksCount: \(currentlyTranscribingChunksCount)")
        
        var noteToComplete: Note?
        
        // Perform Core Data operations synchronously
        context.performAndWait {
            let fetchRequest: NSFetchRequest<Note> = Note.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "id == %@", noteID as CVarArg)
            
            do {
                guard let note = try context.fetch(fetchRequest).first else {
                    print("❌ Note not found: \(noteID)")
                    return
                }
                
                noteToComplete = note
                
                print("📊 Note data before completion:")
                print("   - Transcription length: \(note.transcription?.count ?? 0)")
                print("   - Audio path: \(note.audioFileURL ?? "nil")")
                print("   - isPending: \(note.isPending)")
                
                // Find or create category
                let categoryFetch: NSFetchRequest<Category> = Category.fetchRequest()
                categoryFetch.predicate = NSPredicate(format: "name == %@", categoryName)
                
                let category: Category
                if let existing = try context.fetch(categoryFetch).first {
                    category = existing
                } else {
                    category = Category(context: context)
                    category.name = categoryName
                    category.hue = categoryHue
                }
                
                note.category = category
                note.isPending = false  // Mark as complete
                note.updatedAt = Date()
                
                try context.save()
                print("✅ Pending note completed and marked as ready for API")
                
            } catch {
                print("❌ Failed to complete pending note: \(error.localizedDescription)")
            }
        }
        
        // Restore TranscriptionManager state from the note
        if let note = noteToComplete {
            print("📋 Restoring TranscriptionManager state from pending note")

            // Restore transcription
            if let transcription = note.transcription, !transcription.isEmpty {
                self.accumulatedTranscript = transcription
                self.completedTranscription = transcription
                print("   ✅ Restored transcription (\(transcription.count) chars)")
                print("   📝 Transcription preview: \(String(transcription.prefix(100)))...")
            }

            // Restore audio
            if let audioPath = note.audioFileURL, !audioPath.isEmpty {
                print("   🎵 Restoring audio from: \(audioPath)")
                let audioURL: URL
                if audioPath.hasPrefix("file://") {
                    audioURL = URL(string: audioPath)!
                } else if audioPath.hasPrefix("/") {
                    audioURL = URL(fileURLWithPath: audioPath)
                } else {
                    print("   ❌ Invalid audio path format: \(audioPath) – trying as file path")
                    audioURL = URL(fileURLWithPath: audioPath)
                }

                if FileManager.default.fileExists(atPath: audioURL.path) {
                    self.completedAudioFileURL = audioURL
                    
                    // Verify file size
                    if let attrs = try? FileManager.default.attributesOfItem(atPath: audioURL.path),
                       let fileSize = attrs[.size] as? Int64 {
                        print("   ✅ Restored audio URL: \(audioURL.lastPathComponent)")
                        print("   ✅ File verified at: \(audioURL.path)")
                        print("   📦 File size: \(fileSize) bytes")
                    }
                } else {
                    print("   ⚠️ Audio file not found at: \(audioURL.path)")
                    print("   🔍 Attempting recovery from PuntyAudio...")
                    if let recovered = tryRecoverAudioFile(noteID: noteID) {
                        print("   ✅ Recovered audio at: \(recovered.path)")
                        self.completedAudioFileURL = recovered
                        context.performAndWait {
                            note.audioFileURL = recovered.path
                            try? context.save()
                        }
                    } else {
                        print("   ❌ Could not recover audio file")
                    }
                }

            } else {
                print("   ⚠️ No audio path in note – attempting recovery from PuntyAudio")
                if let recovered = tryRecoverAudioFile(noteID: noteID) {
                    print("   ✅ Recovered audio at: \(recovered.path)")
                    self.completedAudioFileURL = recovered
                    context.performAndWait {
                        note.audioFileURL = recovered.path
                        do { try context.save() }
                        catch { print("   ❌ Failed to save recovered path to note: \(error)") }
                    }
                } else {
                    print("   ❌ Could not recover audio file")
                }
            }

            // Mark data as ready
            self.isTranscriptionReady = true
            self.isDataReady = true
            if self.isCompletingFromNoteView {
                self.isTranscriptionComplete = true
            }
        }
        
        // NOW trigger navigation and mark as finalized
        self.currentNoteID = noteID
        self.isFinalized = true
        
        print("✅ TranscriptionManager state before triggering API check:")
        print("   - isTranscriptionComplete: \(self.isTranscriptionComplete)")
        print("   - isFinalized: \(self.isFinalized)")
        print("   - currentNoteID: \(noteID)")
        print("   - accumulatedTranscript length: \(self.accumulatedTranscript.count)")
        print("   - completedAudioFileURL: \(self.completedAudioFileURL?.lastPathComponent ?? "nil")")
        
        self.recentlyCreatedNoteID = noteID
    }
    
    private func tryRecoverAudioFile(noteID: UUID) -> URL? {
        print("🔍 Attempting to recover audio file for note: \(noteID)")
        
        do {
            let fm = FileManager.default
            let docs = try fm.url(for: .documentDirectory, in: .userDomainMask,
                                 appropriateFor: nil, create: false)
            let audioDir = docs.appendingPathComponent("PuntyAudio", isDirectory: true)
            
            guard fm.fileExists(atPath: audioDir.path) else {
                print("   PuntyAudio directory does not exist")
                return nil
            }
            
            // Look for file with note ID
            let expectedFileName = "\(noteID.uuidString).m4a"
            let expectedPath = audioDir.appendingPathComponent(expectedFileName)
            
            if fm.fileExists(atPath: expectedPath.path) {
                print("   ✅ Found audio file: \(expectedFileName)")
                return expectedPath
            }
            
            // Try .wav extension as fallback
            let wavFileName = "\(noteID.uuidString).wav"
            let wavPath = audioDir.appendingPathComponent(wavFileName)
            
            if fm.fileExists(atPath: wavPath.path) {
                print("   ✅ Found WAV audio file: \(wavFileName)")
                return wavPath
            }
            
            print("   ❌ No audio file found for note ID")
            
        } catch {
            print("   Error recovering audio: \(error)")
        }
        
        return nil
    }

    private func cleanupTemporaryChunks() {
        print("Cleaning up \(audioChunks.count) temporary chunk files.")
        for url in audioChunks {
            do {
                try FileManager.default.removeItem(at: url)
                print("Cleaned up chunk: \(url.lastPathComponent)")
            } catch {
                print("Failed to clean up chunk \(url.lastPathComponent): \(error.localizedDescription)")
            }
        }
        audioChunks.removeAll()
    }

    func transcribeAudio(at url: URL) async throws -> String {
        guard isModelLoaded, let worker = whisperWorker else {
            throw NSError(domain: "TranscriptionManager", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Whisper model not initialized"])
        }

        print("ðŸ“¢ Starting conversion for transcription of \(url.lastPathComponent)...")
        let pcmFrames = try await convertAudioToPCMArray(audioURL: url)
        print("âœ… Conversion complete. Converted \(url.lastPathComponent) to \(pcmFrames.count) PCM frames.")

        if pcmFrames.isEmpty {
            throw NSError(domain: "TranscriptionManager", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "Audio conversion resulted in empty PCM data."])
        }

        print("ðŸ“¢ Starting Whisper transcription (serialized)...")
        
        var sanitizedFrames = pcmFrames
        var hasNaN = false
        for i in sanitizedFrames.indices {
            var x = sanitizedFrames[i]
            if !x.isFinite { x = 0; hasNaN = true }
            if x < -1 { x = -1 } else if x > 1 { x = 1 }
            sanitizedFrames[i] = x
        }
        if hasNaN { print("âš ï¸ PCM contained NaN/Inf; sanitized") }

        return try await transcribeLock.withLock {
            do {
                let result = try await worker.transcribe(frames: sanitizedFrames)
                print("âœ… Whisper transcription done for \(url.lastPathComponent), len=\(result.count)")
                return result
            } catch {
                let s = String(describing: error)
                print("âŒ Whisper failed for \(url.lastPathComponent): \(s)")

                // Optional: if it's the known "WhisperError error 2", reset and retry once
                if s.contains("WhisperError error 2") {
                    print("ðŸ” Resetting Whisper after error 2...")
                    await MainActor.run { self.loadWhisperModel() }
                    return try await worker.transcribe(frames: sanitizedFrames)
                }
                throw error
            }
        }
    }

    private func convertAudioToPCMArray(audioURL: URL) async throws -> [Float] {
        print("ðŸ”Š Starting conversion process for \(audioURL.lastPathComponent)")
        var options = FormatConverter.Options()
        options.format = .wav
        options.sampleRate = 16000
        options.bitDepth = 16
        options.channels = 1
        options.isInterleaved = false
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).wav")
        print("âž¡ï¸ Output URL for conversion: \(tempURL.lastPathComponent)")

        let converter = FormatConverter(inputURL: audioURL, outputURL: tempURL, options: options)
        
        return try await withCheckedThrowingContinuation { continuation in
            converter.start { error in
                if let error = error {
                    print("âŒ FormatConverter failed with error: \(error.localizedDescription)")
                    continuation.resume(throwing: error)
                } else {
                    do {
                        print("âœ… Conversion successful. Reading data from \(tempURL.lastPathComponent)")
                        let data = try Data(contentsOf: tempURL)
                        
                        // The WAVE file header is 44 bytes. Check if the file is large enough.
                        guard data.count > 44 else {
                            print("âŒ Converted file is too small (\(data.count) bytes). Header is missing or corrupt.")
                            try? FileManager.default.removeItem(at: tempURL)
                            continuation.resume(throwing: NSError(domain: "ConversionError", code: 1, userInfo: [NSLocalizedDescriptionKey: "Converted audio file is too small."]))
                            return
                        }
                        
                        let floats = stride(from: 44, to: data.count, by: 2).map { offset in
                            data[offset..<offset+2].withUnsafeBytes { ptr in
                                let short = Int16(littleEndian: ptr.load(as: Int16.self))
                                return Float(short) / 32767.0
                            }
                        }
                        
                        print("âœ… Successfully created \(floats.count) PCM float samples.")
                        try? FileManager.default.removeItem(at: tempURL)
                        continuation.resume(returning: floats)
                    } catch {
                        print("âŒ Failed to read or process converted file data: \(error.localizedDescription)")
                        try? FileManager.default.removeItem(at: tempURL)
                        continuation.resume(throwing: error)
                    }
                }
            }
        }
    }

    // EXACT COPY from old working version
    private func mergeAudioChunks(_ chunks: [URL]) throws -> Data {
        guard !chunks.isEmpty else {
            print("No audio chunks to merge.")
            return Data()
        }
        let composition = AVMutableComposition()
        var successfullyAddedTracks = 0
        for chunkURL in chunks {
            let asset = AVURLAsset(url: chunkURL)
            guard let assetTrack = asset.tracks(withMediaType: .audio).first else {
                print("Warning: Could not get audio track from chunk: \(chunkURL.lastPathComponent)")
                continue
            }
            let timeRange = CMTimeRange(start: .zero, duration: asset.duration)
            if let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
                do {
                    try track.insertTimeRange(timeRange, of: assetTrack, at: composition.duration)
                    successfullyAddedTracks += 1
                } catch {
                    print("Error inserting time range for chunk \(chunkURL.lastPathComponent): \(error.localizedDescription)")
                }
            }
        }
        guard successfullyAddedTracks > 0 else {
            throw NSError(domain: "TranscriptionManager", code: 3, userInfo: [NSLocalizedDescriptionKey: "No valid audio tracks to merge"])
        }
        let outputURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).m4a")
        guard let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetAppleM4A) else {
             throw NSError(domain: "TranscriptionManager", code: 4, userInfo: [NSLocalizedDescriptionKey: "Failed to create AVAssetExportSession"])
        }
        exporter.outputURL = outputURL
        exporter.outputFileType = .m4a
        let semaphore = DispatchSemaphore(value: 0)
        exporter.exportAsynchronously { semaphore.signal() }
        semaphore.wait()
        guard exporter.status == .completed, let data = try? Data(contentsOf: outputURL) else {
            let errorDetail = exporter.error?.localizedDescription ?? "Unknown export error"
            print("Failed to merge audio chunks. Exporter status: \(exporter.status.rawValue), Error: \(errorDetail)")
            throw NSError(domain: "TranscriptionManager", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to merge audio chunks: \(errorDetail)"])
        }
        try? FileManager.default.removeItem(at: outputURL)
        return data
    }
    
    // MARK: - Abort Processing
    func abortProcessing() {
        print("ðŸš« [ABORT] Aborting all processing")
        
        // Stop recording if active
        if isRecording {
            print("   ðŸ›‘ Stopping active recording")
            audioRecorder?.stop()
            audioRecorder = nil
            isRecording = false
            isPaused = false
            
            // Stop timers
            recordingTimer?.invalidate()
            recordingTimer = nil
            chunkTimer?.invalidate()
            chunkTimer = nil
            
            // Stop live activity
            stopLiveActivity()
            
            // Deactivate audio session
            do {
                try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
                isAudioSessionSetup = false
            } catch {
                print("Warning: Failed to deactivate audio session during abort: \(error.localizedDescription)")
            }
        }
        
        // Stop file processing
        if isFileProcessing {
            print("   ðŸ›‘ Stopping file processing")
            isFileProcessing = false
        }
        
        // Cancel background task
        if backgroundTaskIdentifier != .invalid {
            UIApplication.shared.endBackgroundTask(backgroundTaskIdentifier)
            backgroundTaskIdentifier = .invalid
        }
        
        // Clear processing state
        isProcessing = false
        isFinalized = false
        currentlyTranscribingChunksCount = 0
        processingChunks.removeAll()
        
        // Clear data
        accumulatedTranscript = ""
        transcriptionBlocks.removeAll()
        completedTranscription = ""
        completedAudioFileURL = nil
        isTranscriptionReady = false
        isDataReady = false
        isTranscriptionComplete = false
        
        // Clean up temporary files
        cleanupTemporaryChunks()
        
        print("   âœ… Processing aborted")
    }
    
    func scheduleTranscriptionTask() {
        let request = BGProcessingTaskRequest(identifier: "com.punty.transcription")
        request.requiresNetworkConnectivity = true
        request.requiresExternalPower = false
        do {
            try BGTaskScheduler.shared.submit(request)
            print("âœ… Transcription background task scheduled")
        } catch {
            print("âŒ Failed to schedule transcription task: \(error)")
        }
    }

    func scheduleAudioProcessingTask() {
        let request = BGProcessingTaskRequest(identifier: "com.punty.audioProcessing")
        request.requiresNetworkConnectivity = true
        do {
            try BGTaskScheduler.shared.submit(request)
            print("âœ… Audio processing background task scheduled")
        } catch {
            print("âŒ Failed to schedule audio processing task: \(error)")
        }
    }
    
    @MainActor
    func resumeRecordingIfNeeded() async {
        if isRecording {
            print("ðŸ”„ Resuming recording in background")
            startRecordingMonitor()
            startTimers()
        }
    }

    @MainActor
    func resumeFileProcessingIfNeeded() async {
        if isFileProcessing {
            print("ðŸ”„ Resuming file processing in background")
            if let fileURL = audioFileURL {
                await processAudioFileInChunks(fileURL)
            }
        }
    }
    
    // If you need to access the final JSON format elsewhere in your codebase
    func getFinalJSONTranscription() -> String {
        return generateJSONFromBlocks()
    }
    
    // If you need the raw transcription blocks
    func getTranscriptionBlocks() -> [TranscriptionBlock] {
        return transcriptionBlocks.sorted { $0.start < $1.start }
    }
    
    func reset() {
        resetRecordingState()
        
        isAudioFileMode = false
        audioFileName = ""
        audioFileDuration = 0
        audioFileURL = nil
        fileProcessingProgress = 0.0
        isFileProcessing = false
        
        // NEW: Reset category selection state
        selectedCategoryName = nil
        selectedCategoryHue = 0.0
        isCategorySelected = false
        isCompletingFromNoteView = false
    }

    // EXACT COPY from old working version
    func pauseRecording() {
        guard isRecording, !isPaused else { return }
        isPaused = true
        if let recorder = audioRecorder, recorder.isRecording {
            let chunkURL = recorder.url
            recorder.stop()
            print("Finalized chunk due to pause: \(chunkURL.lastPathComponent)")
            audioChunks.append(chunkURL)
            processingChunks.append(chunkURL)
            processChunk(at: chunkURL)
            self.audioRecorder = nil
        } else {
             audioRecorder?.pause()
        }
        updateLiveActivity()
        print("Recording paused.")
    }

    func resumeRecording() {
        guard isRecording, isPaused else { return }
        
        // Re-setup audio session if needed
        if !isAudioSessionSetup {
            setupAudioSession()
        }
        
        // Try to reactivate audio session
        do {
            try AVAudioSession.sharedInstance().setActive(true, options: .notifyOthersOnDeactivation)
            
            isPaused = false
            wasInterrupted = false
            interruptionMessage = ""
            
            startNewChunkRecording()
            updateLiveActivity()
            
            print("âœ… Recording resumed successfully.")
        } catch {
            print("âŒ Failed to resume recording: \(error.localizedDescription)")
            
            interruptionMessage = "Unable to resume: \(error.localizedDescription)"
            
            // Notify user of the failure
            NotificationManager.shared.scheduleLocalNotification(
                title: "Errore di registrazione",
                body: "Tocca per riavviare la registrazione.",
                inSeconds: 1
            )
        }
    }
}

extension TranscriptionManager: AVAudioRecorderDelegate {
    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        if !flag {
            print("âŒ Audio recording finished unsuccessfully for chunk: \(recorder.url.lastPathComponent)")
        } else {
            print("âœ“ Audio recording finished successfully for chunk: \(recorder.url.lastPathComponent)")
        }
    }

    func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        if let error = error {
            print("âŒ Audio recording encode error for chunk \(recorder.url.lastPathComponent): \(error.localizedDescription)")
            DispatchQueue.main.async {
                 if self.isRecording {
                    self.stopRecording()
                 }
            }
        }
    }
}

actor TranscribeLock {
    private var locked = false
    func withLock<T>(_ body: @Sendable () async throws -> T) async rethrows -> T {
        while locked { await Task.yield() }
        locked = true
        defer { locked = false }
        return try await body()
    }
}

extension TranscriptionManager {
    private static var liveActivity: Activity<RecordingAttributes>?

    func startLiveActivity() {
        let attributes = RecordingAttributes()
        let contentState = RecordingAttributes.ContentState(
            status: .recording,
            time: formattedRecordingTime
        )

        do {
            Self.liveActivity = try Activity<RecordingAttributes>.request(
                attributes: attributes,
                contentState: contentState,
                pushType: nil
            )
            print("âœ… Live Activity avviata")
        } catch {
            print("âŒ Impossibile avviare Live Activity: \(error.localizedDescription)")
        }
    }

    func updateLiveActivity() {
        guard let activity = Self.liveActivity else { return }
        let updatedState = RecordingAttributes.ContentState(
            status: .recording,
            time: formattedRecordingTime
        )
        Task {
            await activity.update(using: updatedState)
        }
    }

    func stopLiveActivity() {
        Task {
            await Self.liveActivity?.end(
                using: RecordingAttributes.ContentState(status: .recording, time: formattedRecordingTime),
                dismissalPolicy: .immediate
            )
            Self.liveActivity = nil
        }
    }
}
