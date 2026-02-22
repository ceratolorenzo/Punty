import Foundation
import UIKit
import Combine
import CoreData
import Network
import UserNotifications

enum GPTError: Error {
    case rateLimitExceeded
    case quotaExceeded
    case apiError(String)
    case networkError(Error)
    case invalidResponse
}

// MARK: - Network Monitor
class NetworkMonitor: ObservableObject {
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "NetworkMonitor")

    @Published var isConnected: Bool = false

    init() {
        monitor.pathUpdateHandler = { path in
            DispatchQueue.main.async {
                self.isConnected = path.status == .satisfied
            }
        }
        monitor.start(queue: queue)
    }
}

class GPTService: ObservableObject {
    private let apiKey: String
    private let baseURL = "https://api.openai.com/v1"
    private let endpoint = "/chat/completions"
    private let networkMonitor = NetworkMonitor()

    init(apiKey: String) {
        self.apiKey = apiKey
    }
    
    // MARK: - Private Helper for Network Connectivity
    private func awaitNetworkConnectivity() async throws {
        if !networkMonitor.isConnected {
            print("No network connection. Waiting for connection to come back online...")
            _ = try await withCheckedThrowingContinuation { continuation in
                var cancellable: AnyCancellable?
                cancellable = networkMonitor.$isConnected
                    .dropFirst()
                    .sink { isConnected in
                        if isConnected {
                            print("Network connection restored.")
                            cancellable?.cancel()
                            continuation.resume(returning: ())
                        }
                    }
            }
        }
    }
    
    private func loadSystemPrompt() throws -> String {
        // Load prompt from app bundle
        if let path = Bundle.main.path(forResource: "prompt_it", ofType: "txt") {
            do {
                return try String(contentsOfFile: path, encoding: .utf8)
            } catch {
                throw GPTError.apiError("Failed to read prompt.txt from app bundle: \(error.localizedDescription)")
            }
        }
        
        // No prompt file found - throw error
        throw GPTError.apiError("prompt.txt file not found. Please add prompt.txt to your app bundle or Documents directory.")
    }
    
    private func loadJsonSchema() throws -> [String: Any] {
        if let path = Bundle.main.path(forResource: "json_schema", ofType: "txt") {
            do {
                let schemaString = try String(contentsOfFile: path, encoding: .utf8)
                guard let data = schemaString.data(using: .utf8),
                      let schemaDict = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    throw GPTError.apiError("Failed to parse json_schema.txt as JSON")
                }
                return schemaDict
            } catch {
                throw GPTError.apiError("Failed to read json_schema.txt from bundle: \(error.localizedDescription)")
            }
        }
        throw GPTError.apiError("json_schema.txt file not found in app bundle.")
    }
    
    // Single API call to process transcription with streaming
    func processTranscription(from transcriptionJson: String) -> AsyncThrowingStream<String, Error> {
        return AsyncThrowingStream { continuation in
            Task {
                do {
                    let systemPrompt = try loadSystemPrompt()
                    let jsonSchema = try loadJsonSchema()
                    
                    // TranscriptionJson is already in the expected format
                    let messages: [[String: String]] = [
                        ["role": "system", "content": systemPrompt],
                        ["role": "user", "content": transcriptionJson]
                    ]
                    
                    let body: [String: Any] = [
                        "model": "gpt-5-mini",
                        "messages": messages,
                        "response_format": [
                            "type": "json_schema",
                            "json_schema": jsonSchema
                        ],
                        "max_completion_tokens": 8000,
                        "reasoning_effort": "low",
                        "stream": true
                    ]

                    try await makeStreamingGPTRequest(with: body) { chunk in
                        continuation.yield(chunk)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }
    
    func streamTranscription(
        transcription: String,
        context: NSManagedObjectContext,
        noteID: UUID,
        onFirstContent: @escaping () -> Void,
        onUpdate: @escaping (String) -> Void
    ) async throws {
        print("🚀 [GPT_API] streamTranscription called")
        print("   - noteID: \(noteID)")
        print("   - transcription length: \(transcription.count)")
        
        // FIXED: Parse the JSON transcription blocks array from TranscriptionManager
        guard let data = transcription.data(using: .utf8),
              let transcriptionBlocks = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            print("❌ Failed to parse transcription blocks array")
            print("   - Raw transcription: \(transcription)")
            throw GPTError.apiError("Invalid transcription blocks array format")
        }
        
        // FIXED: Create the structured JSON with user_description here
        let structuredData: [String: Any] = [
            "transcription_blocks": transcriptionBlocks
        ]
        
        // Convert to JSON string for API call
        guard let finalData = try? JSONSerialization.data(withJSONObject: structuredData, options: .prettyPrinted),
              let finalTranscriptionJson = String(data: finalData, encoding: .utf8) else {
            throw GPTError.apiError("Failed to serialize structured transcription JSON")
        }
        
        print("   - Processing \(transcriptionBlocks.count) transcription blocks")
        print("   - Final JSON preview: \(String(finalTranscriptionJson.prefix(200)))...")
        
        // Use single streaming API call with the structured JSON input
        let stream = processTranscription(from: finalTranscriptionJson)

        var accumulatedText = ""
        var firstContentReceived = false
        
        for try await chunk in stream {
            accumulatedText += chunk
            
            if !firstContentReceived && !accumulatedText.isEmpty {
                firstContentReceived = true
                DispatchQueue.main.async {
                    onFirstContent()
                }
            }
            
            DispatchQueue.main.async {
                onUpdate(accumulatedText)
            }
        }

        // Find existing note with the passed UUID
        let fetchRequest: NSFetchRequest<Note> = Note.fetchRequest()
        fetchRequest.predicate = NSPredicate(format: "id == %@", noteID as CVarArg)
        
        do {
            let notes = try context.fetch(fetchRequest)
            if let note = notes.first {
                print("   ✅ Target note found: \(note.title ?? "Untitled")")
                print("   ✅ Note category: \(note.category?.name ?? "No category")")
            } else {
                print("   ❌ CRITICAL: Target note with ID \(noteID) not found!")
                throw GPTError.apiError("Target note not found in database")
            }
        } catch {
            print("   ❌ Database error: \(error.localizedDescription)")
            throw error
        }
        
        if let existingNote = try context.fetch(fetchRequest).first {
            existingNote.updatedAt = Date()
            // Estrai title e notes dal JSON accumulato
            if let data = accumulatedText.data(using: .utf8),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                if let title = json["title"] as? String {
                    existingNote.title = title
                }
                if let notes = json["notes"] as? String {
                    existingNote.content = notes
                }
                
                // Populate the new marker relationship
                if let markerArray = json["markers"] as? [[String: Any]] {
                    // First, clear any existing markers to avoid duplicates
                    if let existingMarkers = existingNote.markers as? Set<Marker> {
                        for markerObject in existingMarkers {
                            context.delete(markerObject)
                        }
                    }
                    
                    // Create and populate new Marker objects from the JSON data
                    for markerData in markerArray {
                        guard let id = markerData["id"] as? String,
                              let title = markerData["title"] as? String,
                              let start = markerData["start"] as? Int,
                              let end = markerData["end"] as? Int else {
                            print("   ❌ Failed to parse marker entry: \(markerData)")
                            continue
                        }
                        
                        let newMarker = Marker(context: context)
                        newMarker.id = id
                        newMarker.title = title
                        newMarker.start = Double(start)
                        newMarker.end = Double(end)
                        
                        // Add the new Marker to the Note's relationship
                        existingNote.addToMarkers(newMarker)
                    }
                    
                    print("   ✅ Markers relationship successfully populated with \(markerArray.count) entries.")
                } else {
                    print("   ❌ Markers key not found or in invalid format in JSON.")
                }
            }
            
            DispatchQueue.main.async {
                NotificationManager.shared.scheduleLocalNotification(
                    title: "Nota pronta!",
                    body: "Apri l'app per leggere la tua nota.",
                    inSeconds: 1
                )
            }
            
            try context.save()
        }
    }
    
    private func makeStreamingGPTRequest(with body: [String: Any], onChunk: @escaping (String) -> Void) async throws {
        try await awaitNetworkConnectivity()
        print("Network is online. Proceeding with streaming GPT request.")
        
        guard let url = URL(string: baseURL + endpoint) else {
            throw GPTError.invalidResponse
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 30
        
        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        } catch {
            throw GPTError.invalidResponse
        }
                        
        let (result, response) = try await URLSession.shared.bytes(for: request)
                        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw GPTError.invalidResponse
        }
                        
        switch httpResponse.statusCode {
        case 429:
            throw GPTError.rateLimitExceeded
        case 402:
            throw GPTError.quotaExceeded
        case 200...299:
            break
        default:
            let data = try await URLSession.shared.data(for: request).0
            if let errorResponse = try? JSONDecoder().decode(GPTErrorResponse.self, from: data) {
                throw GPTError.apiError("HTTP \(httpResponse.statusCode): \(errorResponse.error.message)")
            } else {
                throw GPTError.apiError("HTTP \(httpResponse.statusCode)")
            }
        }
                        
        var buffer = ""
        
        for try await line in result.lines {
            guard line.hasPrefix("data: ") else { continue }
            let json = String(line.dropFirst(6))
            
            if json == "[DONE]" { break }
            
            guard let data = json.data(using: .utf8),
                  let response = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let choices = response["choices"] as? [[String: Any]],
                  let choice = choices.first,
                  let delta = choice["delta"] as? [String: Any],
                  let content = delta["content"] as? String else {
                continue
            }
            
            buffer += content
            if content.contains(" ") {
                onChunk(buffer)
                buffer = ""
            }
        }
        
        if !buffer.isEmpty {
            onChunk(buffer)
        }
    }
}

// Response models
struct GPTResponse: Codable {
    let choices: [Choice]
    let id: String
    let model: String
    let created: Int
    let usage: Usage?
    let system_fingerprint: String?
}

struct Choice: Codable {
    let index: Int
    let delta: Delta
    let finish_reason: String?
}

struct Delta: Codable {
    let role: String?
    let content: String?
}

struct Usage: Codable {
    let prompt_tokens: Int
    let completion_tokens: Int
    let total_tokens: Int
}

// Error response model
struct GPTErrorResponse: Codable {
    let error: GPTErrorDetail
}

struct GPTErrorDetail: Codable {
    let message: String
    let type: String?
    let param: String?
    let code: String?
}
