//
//  WelcomeNote.swift
//  Punty
//
//  Created by Lorenzo Cerato on 25/09/25.
//

import Foundation
import CoreData
import AVFoundation

extension CoreDataManager {
    @MainActor
    func createWelcomeNoteIfNeeded(force: Bool = false) async {
        let userDefaultsKey = "punty_welcome_note_saved_v1"
        if !force && UserDefaults.standard.bool(forKey: userDefaultsKey) {
            print("[WelcomeNote] Already created – skipping.")
            return
        }

        let bundle = Bundle.main

        // Helper that reads a text resource
        func loadText(resource: String, ext: String) -> String {
            guard let url = bundle.url(forResource: resource, withExtension: ext) else {
                fatalError("[WelcomeNote] \(resource).\(ext) not found in bundle")
            }

            do {
                return try String(contentsOf: url, encoding: .utf8)
            } catch {
                fatalError("[WelcomeNote] Failed to read \(resource).\(ext): \(error.localizedDescription)")
            }
        }

        // Load text assets
        let title = "Benvenuto in Punty!"
        let content = loadText(resource: "welcome_content", ext: "md")
        let transcription = loadText(resource: "welcome_transcription", ext: "txt")

        // Load audio file into Data
        var audioFileURL: Data? = nil
        if let audioURL = bundle.url(forResource: "welcome_audio", withExtension: "m4a") {
            do {
                audioFileURL = try Data(contentsOf: audioURL)
                print("[WelcomeNote] Loaded audio size: \(audioFileURL?.count ?? 0) bytes")
            } catch {
                fatalError("[WelcomeNote] Failed to load audio: \(error.localizedDescription)")
            }
        } else {
            fatalError("[WelcomeNote] welcome_audio.m4a not found in bundle")
        }

        // Create the Note in Core Data
        let ctx = self.context
        let note = Note(context: ctx)

        // Optional: deterministic UUID so it's easy to find later
        let fixedUUIDString = "00000000-0000-0000-0000-000000000001"
        note.id = UUID(uuidString: fixedUUIDString) ?? UUID()

        note.title = title
        note.content = content
        note.transcription = transcription
        note.audioFileURL = nil
        note.createdAt = Date()
        note.updatedAt = Date()

        // Don't assign any category - let NoteView handle the virtual "Tutorial" category
        note.category = nil

        // Create markers that correspond to the content sections
        createWelcomeNoteMarkers(for: note, in: ctx)

        do {
            try ctx.save()
            UserDefaults.standard.set(true, forKey: userDefaultsKey)
            UserDefaults.standard.set(note.id?.uuidString, forKey: "punty_welcome_note_id_v1")
            print("[WelcomeNote] Created and saved welcome note with id: \(note.id?.uuidString ?? "nil")")
        } catch {
            print("[WelcomeNote] Failed to save welcome note: \(error.localizedDescription)")
        }
    }
    
    private func createWelcomeNoteMarkers(for note: Note, in context: NSManagedObjectContext) {
        // Define markers that correspond to the [[a1]], [[a2]], etc. sections in the content
        let markerData: [(id: String, title: String, start: Double, end: Double)] = [
            ("a1", "Introduzione", 0.0, 40.0),
            ("a2", "Funzionalità", 40.0, 56.0),
            ("a3", "Player", 56.0, 93.0),
            ("a4", "Piani e Privacy", 93.0, 122.0),
            ("a5", "Supporto", 122.0, 136.0)
        ]
        
        for data in markerData {
            let marker = Marker(context: context)
            marker.id = data.id
            marker.title = data.title
            marker.start = data.start
            marker.end = data.end
            marker.notes = note
        }
    }

    @MainActor
    func clearWelcomeNoteSavedFlag() {
        UserDefaults.standard.removeObject(forKey: "punty_welcome_note_saved_v1")
        UserDefaults.standard.removeObject(forKey: "punty_welcome_note_id_v1")
    }
}
