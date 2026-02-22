//
//  InputView.swift
//  Punty
//
//  Created by Lorenzo Cerato on 17/08/25.
//

import Foundation
import SwiftUI
import UniformTypeIdentifiers
import AVFoundation
import UIKit

enum InputType: CaseIterable {
    case recording
    case audioFile
    case document
    
    var id: String {
        switch self {
        case .recording: return "recording"
        case .audioFile: return "audioFile"
        case .document: return "document"
        }
    }
    
    var inputImage: String {
        switch self {
        case .recording: return "Headphones"
        case .audioFile: return "Speaker"
        case .document: return "Folder"
        }
    }
    
    var title: String {
        switch self {
        case .recording: return "Registrazione"
        case .audioFile: return "File audio"
        case .document: return "Documento"
        }
    }
    
    var description: String {
        switch self {
        case .recording: return "Registra una lezione, un meeting o le tue idee."
        case .audioFile: return "Carica una lezione o un audio già registrato."
        case .document: return "Riassumi un file PDF, Word e molto altro."
        }
    }
    
    var isAvailable: Bool {
        switch self {
        case .recording, .audioFile: return true
        case .document: return false
        }
    }
}

struct InputView: View {
    @State private var selectedInput: InputType = .recording
    @EnvironmentObject private var transcriptionManager: TranscriptionManager
    @Binding var showingActionSheet: Bool
    @Environment(\.dismiss) private var dismiss
    
    @State private var showingDocumentPicker = false
    
    // Permission / alert state
    @State private var showingPermissionDeniedAlert = false
    @State private var permissionAlertMessage: String = ""
    
    var body: some View {
        VStack {
            Text("Scegli il tipo di input")
                .font(.title2)
                .fontWeight(.semibold)
                .padding(.bottom)
                .padding(.top, (UIDevice.current.userInterfaceIdiom == .pad ? 0 : 20))
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 20) {
                    ForEach(InputType.allCases, id: \.id) { inputType in
                        InputElement(
                            inputType: inputType,
                            isSelected: selectedInput == inputType,
                            onTap: {
                                if inputType.isAvailable {
                                    withAnimation(.easeInOut(duration: 0.3)) {
                                        selectedInput = inputType
                                    }
                                }
                            }
                        )
                    }
                }
                .padding(.horizontal)
            }
            .padding(.bottom)
            .padding(.top, 10)
            
            HStack {
                Spacer()
                Button {
                    // Action based on selected input
                    handleStartAction(for: selectedInput)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.right")
                        Text("Inizia")
                    }
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(height: 54)
                    .padding(.horizontal, 26)
                    .background {
                        Capsule()
                            .fill(.black)
                            .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
                    }
                }
                .disabled(!selectedInput.isAvailable)
                .opacity(selectedInput.isAvailable ? 1.0 : 0.6)
            }
            .padding(.horizontal)
            .padding(.top, 10)
        }
        .padding(.top)
        .sheet(isPresented: $showingDocumentPicker) {
            DocumentPickerView { audioFileURL in
                // Load file into manager
                transcriptionManager.loadAudioFile(from: audioFileURL)

                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    dismiss()
                    showingActionSheet = true
                }
            }
        }
        // If permission was denied previously, offer a settings button
        .alert("Permesso microfono negato", isPresented: $showingPermissionDeniedAlert, actions: {
            Button("Apri Impostazioni") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url, options: [:], completionHandler: nil)
                }
            }
            Button("Annulla", role: .cancel) {}
        }, message: {
            Text(permissionAlertMessage)
        })
    }
    
    private func handleStartAction(for inputType: InputType) {
        switch inputType {
        case .recording:
            // New flow:
            // 1) Request/check mic permission
            // 2) If granted → dismiss Input sheet, present Action sheet and start recording
            // 3) If denied → show alert (with "Open Settings")
            requestMicrophonePermission { granted in
                DispatchQueue.main.async {
                    if granted {
                        // proceed with UI transitions + start recording
                        dismiss()
                        // ensure UI transitions finish before opening action sheet / starting recording
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                            showingActionSheet = true
                            // small async delay to make sure action sheet's view is on screen before starting recording
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                                transcriptionManager.toggleRecording()
                            }
                        }
                    } else {
                        // show an alert to guide user to Settings (since iOS won't re-show the system prompt if previously denied)
                        permissionAlertMessage = "Per registrare, l'app necessita del permesso al microfono. Vai nelle Impostazioni per abilitare il microfono per Punty."
                        showingPermissionDeniedAlert = true
                    }
                }
            }
            
        case .audioFile:
            showingDocumentPicker = true
            
        case .document:
            // Document processing (currently not available)
            break
        }
    }
    
    private func requestMicrophonePermission(completion: @escaping (Bool) -> Void) {
        let status = AVAudioSession.sharedInstance().recordPermission
        switch status {
        case .granted:
            completion(true)
        case .undetermined:
            // Ask the system prompt now (this will show the standard permission popup)
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                DispatchQueue.main.async {
                    completion(granted)
                }
            }
        case .denied:
            // Already denied: iOS won't show the prompt again. Return false so caller can present an alert to open Settings.
            completion(false)
        @unknown default:
            completion(false)
        }
    }
}

struct InputElement: View {
    let inputType: InputType
    let isSelected: Bool
    let onTap: () -> Void
    
    var body: some View {
        VStack(spacing: 8) {
            Image(inputType.inputImage)
                .resizable()
                .scaledToFill()
                .animation(.easeInOut(duration: 0.2), value: isSelected)
                .frame(width: 170, height: 170)
            
            Text(inputType.title)
                .fontWeight(.semibold)
                .font(.system(size: 17))
            
            Text(inputType.description)
                .opacity(0.4)
                .fontWeight(.regular)
                .font(.system(size: 12))
                .padding(.horizontal)
                .animation(.easeInOut(duration: 0.3), value: isSelected)
        }
        .multilineTextAlignment(.center)
        .frame(width: 170)
        .padding(.bottom, 20)
        .padding(.vertical, 5)
        .padding(.horizontal, 10)
        .foregroundStyle(isSelected ? .white : .black)
        .background(
            RoundedRectangle(cornerRadius: 40)
                .fill(isSelected ? .black : Color(hex: "EFEFEF"))
                .animation(.easeInOut(duration: 0.3), value: isSelected)
        )
        .overlay(
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(isSelected ? .white : .black.opacity(0.2))
                .padding(16),
            alignment: .topTrailing
        )
        .overlay {
            if !inputType.isAvailable {
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: 40)
                        .fill(.white.opacity(0.5))
                        .overlay(
                            RoundedRectangle(cornerRadius: 40)
                                .strokeBorder(.black.opacity(0.1), style: StrokeStyle(lineWidth: 1, dash: [5]))
                        )
                    
                    PopUp(icon: "exclamationmark.triangle.fill", color: .yellow, content: "Disponibile a breve")
                        .padding(.top)
                }
            }
        }
        .shadow(color: isSelected ? .black.opacity(0.15) : .clear, radius: 8, y: 4)
        .animation(.easeInOut(duration: 0.3), value: isSelected)
        .onTapGesture {
            onTap()
        }
        .disabled(!inputType.isAvailable)
    }
}

struct DocumentPickerView: UIViewControllerRepresentable {
    let onAudioFileSelected: (URL) -> Void
    
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let supportedTypes: [UTType] = [
            .audio,
            .mp3,
            .wav,
            .aiff,
            UTType(filenameExtension: "flac") ?? .audio,
            UTType(filenameExtension: "ogg") ?? .audio,
            UTType(filenameExtension: "webm") ?? .audio
        ]
        
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: supportedTypes)
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false
        return picker
    }
    
    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, UIDocumentPickerDelegate {
        let parent: DocumentPickerView
        
        init(_ parent: DocumentPickerView) {
            self.parent = parent
        }
        
        func documentPicker(_ controller: UIDocumentPickerViewController,
                            didPickDocumentsAt urls: [URL]) {
            guard let selectedURL = urls.first else { return }

            // Start security-scoped access
            guard selectedURL.startAccessingSecurityScopedResource() else {
                print("❌ Failed to access security-scoped resource")
                return
            }
            defer { selectedURL.stopAccessingSecurityScopedResource() }

            // Copy file to app's documents directory
            let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let destinationURL = documentsPath.appendingPathComponent(selectedURL.lastPathComponent)

            do {
                if FileManager.default.fileExists(atPath: destinationURL.path) {
                    try FileManager.default.removeItem(at: destinationURL)
                }
                try FileManager.default.copyItem(at: selectedURL, to: destinationURL)
                parent.onAudioFileSelected(destinationURL)
            } catch {
                print("Error copying audio file: \(error.localizedDescription)")
            }
        }
    }
}
