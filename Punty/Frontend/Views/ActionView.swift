//
//  ActionView.swift
//  Punty
//
//  Created by Lorenzo Cerato on 03/06/25.
//

import Foundation
import SwiftUI
import Sticker

struct ActionView: View {
    @EnvironmentObject private var transcriptionManager: TranscriptionManager
    
    @Binding var showingCategorySheet: Bool
    @Environment(\.dismiss) private var dismiss
    
    @State private var rotation: Double = 0
    @State private var isRotating: Bool = false
    @State private var rotationTimer: Timer?

    var body: some View {
        VStack(spacing: 10) {
            //Title
            Text(transcriptionManager.isAudioFileMode ? "File audio caricato" : "Nuova registrazione")
                .font(.title2)
                .fontWeight(.semibold)
                .padding(.top, (UIDevice.current.userInterfaceIdiom == .pad ? 0 : 20))
            
            if transcriptionManager.wasInterrupted && !transcriptionManager.interruptionMessage.isEmpty {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.orange)
                    Text(transcriptionManager.interruptionMessage)
                        .font(.caption)
                        .foregroundColor(.orange)
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.orange.opacity(0.1))
                )
                .padding(.horizontal)
            }
            
            // Timer or File Info
            if transcriptionManager.isAudioFileMode {
                VStack(spacing: 4) {
                    Text(transcriptionManager.audioFileName)
                        .font(.title3)
                        .fontWeight(.semibold)
                        .foregroundStyle(.black.opacity(0.6))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                    
                    Text("Durata: \(transcriptionManager.formattedDuration)")
                        .font(.callout)
                        .foregroundStyle(.black.opacity(0.4))
                }
                .padding(.horizontal)
            } else {
                Text(transcriptionManager.formattedRecordingTime)
                    .font(.title3)
                    .fontWeight(.semibold)
                    .foregroundStyle(.black.opacity(0.4))
                    .contentTransition(.numericText())
                    .monospacedDigit()
                    .animation(.easeInOut, value: transcriptionManager.formattedRecordingTime)
            }
            
            // CD or File Icon
            if transcriptionManager.isAudioFileMode {
                FileIcon()
            } else {
                CD()
                    .rotationEffect(Angle(degrees: rotation))
                    .onAppear {
                        if !transcriptionManager.isPaused {
                            startRotation()
                        }
                    }
                    .onChange(of: transcriptionManager.isPaused) { _, isPaused in
                        if isPaused {
                            stopRotation()
                        } else {
                            startRotation()
                        }
                    }
            }
            
            //Buttons
            HStack(spacing: 10) {
                if transcriptionManager.isAudioFileMode {
                    // File mode buttons
                    Button {
                        // Cancel file processing
                        transcriptionManager.reset()
                        dismiss()
                    } label: {
                        HStack(spacing: 6) {
                            Spacer()
                            Image(systemName: "xmark")
                            Text("Annulla")
                            Spacer()
                        }
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.black)
                        .frame(height: 54)
                        .padding(.horizontal, 26)
                        .background {
                            Capsule()
                                .fill(.gray.opacity(0.1))
                        }
                    }
                    
                    // Process button
                    Button {
                        transcriptionManager.startAudioFileProcessing()
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            showingCategorySheet = true
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Spacer()
                            Image(systemName: "waveform")
                            Text("Elabora")
                            Spacer()
                        }
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white)
                        .frame(height: 54)
                        .padding(.horizontal, 26)
                        .background {
                            Capsule()
                                .fill(.black)
                                .shadow(color: .black.opacity(0.1), radius: 12, y: 6)
                        }
                    }
                } else {
                    // Recording mode buttons (existing)
                    Button {
                        if transcriptionManager.isPaused {
                            transcriptionManager.resumeRecording()
                        } else {
                            transcriptionManager.pauseRecording()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Spacer()
                            if transcriptionManager.wasInterrupted {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(.orange)
                            }
                            Image(systemName: transcriptionManager.isPaused ? "play.fill" : "pause")
                            Text(transcriptionManager.isPaused ?
                                 (transcriptionManager.wasInterrupted ? "Riprendi" : "Riavvia") :
                                 "Pausa")
                            Spacer()
                        }
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(transcriptionManager.wasInterrupted ? .orange : .black)
                        .frame(height: 54)
                        .padding(.horizontal, 26)
                        .background {
                            Capsule()
                                .fill(transcriptionManager.wasInterrupted ?
                                      Color.orange.opacity(0.1) :
                                      Color.gray.opacity(0.1))
                        }
                    }
                    
                    Button {
                        transcriptionManager.toggleRecording()
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            showingCategorySheet = true
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Spacer()
                            Image(systemName: "hand.raised.fill")
                            Text("Termina")
                            Spacer()
                        }
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white)
                        .frame(height: 54)
                        .padding(.horizontal, 26)
                        .background {
                            Capsule()
                                .fill(.black)
                                .shadow(color: .black.opacity(0.1), radius: 12, y: 6)
                        }
                    }
                }
            }
            .padding(.horizontal)
        }
        .padding(.top)
    }
    
    private func CD() -> some View {
        ZStack(alignment: .top) {
            Image("CD")
                .resizable()
                .scaledToFill()
                .frame(width: 270, height: 270)
                .shadow(color: .black.opacity(0.15), radius: 15, y: 4)
            
            Sticker(width: 40)
                .padding(.top, 35)
                .rotationEffect(Angle(degrees: 15))
                .shadow(radius: 4)
        }
        .padding(.vertical)
    }
    
    private func FileIcon() -> some View {
        VStack {
            Image(systemName: "waveform.circle.fill")
                .font(.system(size: 120))
                .foregroundStyle(.black.opacity(0.1))
            
            Text("Pronto per l'elaborazione")
                .font(.caption)
                .foregroundStyle(.black.opacity(0.4))
        }
        .padding(.vertical)
    }
    
    // Rotation controls
    private func startRotation() {
        // Invalidate any existing timer to avoid duplicates
        rotationTimer?.invalidate()
        
        // Use a timer to update the rotation angle every frame
        rotationTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { _ in
            withAnimation(.linear(duration: 1.0 / 60.0)) {
                self.rotation += 360 / (12 * 60) // 360 degrees in 12 seconds
            }
        }
    }
    
    private func stopRotation() {
        rotationTimer?.invalidate()
        rotationTimer = nil
    }
}

struct Sticker: View {
    var width: CGFloat = 40
    
    var body: some View {
        Image("Sticker")
            .resizable()
            .scaledToFill()
            .frame(width: width, height: width)
            .stickerEffect()
            .stickerCheckerScale(3)
            .stickerMotionEffect(.identity)
    }
}
