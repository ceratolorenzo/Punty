import SwiftUI
import CoreData
import MarkdownUI
import AVFoundation
import PDFKit

struct NoteView: View {
    var note: Note?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.managedObjectContext) private var viewContext
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var purchaseManager: PurchaseManager

    @State private var audioPlayer: AVAudioPlayer?
    @State private var isPlaying = false
    @State private var currentTime: TimeInterval = 0
    @State private var duration: TimeInterval = 0
    @State private var showTranscriptionSheet = false
    @State private var playbackTimer: Timer?
    @State private var playbackSpeed: Float = 1.0
    @State private var isViewReady = false
    @State private var hasAudioData = false
    @State private var inputAIText: String = ""
    @State private var showDeleteConfirmation = false
    @State private var isHighlightEnabled: Bool = true
    @State private var showGenerationPopup = false
    
    @State private var isScrolling = false
    @State private var wasPlayingBeforeScroll = false
    @State private var displayTime: TimeInterval = 0
    
    @State private var showingCategorySheetForPending = false
    @State private var showingActionSheet = false
    @State private var selectedCategoryForPending = ""
    @State private var selectedHueForPending: Double = 0.0
    @State private var sheetHeight: CGFloat = .zero
    
    @State private var showingCategorySheet = false
    @State private var selectedCategoryName: String = ""
    @State private var selectedCategoryHue: Double = 0.0
    
    var frameHeight: CGFloat = 54
    @State private var isMenuExpanded: Bool = false
    @State private var menuPosition: CGRect = .zero
    @State private var menuHeight: CGFloat = 0
    
    private var isWelcomeNote: Bool {
        return note?.id?.uuidString == "00000000-0000-0000-0000-000000000001"
    }
    
    private var isPending: Bool {
        return note?.isPending ?? false
    }

    private var displayCategoryName: String {
        if isWelcomeNote {
            return "Tutorial"
        }
        if isPending {
            return "In Sospeso"
        }
        return note?.category?.name ?? "Senza Categoria"
    }
    
    private var displayCategoryHue: Double {
        if isWelcomeNote {
            return 250.0 // Purple/blue color for tutorial
        }
        if isPending {
            return 30.0 // Orange/yellow color for pending
        }
        return note?.category?.hue ?? 314
    }
    
    @EnvironmentObject private var transcriptionManager: TranscriptionManager
    
    // Audio player delegate to handle completion
    @StateObject private var audioPlayerDelegate = AudioPlayerDelegateObject()
    
    private let availableSpeeds: [(label: String, value: Float)] = [
        ("1x", 1.0),
        ("1.5x", 1.5),
        ("2x", 2.0)
    ]
    
    // Default initializer for existing notes
    init(note: Note?) {
        self.note = note
    }
    
    // Data structure for marker segments
    struct MarkerSegment {
        let markerId: String
        let text: String
    }
    
    var body: some View {
        ZStack(alignment: .top) {
            // Get screen dimensions
            GeometryReader { geometry in
                content(geometry: geometry)
            }
            .ignoresSafeArea()
            .navigationBarBackButtonHidden(true)
            .toolbar(.hidden)
            
            VStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 18, weight: .regular))
                            .foregroundStyle(.black)
                            .padding(14)
                            .background {
                                Circle()
                                    .pillowMaterial()
                            }
                    }
                    Spacer()
                }
                .padding(.horizontal)
                .padding(.top, 4)
                Spacer()
            }
            
            // AudioIsland - positioned at bottom
            if (!transcriptionManager.isStreaming || transcriptionManager.streamingText.isEmpty) && (hasAudioData || audioPlayer != nil || isPending) {
                VStack {
                    Spacer()
                    makeAudioIsland()
                        .opacity(isViewReady ? 1 : 0)
                        .animation(.easeIn(duration: 0.3), value: isViewReady)
                        .padding(.bottom, 6)
                }
            } else {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button {
                            showDeleteConfirmation = true
                        } label: {
                            Image(systemName: "trash")
                                .foregroundStyle(.red)
                                .opacity(0.8)
                                .frame(width: 54, height: 54)
                                .background {
                                    RoundedRectangle(cornerRadius: 17)
                                        .pillowMaterial()
                                }
                        }
                        .padding(.horizontal)
                    }
                    .padding(.bottom, 6)
                }
            }
        }
        .onAppear {
            print("📱 [NOTEVIEW] onAppear")
            print("   Note ID: \(note?.id?.uuidString ?? "nil")")
            
            if let audioRef = note?.audioFileURL {
                print("   Audio reference: \(audioRef.prefix(100))")
                hasAudioData = !audioRef.isEmpty
            } else {
                print("   No audio reference")
                hasAudioData = false
            }
            
            selectedCategoryName = displayCategoryName
            selectedCategoryHue = displayCategoryHue
            
            // Try to initialize audio player
            if hasAudioData {
                print("   Has audio data, initializing player...")
                initializeAudioPlayer()
            } else {
                print("   No audio data available")
            }
            
            // Mark view as ready
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                isViewReady = true
            }
        }
        .onDisappear {
            cleanupAudioPlayer()
        }
        .onChange(of: currentTime) { oldTime, newTime in
            if !isScrolling {
                displayTime = newTime
            }
        }
        .onChange(of: note?.audioFileURL) { oldValue, newValue in
            print("📄 [NOTEVIEW] audioFileURL changed")
            print("   Old: \(oldValue?.prefix(50) ?? "nil")")
            print("   New: \(newValue?.prefix(50) ?? "nil")")
            print("   Note ID: \(note?.id?.uuidString ?? "nil")")
            
            // Update hasAudioData state
            hasAudioData = newValue != nil && !newValue!.isEmpty
            
            if let audioFileURL = newValue, !audioFileURL.isEmpty {
                print("🎵 Audio data became available, initializing player...")
                print("   Length: \(audioFileURL.count) chars")
                
                // Clean up existing player first
                cleanupAudioPlayer()
                
                // Initialize new player with a small delay to ensure file is written
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    self.initializeAudioPlayer()
                }
            } else if newValue == nil || newValue!.isEmpty {
                print("🚫 Audio data became unavailable")
                cleanupAudioPlayer()
                hasAudioData = false
            }
        }
        .onChange(of: transcriptionManager.isStreaming) { oldValue, newValue in
            print("📄 [NOTEVIEW] isStreaming changed: \(oldValue) -> \(newValue)")
            
            // When streaming stops, check if we should initialize audio player
            if oldValue && !newValue {
                print("📱 Streaming stopped, checking for audio data...")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    if let audioFileURL = self.note?.audioFileURL, !audioFileURL.isEmpty {
                        print("🎵 Found audio data after streaming stopped: \(audioFileURL.count) bytes")
                        self.hasAudioData = true
                    if self.audioPlayer == nil {
                            self.initializeAudioPlayer()
                        }
                    } else {
                        print("🚫 No audio data available after streaming stopped")
                    }
                }
            }
        }
        .onChange(of: scenePhase) { oldPhase, newPhase in
            if newPhase == .active && hasAudioData && audioPlayer == nil {
                print("📱 App became active, reinitializing missing audio player")
                initializeAudioPlayer()
            } else if newPhase == .background && isPlaying {
                // Pause playback when going to background to be a good citizen
                togglePlayback()
            }
        }
        .sheet(isPresented: $showingCategorySheet) {
            CategoryView(
                selectedCategory: $selectedCategoryName,
                selectedHue: $selectedCategoryHue,
                onCategorySelected: { name, hue in
                    assignCategoryToNote(name: name, hue: hue)
                }
            )
            .presentationDetents([.medium, .large])
            .presentationCornerRadius(42)
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showingCategorySheetForPending) {
            CategoryView(
                selectedCategory: $selectedCategoryForPending,
                selectedHue: $selectedHueForPending
            )
            .presentationDetents([.medium, .large])
            .presentationCornerRadius(42)
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showingActionSheet) { // For continue recording
            ActionView(showingCategorySheet: $showingCategorySheetForPending)
                .background(
                    GeometryReader { proxy in
                        Color.clear
                            .onAppear {
                                sheetHeight = proxy.size.height + (UIDevice.current.userInterfaceIdiom == .pad ? 30 : 0)
                            }
                            .onChange(of: proxy.size.height) { oldHeight, newHeight in
                                sheetHeight = newHeight + (UIDevice.current.userInterfaceIdiom == .pad ? 30 : 0)
                            }
                    }
                )
                .presentationDetents([.height(sheetHeight)])
                .presentationCornerRadius(42)
                .presentationDragIndicator(.hidden)
                .interactiveDismissDisabled()
        }
        .popUpNotification(isPresented: $showGenerationPopup,
                           icon: "exclamationmark.triangle",
                           color: .orange,
                           content: "Non uscire durante la generazione",
                           duration: 4)
        .alert("Elimina nota", isPresented: $showDeleteConfirmation) {
            Button("Annulla", role: .cancel) { }
            Button("Elimina", role: .destructive) {
                deleteNote()
            }
        } message: {
            Text("Sei sicuro di voler eliminare questa nota? Questa azione non può essere annullata.")
        }
        .sheet(isPresented: $showTranscriptionSheet) {
            NavigationStack {
                ScrollView {
                    Text(note?.transcription ?? "Nessuna trascrizione disponibile")
                        .font(.body.monospaced())
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .navigationTitle("Trascrizione")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Chiudi") { showTranscriptionSheet = false }
                    }
                }
            }
        }
    }
    
    @ViewBuilder
    private func content(geometry: GeometryProxy) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                //Hero section
                ZStack {
                    //Date metadata
                    HStack {
                        Spacer()
                        //Date
                        if let updatedAt = note?.updatedAt {
                            Text(formatDate(updatedAt))
                                .font(.footnote)
                                .fontWeight(.medium)
                                .foregroundColor(.black.opacity(0.3))
                        }
                        Spacer()
                    }
                    .padding(.top, 14)
                }
                .padding(.bottom, 14)
                
                ZStack {
                    // MODIFICATION HERE: Check note's property directly
                    if note?.isPending == true {
                        Text("Appunti sospesi")
                            .font(.largeTitle)
                            .fontWeight(.semibold)
                            .transition(.opacity)
                    } else if let title = note?.title, title.isEmpty {
                        SkeletonView(.rect(cornerRadius: 12))
                            .frame(width: geometry.size.width * 0.65, height: 38)
                            .transition(.opacity)
                    } else {
                        Text(note?.title ?? "Appunti")
                            .font(.largeTitle)
                            .fontWeight(.semibold)
                            .transition(.opacity)
                    }
                }
                // FIX: Use consistent String IDs
                // MODIFICATION HERE: Check note's property directly
                .id(note?.isPending == true ? "pending" : (note?.content?.isEmpty == false ? "content" : "skeleton"))
                .animation(.smooth, value: note?.title)
                
                NoteChips()
                    .padding(.vertical, 6)
                
                //Generated content
                // MODIFICATION HERE: Check note's property directly
                if note?.isPending == true {
                    pendingContentView()
                } else {
                    // Existing logic for Streaming or Saved Content
                    ZStack {
                        if transcriptionManager.isStreaming && !transcriptionManager.streamingText.isEmpty {
                            // Streaming content
                            StreamingTextView(streamingText: $transcriptionManager.streamingText)
                                .transition(.opacity)
                        }

                        if !transcriptionManager.isStreaming, let content = note?.content, !content.isEmpty {
                            // Saved content split by markers
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(extractMarkerSegments(content), id: \.markerId) { segment in
                                    let topPadding: CGFloat = segment.text.hasPrefix("##") || segment.text.hasPrefix("###") ? 12 : 0
                                    
                                    Markdown { segment.text }
                                        .markdownTextStyle(\.text) {
                                            ForegroundColor(.primary)
                                            BackgroundColor(
                                                isHighlightEnabled && isMarkerActive(segment.markerId) ?
                                                    Color(hue: displayCategoryHue / 360,
                                                          saturation: Theme.Saturation.gradientTop,
                                                          brightness: Theme.Brightness.gradientTop)
                                                    : .clear
                                            )
                                        }
                                        .markdownTheme(.gitHub)
                                        .padding(.top, topPadding)
                                        .cornerRadius(6)
                                        .contentShape(RoundedRectangle(cornerRadius: 6))
                                        .animation(.easeInOut(duration: 0.2),
                                                   value: isMarkerActive(segment.markerId))
                                        .onTapGesture {
                                            guard let marker = (note?.markers as? Set<Marker>)?.first(where: { $0.id == segment.markerId }),
                                                  let player = audioPlayer else { return }

                                            player.currentTime = marker.start
                                            currentTime = marker.start + 0.1
                                            displayTime = marker.start + 0.1
                                        }
                                }
                            }
                            .transition(.opacity)
                        }

                        if !transcriptionManager.isStreaming && (note?.content?.isEmpty ?? true) {
                            if transcriptionManager.isFileProcessing == true {
                                VStack {
                                    HStack {
                                        Text("Trascrivendo il file audio...")
                                            .fontWeight(.semibold)
                                        
                                        Spacer(minLength: 0)
                                        
                                        Text("\(Int((transcriptionManager.fileProcessingProgress) * 100))% completato")
                                            .fontWeight(.semibold)
                                    }
                                    .font(.system(size: 12))
                                    
                                    HStack(spacing: 4) {
                                        ForEach(0..<transcriptionManager.totalChunks, id: \.self) { index in
                                            if index < transcriptionManager.processedChunks {
                                                Capsule()
                                                    .frame(height: 6)
                                                    .foregroundStyle(.black)
                                                    .frame(maxWidth: .infinity)
                                            } else {
                                                SkeletonView(.rect(cornerRadius: 20))
                                                    .frame(height: 6)
                                                    .frame(maxWidth: .infinity)
                                            }
                                        }
                                    }
                                }
                            } else {
                                // Skeletons
                                VStack(alignment: .leading, spacing: 12) {
                                    ForEach(0..<13, id: \.self) { i in
                                        SkeletonView(.rect(cornerRadius: 12))
                                            .frame(width: geometry.size.width * (i == 12 ? 0.4 : (UIDevice.current.userInterfaceIdiom == .pad ? 0.94 : 0.9)), height: 20)
                                    }
                                }
                                .transition(.opacity)
                                .onAppear {
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                                        showGenerationPopup = true
                                    }
                                }
                            }
                        }
                    }
                    .id(transcriptionManager.isStreaming ? "streaming" : (note?.content?.isEmpty == false ? "content" : "skeleton"))
                    .animation(.smooth(duration: 0.3), value: transcriptionManager.isStreaming)
                    .animation(.smooth(duration: 0.3), value: note?.content)
                }
                
                if let transcription = note?.transcription, !transcription.isEmpty {
                    Button {
                        showTranscriptionSheet = true
                    } label: {
                        Label("Mostra trascrizione", systemImage: "doc.text.magnifyingglass")
                            .font(.callout)
                            .padding(8)
                            .foregroundStyle(.black)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Color(UIColor.systemGray5)))
                    }
                    .padding(.top, 12)
                }
                
                // Spacer to push content to fill minimum screen height
                Spacer(minLength: 0)
            }
            .padding()
            .padding(.top, 40)
            .padding(.bottom, (hasAudioData || audioPlayer != nil || note?.isPending == true) ? 140 : 80) // Extra padding when AudioIsland is shown
            // Set minimum frame height to ensure background fills screen
            .frame(minHeight: geometry.size.height - geometry.safeAreaInsets.top - geometry.safeAreaInsets.bottom)
            .background {
                Rectangle()
                    .fill(
                        ImagePaint(
                            image: Image("Paper"),
                            sourceRect: CGRect(x: 0, y: 0, width: 1, height: 1),
                            scale: 0.5
                        )
                        .opacity(0.2)
                    )
                    .ignoresSafeArea()
            }
        }
    }

    @ViewBuilder
    private func pendingContentView() -> some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Questa registrazione non è stata completata o processata. Puoi riprendere da dove hai lasciato o finalizzarla subito.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            
            // Action buttons (Continue/Complete)
            HStack(spacing: 12) {
                // Continue Recording button
                Button(action: {
                    handleContinueRecording()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "mic.circle.fill")
                        Text("Continua")
                            .fontWeight(.medium)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color.blue)
                    .foregroundStyle(.white)
                    .cornerRadius(12)
                }
                
                // Complete button
                Button(action: {
                    // Set the current note ID in the manager so CategoryView
                    // knows which note it needs to finalize.
                    if let noteID = note?.id {
                        transcriptionManager.currentNoteID = noteID
                        // Set the flag to indicate where the action is coming from
                        transcriptionManager.isCompletingFromNoteView = true
                        showingCategorySheetForPending = true
                    } else {
                        print("❌ Cannot complete pending note, ID is missing.")
                    }
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                        Text("Completa")
                            .fontWeight(.medium)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color.black)
                    .foregroundStyle(.white)
                    .cornerRadius(12)
                }
            }
            .padding(.top, 10)
        }
    }

    private func handleContinueRecording() {
        guard let note = note, let noteID = note.id else {
            print("❌ Cannot continue - note has no ID")
            return
        }
        
        Task {
            // Restore note data into transcription manager
            await transcriptionManager.continueRecording(
                from: noteID,
                existingTranscription: note.transcription ?? "",
                existingAudioPath: note.audioFileURL
            )
            
            // 1. Dismiss the current NoteView
            // Must run on MainActor
            await MainActor.run {
                dismiss()
            }
            
            // 2. Add a short delay to ensure the NoteView is fully popped from the stack
            try? await Task.sleep(for: .milliseconds(50))

            // 3. Show action sheet, which is owned by the main ContentView
            await MainActor.run {
                // We need to signal the ContentView to show the ActionView sheet.
                // Since this view doesn't own 'showingActionSheet', we rely on
                // another mechanism or a separate state in ContentView.
                // Assuming ContentView manages showingActionSheet for the standard flow,
                // we'll send a notification to trigger the sheet in ContentView.
                NotificationCenter.default.post(name: .puntyContinueRecording, object: nil)
            }
        }
    }
    
    private func extractPreviewText(from jsonString: String) -> String {
        // Assuming TranscriptionBlock is defined elsewhere and decoding is correct
        // Placeholder for missing definition
        // For now, let's return a simple preview from the transcription string if it's not a block structure
        if let data = jsonString.data(using: .utf8),
           let blocks = try? JSONDecoder().decode([TranscriptionBlock].self, from: data),
           let firstBlock = blocks.first {
            return firstBlock.text
        } else {
             // Fallback for non-structured transcription or if TranscriptionBlock is missing
             let maxLength = 150
             let prefix = jsonString.prefix(maxLength)
             return String(prefix) + (jsonString.count > maxLength ? "..." : "")
        }
    }

    
    @ViewBuilder
    private func makeAudioIsland() -> some View {
        AudioIsland(
            isPlaying: $isPlaying,
            currentTime: $displayTime,
            duration: $duration,
            playbackSpeed: $playbackSpeed,
            highlightEnabled: isHighlightEnabled,
            markers: Array(note?.markers as? Set<Marker> ?? []),
            availableSpeeds: availableSpeeds,
            onPlayPause: togglePlayback,
            onSkipBackward: skipBackward,
            onSkipForward: skipForward,
            onSeek: { newTime in
                guard let player = audioPlayer else { return }
                player.currentTime = newTime
                currentTime = newTime
                displayTime = newTime
            },
            onSpeedChange: { newSpeed in setPlaybackSpeed(newSpeed) },
            onDelete: {
                showDeleteConfirmation = true
            },
            onExport: { format in exportNote(as: format) },
            // FIX: Provide a mandatory closure, conditionalizing its inner logic
            onHighlightChange: { newValue in
                if !isPending {
                    isHighlightEnabled = newValue
                }
            },
            onScrollStart: { handleScrollStart() },
            onScrolling: { time in handleScrolling(time) },
            onScrollEnd: { time in handleScrollEnd(time) },
            // FIX: Provide a mandatory closure, conditionalizing its inner logic
            onChangeCategory: {
                if !isPending {
                    showingCategorySheet = true
                }
            },
            hue: displayCategoryHue
        )
    }
    
    private func NoteChips() -> some View {
        HStack(spacing: 8) {
            // Punty chip
            HStack(spacing: 4) {
                Image("SmallLogo")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 10, height: 10)
                Text(purchaseManager.planName == "free" ? "Punty Free" : "Punty Pro")
                    .font(.system(size: 12, weight: .medium))
            }
            .padding(8)
            .padding(.horizontal, 4)
            // *** CRITICAL FIX: Simplify skeleton logic for non-pending notes ***
            .foregroundStyle((note?.content?.isEmpty ?? true) && !isPending ? Color(hex: "d9d9d9") : .white)
            .background {
                RoundedRectangle(cornerRadius: 10)
                    .fill((note?.content?.isEmpty ?? true) && !isPending ? Color(hex: "d9d9d9") : .black)
            }
            .overlay {
                if (note?.content?.isEmpty ?? true) && !isPending {
                    SkeletonView(RoundedRectangle(cornerRadius: 8))
                        .transition(.opacity)
                }
            }
            // *** END FIX ***
            
            // Category chip - use display values
            HStack(spacing: 4) {
                Text(displayCategoryName)
                    .font(.system(size: 12, weight: .medium))
            }
            .padding(8)
            .padding(.horizontal, 4)
            // *** CRITICAL FIX: Simplify skeleton logic for non-pending notes ***
            .foregroundStyle((note?.content?.isEmpty ?? true) && !isPending ? Color(hex: "d9d9d9") :
                                Color(hue: displayCategoryHue / 360,
                                      saturation: Theme.Saturation.primary,
                                      brightness: Theme.Brightness.primary)
            )
            .background {
                RoundedRectangle(cornerRadius: 10)
                    .fill((note?.content?.isEmpty ?? true) && !isPending ? Color(hex: "d9d9d9") :
                            Color(hue: displayCategoryHue / 360,
                                  saturation: Theme.Saturation.gradientTop,
                                  brightness: Theme.Brightness.gradientTop)
                    )
            }
            .overlay {
                if (note?.content?.isEmpty ?? true) && !isPending {
                    SkeletonView(RoundedRectangle(cornerRadius: 8))
                        .transition(.opacity)
                }
            }
            // *** END FIX ***
            
            // Duration chip
            HStack(spacing: 4) {
                Image(systemName: "mic.fill")
                    .font(.system(size: 10))
                Text(duration == 0 ? "0:00" : formatTime(duration))
                    .font(.system(size: 12, weight: .medium))
            }
            .padding(8)
            .padding(.horizontal, 4)
            // *** CRITICAL FIX: Simplify skeleton logic for non-pending notes ***
            .foregroundStyle((note?.content?.isEmpty ?? true) && !isPending ? Color(hex: "d9d9d9") : .black)
            .background {
                RoundedRectangle(cornerRadius: 10)
                    .fill((note?.content?.isEmpty ?? true) && !isPending ? Color(hex: "d9d9d9") : Color(UIColor.systemGray5))
            }
            .overlay {
                if (note?.content?.isEmpty ?? true) && !isPending {
                    SkeletonView(RoundedRectangle(cornerRadius: 8))
                        .transition(.opacity)
                }
            }
            // *** END FIX ***
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .animation(.easeInOut(duration: 0.3), value: (note?.content?.isEmpty ?? true) && !isPending)
    }
    
    private func abortAllProcessing() {
        print("🚫 [ABORT] Aborting all processing for note deletion")
        
        // Stop any ongoing streaming
        if transcriptionManager.isStreaming {
            transcriptionManager.isStreaming = false
            transcriptionManager.streamingText = ""
            print("   ✅ Stopped streaming")
        }
        
        // Clean up audio player
        audioPlayer?.stop()
        playbackTimer?.invalidate()
        
        // Only deactivate if we were actually playing
        if isPlaying {
            deactivateAudioSession()
        }
        
        // Reset state
        isPlaying = false
        currentTime = 0
        audioPlayer = nil // Clear the player reference
        
        print("   ✅ Cleaned up audio player")
        
        // Abort transcription manager if available
        transcriptionManager.abortProcessing()
        print("   ✅ Aborted transcription manager")
    }
    
    private func exportNote(as format: String) {
        guard let note = note else { return }

        switch format {
        case "Testo":
            let body = stripMarkdownAndMarkers(from: note.content ?? "")
            let fileName = "Punty \(note.title ?? "Nota")"
            let exportString = "\(note.title ?? "Senza titolo")\n\n\(body)"
            let tempURL = makeTempFileURL(title: fileName, ext: "txt")

            do {
                try exportString.write(to: tempURL, atomically: true, encoding: .utf8)
                let av = UIActivityViewController(activityItems: [tempURL], applicationActivities: nil)
                if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                   let root = scene.windows.first?.rootViewController {
                    root.present(av, animated: true)
                }
            } catch {
                print("Errore export testo:", error)
            }
            
        case "PDF":
            let body = stripMarkers(from: note.content ?? "")
            let fileName = "Punty \(note.title ?? "Nota")"
            let tempURL = makeTempFileURL(title: fileName, ext: "pdf")

            exportNoteToPDF(title: note.title ?? "Senza titolo", body: body, url: tempURL)
            presentShareSheet(with: tempURL)
            
        case "Audio":
            guard let urlString = note.audioFileURL, let sourceURL = URL(string: urlString) else {
                print("No audio file available for export")
                return
            }
            let fileName = "Punty \(note.title ?? "Audio")"
            let tempM4AURL = makeTempFileURL(title: fileName, ext: sourceURL.pathExtension)
            do {
                try FileManager.default.copyItem(at: sourceURL, to: tempM4AURL)
                presentFileSaver(with: tempM4AURL)
            } catch {
                print("Failed to export audio: \(error.localizedDescription)")
            }

        default:
            print("Formato \(format) non ancora implementato")
        }
    }
    
    private func assignCategoryToNote(name: String, hue: Double) {
        guard let note = note else { return }

        // Try fetch existing category in parent context
        let fetch: NSFetchRequest<Category> = Category.fetchRequest()
        fetch.predicate = NSPredicate(format: "name == %@", name)

        do {
            let results = try viewContext.fetch(fetch)
            let category: Category
            if let existing = results.first {
                category = existing
            } else {
                category = Category(context: viewContext)
                category.name = name
                category.hue = hue
            }

            note.category = category
            note.updatedAt = Date()

            try viewContext.save()
            print("✅ Updated note category to \(name)")
        } catch {
            print("❌ Failed to update category: \(error)")
        }
    }

    private func stripMarkdownAndMarkers(from text: String) -> String {
        var result = text

        // 1) Keep the inner content of marker blocks:
        // [[a1]]...[[/a1]]  ->  ...   (preserve group 2)
        if let regex = try? NSRegularExpression(
            pattern: #"\[\[a(\d+)\]\](.*?)\[\[/a\1\]\]"#,
            options: [.dotMatchesLineSeparators]
        ) {
            let range = NSRange(result.startIndex..., in: result)
            result = regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: "$2")
        }

        // 2) Strip common Markdown while keeping readable text
        let rules: [(String, String, NSRegularExpression.Options)] = [
            // images -> keep alt text
            (#"!\[([^\]]*)\]\([^)]+\)"#, "$1", []),
            // links -> keep label
            (#"\[([^\]]+)\]\([^)]+\)"#, "$1", []),
            // headings
            (#"^ {0,3}#{1,6}\s*"#, "", [.anchorsMatchLines]),
            // blockquotes
            (#"^>\s?"#, "", [.anchorsMatchLines]),
            // unordered/ordered lists
            (#"^\s*[-*+]\s+"#, "", [.anchorsMatchLines]),
            (#"^\s*\d+\.\s+"#, "", [.anchorsMatchLines]),
            // bold/italic/code
            (#"(\*\*|__)(.*?)\1"#, "$2", [.dotMatchesLineSeparators]),
            (#"(\*|_)(.*?)\1"#, "$2", [.dotMatchesLineSeparators]),
            (#"`([^`]*)`"#, "$1", [])
        ]

        for (pattern, template, opts) in rules {
            if let r = try? NSRegularExpression(pattern: pattern, options: opts) {
                let rng = NSRange(result.startIndex..., in: result)
                result = r.stringByReplacingMatches(in: result, options: [], range: rng, withTemplate: template)
            }
        }

        // 3) Tidy up whitespace
        if let br = try? NSRegularExpression(pattern: #"\n\s*\n+"#, options: []) {
            let rng = NSRange(result.startIndex..., in: result)
            // replace multiple blank lines with just two
            result = br.stringByReplacingMatches(in: result, options: [], range: rng, withTemplate: "\n\n")
        }

        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    private func stripMarkers(from text: String) -> String {
        var result = text

        // Trova tutte le occorrenze [[aN]]...[[/aN]] e costruisce l'output pezzo per pezzo
        if let regex = try? NSRegularExpression(
            pattern: #"\[\[a(\d+)\]\](.*?)\[\[/a\1\]\]"#,
            options: [.dotMatchesLineSeparators]
        ) {
            let nsRange = NSRange(result.startIndex..., in: result)
            let matches = regex.matches(in: result, options: [], range: nsRange)

            if matches.isEmpty {
                return result.trimmingCharacters(in: .whitespacesAndNewlines)
            }

            var out = ""
            var lastIndex = result.startIndex

            for match in matches {
                guard let matchRange = Range(match.range, in: result) else { continue }

                // aggiungi ciò che c'è prima del match (se presente)
                let prefix = result[lastIndex..<matchRange.lowerBound]
                out += prefix

                // prendo il contenuto del blocco
                if let contentRange = Range(match.range(at: 2), in: result) {
                    let content = String(result[contentRange])
                    // append content così com'è
                    out += content

                    // se l'ultimo carattere non è whitespace, aggiungo un singolo spazio
                    if let last = content.last, !last.isWhitespace {
                        out += " "
                    }

                    // poi garantisco un paragraph break consistente (2 newlines)
                    out += "\n\n"
                }

                lastIndex = matchRange.upperBound
            }

            // append remainder
            out += result[lastIndex..<result.endIndex]

            // collapse multiple blank lines to max 2
            if let br = try? NSRegularExpression(pattern: #"\n\s*\n+"#) {
                let rng = NSRange(out.startIndex..., in: out)
                out = br.stringByReplacingMatches(in: out, options: [], range: rng, withTemplate: "\n\n")
            }

            return out.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        // fallback
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    
    private func makeTempFileURL(title: String, ext: String) -> URL {
        let invalid = CharacterSet(charactersIn: "/\\?%*|\"<>:")
        var sanitized = title.components(separatedBy: invalid).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        if sanitized.isEmpty { sanitized = "Nota" }
        return FileManager.default.temporaryDirectory.appendingPathComponent("\(sanitized).\(ext)")
    }
    
    private func exportNoteToPDF(title: String, body: String, url: URL) {
        let pageRect = CGRect(x: 0, y: 0, width: 595.2, height: 841.8) // A4
        let pdfMetaData = [
            kCGPDFContextCreator: "Punty",
            kCGPDFContextAuthor: "Punty App",
            kCGPDFContextTitle: title
        ]

        UIGraphicsBeginPDFContextToFile(url.path, pageRect, pdfMetaData)
        UIGraphicsBeginPDFPage()

        let margin: CGFloat = 40
        var textOrigin = CGPoint(x: margin, y: margin)

        // Header: "MADE WITH PUNTY"
        let headerFont = UIFont.boldSystemFont(ofSize: 10)
        let headerAttr: [NSAttributedString.Key: Any] = [
            .font: headerFont,
            .foregroundColor: UIColor.black
        ]
        let headerText = NSAttributedString(string: "MADE WITH PUNTY", attributes: headerAttr)
        let headerRect = CGRect(x: textOrigin.x,
                                y: textOrigin.y,
                                width: pageRect.width - 2*margin,
                                height: .greatestFiniteMagnitude)
        let headerSize = headerText.boundingRect(with: CGSize(width: headerRect.width, height: .greatestFiniteMagnitude),
                                                 options: .usesLineFragmentOrigin,
                                                 context: nil)
        headerText.draw(in: headerRect)
        textOrigin.y += headerSize.height + 4  // spacing below header

        // Title
        let titleFont = UIFont.boldSystemFont(ofSize: 28)
        let attributedTitle = NSAttributedString(
            string: title,
            attributes: [
                .font: titleFont,
                .foregroundColor: UIColor.black
            ]
        )
        let titleRect = CGRect(x: textOrigin.x, y: textOrigin.y,
                               width: pageRect.width - 2*margin,
                               height: .greatestFiniteMagnitude)
        let titleSize = attributedTitle.boundingRect(with: CGSize(width: titleRect.width, height: .greatestFiniteMagnitude),
                                                     options: .usesLineFragmentOrigin, context: nil)
        attributedTitle.draw(in: titleRect)
        textOrigin.y += titleSize.height + 16

        // Body (Markdown → AttributedString) con paginazione TextKit
        if !body.isEmpty {
            // Rimuovi tutti i # prima di processare il markdown
            let cleanedBody = body.replacingOccurrences(of: #"^#{1,6}\s+"#, with: "", options: .regularExpression, range: nil)
            
            // Usa l'opzione che preserva whitespace inline (importante per i line breaks Markdown).
            let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
            var nsAttrBody: NSAttributedString

            if let attrBody = try? AttributedString(markdown: cleanedBody, options: options) {
                // convert to NSAttributedString
                let temp = NSAttributedString(attrBody)

                // Applico uno stile di paragrafo di default (line wrapping, spacing)
                let mutable = NSMutableAttributedString(attributedString: temp)
                let fullRange = NSRange(location: 0, length: mutable.length)

                let paragraphStyle = NSMutableParagraphStyle()
                paragraphStyle.lineBreakMode = .byWordWrapping
                paragraphStyle.lineSpacing = 2
                paragraphStyle.paragraphSpacing = 4
                paragraphStyle.paragraphSpacingBefore = 0

                mutable.addAttribute(.paragraphStyle, value: paragraphStyle, range: fullRange)

                // Se vuoi un font di default per il corpo (opzionale):
                if mutable.attribute(.font, at: 0, effectiveRange: nil) == nil {
                    mutable.addAttribute(.font, value: UIFont.systemFont(ofSize: 14), range: fullRange)
                }

                nsAttrBody = mutable
            } else {
                // fallback: testo semplice
                let paragraphStyle = NSMutableParagraphStyle()
                paragraphStyle.lineBreakMode = .byWordWrapping
                paragraphStyle.lineSpacing = 2
                paragraphStyle.paragraphSpacing = 4

                nsAttrBody = NSAttributedString(string: cleanedBody, attributes: [
                    .font: UIFont.systemFont(ofSize: 14),
                    .paragraphStyle: paragraphStyle
                ])
            }

            // TEXTKIT: NSTextStorage + NSLayoutManager + paginazione
            let textStorage = NSTextStorage(attributedString: nsAttrBody)
            let layoutManager = NSLayoutManager()
            textStorage.addLayoutManager(layoutManager)

            let contentWidth = pageRect.width - 2*margin
            let contentHeight = pageRect.height - textOrigin.y - margin
            let pageSize = CGSize(width: contentWidth, height: contentHeight)

            // Primo text container
            var textContainer = NSTextContainer(size: pageSize)
            textContainer.lineFragmentPadding = 0
            layoutManager.addTextContainer(textContainer)

            var pageIndex = 0
            while true {
                // Range di glyph che sta in questo container
                let glyphRange = layoutManager.glyphRange(for: textContainer)

                // Se non ci sono glyph e non ci sono glyph globali, usciamo
                if glyphRange.length == 0 && layoutManager.numberOfGlyphs == 0 {
                    break
                }

                // Punto di disegno: prima pagina parte da textOrigin.y, le successive dal margin top
                let drawOrigin: CGPoint
                if pageIndex == 0 {
                    drawOrigin = CGPoint(x: margin, y: textOrigin.y)
                } else {
                    drawOrigin = CGPoint(x: margin, y: margin)
                }

                // Disegna i glyph/background per la porzione attuale
                layoutManager.drawBackground(forGlyphRange: glyphRange, at: drawOrigin)
                layoutManager.drawGlyphs(forGlyphRange: glyphRange, at: drawOrigin)

                let drawnMax = NSMaxRange(glyphRange)
                if drawnMax >= layoutManager.numberOfGlyphs {
                    break // finito
                }

                // altrimenti aggiungo nuova pagina e nuovo text container
                UIGraphicsBeginPDFPage()
                pageIndex += 1

                textContainer = NSTextContainer(size: pageSize)
                textContainer.lineFragmentPadding = 0
                layoutManager.addTextContainer(textContainer)
            }
        }

        UIGraphicsEndPDFContext()
    }
    
    private func presentFileSaver(with url: URL) {
        let picker = UIDocumentPickerViewController(forExporting: [url])
        picker.shouldShowFileExtensions = true
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let root = scene.windows.first?.rootViewController {
            root.present(picker, animated: true)
        }
    }

    private func presentShareSheet(with url: URL) {
        let av = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let root = scene.windows.first?.rootViewController {
            root.present(av, animated: true)
        }
    }
    
    private func extractMarkerSegments(_ content: String) -> [MarkerSegment] {
        var segments: [MarkerSegment] = []
        
        do {
            // Pattern to match [[a1]]content[[/a1]]
            let regex = try NSRegularExpression(pattern: #"\[\[a(\d+)\]\](.*?)\[\[/a\d+\]\]"#, options: [.dotMatchesLineSeparators])
            let range = NSRange(content.startIndex..<content.endIndex, in: content)
            let matches = regex.matches(in: content, options: [], range: range)
            
            for match in matches {
                if let markerIdRange = Range(match.range(at: 1), in: content),
                   let textRange = Range(match.range(at: 2), in: content) {
                    let markerId = "a" + String(content[markerIdRange])
                    let text = String(content[textRange])
                    segments.append(MarkerSegment(markerId: markerId, text: text))
                }
            }
            
            return segments
        } catch {
            print("Regex error in extractMarkerSegments:", error)
            // Fallback: return the entire content as a single segment
            return [MarkerSegment(markerId: "unknown", text: content)]
        }
    }
    
    private func isMarkerActive(_ markerId: String) -> Bool {
        guard let markers = note?.markers as? Set<Marker> else { return false }
        
        // Find the last marker (by end time)
        guard let lastMarker = markers.max(by: { $0.end < $1.end }) else { return false }
        
        for marker in markers {
            if marker.id == markerId {
                if marker.id == lastMarker.id {
                    // Last marker: include full end
                    return displayTime >= marker.start &&
                           displayTime <= marker.end &&
                           displayTime > 0
                } else {
                    // Other markers: subtract 1 second from end
                    return displayTime >= marker.start &&
                           displayTime <= (marker.end - 1) &&
                           displayTime > 0
                }
            }
        }
        return false
    }
    
    private func handleScrollStart() {
        wasPlayingBeforeScroll = isPlaying
        if isPlaying {
            // Pause audio but don't update isPlaying state to false
            // so user sees play button as paused but we remember the playing state
            audioPlayer?.pause()
            playbackTimer?.invalidate()
        }
        isScrolling = true
    }

    private func handleScrolling(_ timeAtScrollPosition: TimeInterval) {
        // Update the display time to show the scrubbed time
        displayTime = timeAtScrollPosition
    }

    private func handleScrollEnd(_ finalTime: TimeInterval) {
        isScrolling = false
        
        let snappedTime = abs(finalTime - duration) < 0.5 ? duration : finalTime
        audioPlayer?.currentTime = snappedTime
        currentTime = snappedTime
        displayTime = snappedTime
        
        // Resume playback if it was playing before scrolling
        if wasPlayingBeforeScroll {
            audioPlayer?.play()
            startPlaybackTimer()
        }
    }

    // Audio Player Methods
    private func initializeAudioPlayer() {
        print("🎧 [AUDIO_INIT] initializeAudioPlayer called")
        print("   Note ID: \(note?.id?.uuidString ?? "nil")")
        
        if audioPlayer != nil {
            print("   Cleaning up existing player")
            cleanupAudioPlayer()
        }

        // CRITICAL FIX: Handle both path and URL string formats
        guard let pathOrURL = note?.audioFileURL, !pathOrURL.isEmpty else {
            print("🚫 initializeAudioPlayer(): audioFileURL missing or empty")
            hasAudioData = false
            return
        }
        
        print("   Raw audioFileURL: \(pathOrURL)")
        
        // Try to create URL from the stored value
        let fileURL: URL
        if pathOrURL.hasPrefix("file://") {
            // It's a URL string
            guard let url = URL(string: pathOrURL) else {
                print("🚫 Failed to create URL from string: \(pathOrURL)")
                hasAudioData = false
                return
            }
            fileURL = url
        } else if pathOrURL.hasPrefix("/") {
            // It's a file path
            fileURL = URL(fileURLWithPath: pathOrURL)
        } else {
            print("🚫 Invalid audio file reference format: \(pathOrURL)")
            hasAudioData = false
            return
        }
        
        print("   Resolved file URL: \(fileURL.path)")

        // Verify file exists
        let fileExists = FileManager.default.fileExists(atPath: fileURL.path)
        print("   File exists: \(fileExists)")
        
        if !fileExists {
            print("🚫 Audio file missing at path: \(fileURL.path)")
            
            // Try to find the file in PuntyAudio directory
            if let recovered = tryRecoverAudioFile(for: note) {
                print("✅ Recovered audio file at: \(recovered.path)")
                // Update the note with correct path
                note?.audioFileURL = recovered.path
                try? viewContext.save()
                // Recursive call with corrected path
                initializeAudioPlayer()
                return
            }
            
            hasAudioData = false
            return
        }
        
        // Check file size
        do {
            let attrs = try FileManager.default.attributesOfItem(atPath: fileURL.path)
            let fileSize = attrs[.size] as? Int64 ?? 0
            print("   File size: \(fileSize) bytes")
            
            if fileSize == 0 {
                print("🚫 Audio file is empty")
                hasAudioData = false
                return
            }
        } catch {
            print("⚠️ Could not get file attributes: \(error)")
        }

        do {
            print("   Creating AVAudioPlayer...")
            let player = try AVAudioPlayer(contentsOf: fileURL)
            player.enableRate = true
            player.prepareToPlay()
            player.volume = 1.0
            
            print("   Player created successfully")
            print("   Duration: \(player.duration)s")

            audioPlayerDelegate.onAudioFinished = {
                self.currentTime = self.duration
                self.displayTime = self.duration
                self.isPlaying = false
                self.playbackTimer?.invalidate()
                self.deactivateAudioSession()
            }
            player.delegate = audioPlayerDelegate

            self.audioPlayer = player
            self.duration = player.duration
            self.hasAudioData = true
            self.currentTime = 0

            DispatchQueue.main.async {
                self.isViewReady = true
            }

            print("✅ AVAudioPlayer initialized successfully")
            print("   Duration: \(self.duration)s")
        } catch {
            print("❌ Failed to init AVAudioPlayer: \(error.localizedDescription)")
            if let nsError = error as NSError? {
                print("   Domain: \(nsError.domain)")
                print("   Code: \(nsError.code)")
            }
            hasAudioData = false
        }
    }
    
    private func tryRecoverAudioFile(for note: Note?) -> URL? {
        guard let noteID = note?.id else { return nil }
        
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
            
            // List all files in directory for debugging
            let files = try fm.contentsOfDirectory(atPath: audioDir.path)
            print("   Files in PuntyAudio directory:")
            for file in files {
                print("     - \(file)")
            }
            
        } catch {
            print("   Error recovering audio: \(error)")
        }
        
        return nil
    }
    
    private func configureAudioSessionForPlayback() {
        do {
            // Use .playAndRecord with .mixWithOthers option to avoid interrupting other audio
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            print("✅ Audio session configured for playback")
        } catch {
            print("❌ Failed to configure audio session: \(error.localizedDescription)")
        }
    }
    
    private func deactivateAudioSession() {
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            print("✅ Audio session deactivated")
        } catch {
            print("❌ Failed to deactivate audio session: \(error.localizedDescription)")
        }
    }
    
    private func cleanupAudioPlayer() {
        // Stop playback
        audioPlayer?.stop()
        playbackTimer?.invalidate()
        
        // Only deactivate if we were actually playing
        if isPlaying {
            deactivateAudioSession()
        }
        
        // Reset state
        isPlaying = false
        currentTime = 0
        audioPlayer = nil // Clear the player reference
    }
    
    private func startPlaybackTimer() {
        playbackTimer?.invalidate()
        // Reduce frequency to avoid too many updates
        playbackTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
            guard let player = self.audioPlayer else { return }
            
            if !player.isPlaying {
                self.playbackTimer?.invalidate()
                self.isPlaying = false
                
                if player.duration - player.currentTime < 0.2 {
                    DispatchQueue.main.async {
                        self.currentTime = self.duration
                    }
                }
            } else {
                if player.duration - player.currentTime < 0.2 && player.currentTime > 0 {
                    DispatchQueue.main.async {
                        self.currentTime = self.duration
                    }
                } else {
                    // Remove the animation wrapper here to let the timeline handle it
                    self.currentTime = player.currentTime
                }
            }
        }
        
        if let timer = playbackTimer {
            RunLoop.current.add(timer, forMode: .common)
        }
    }
    
    private func togglePlayback() {
        guard let player = audioPlayer else {
            print("Audio player is not initialized.")
            return
        }
        
        if player.isPlaying {
            player.pause()
            playbackTimer?.invalidate()
            isPlaying = false
            // Don't deactivate session immediately on pause to avoid interrupting other audio
        } else {
            // Configure audio session only when starting playback
            configureAudioSessionForPlayback()
            
            player.rate = playbackSpeed  // Set rate before playing
            player.play()
            startPlaybackTimer()
            isPlaying = true
        }
    }
    
    private func skipBackward() {
        guard let player = audioPlayer else { return }
        
        let newTime = max(0, player.currentTime - 15.0)
        player.currentTime = newTime
        currentTime = newTime
    }
    
    private func skipForward() {
        guard let player = audioPlayer else { return }
        
        let newTime = min(player.duration, player.currentTime + 15.0)
        player.currentTime = newTime
        currentTime = newTime
    }
    
    private func setPlaybackSpeed(_ speed: Float) {
        playbackSpeed = speed
        if let player = audioPlayer {
            // Store current playback state
            let wasPlaying = player.isPlaying
            let currentPosition = player.currentTime
            
            // Enable rate changes
            player.enableRate = true
            
            // Apply the new rate directly to the player
            player.rate = speed
            
            // If the player wasn't playing, we need to start and then pause it
            // This is because setting rate only works on a playing audio player
            if !wasPlaying {
                player.play()
                player.pause()
                player.currentTime = currentPosition // Restore position
            }
        }
    }
    
    private func formatTime(_ time: TimeInterval) -> String {
        let timeToFormat: TimeInterval
        if duration > 0 && duration - time < 0.5 {
            timeToFormat = duration
        } else {
            timeToFormat = time
        }

        let totalSeconds = Int(timeToFormat.rounded())
        
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        
        var parts: [String] = []

        if hours > 0 {
            // E.g., 1h 32m
            parts.append("\(hours)h")
            parts.append("\(minutes)m")
        } else if minutes > 0 {
            // E.g., 12m 29s
            parts.append("\(minutes)m")
            parts.append("\(seconds)s")
        } else {
            // E.g., 30s
            parts.append("\(seconds)s")
        }
        
        // Join the components with a space
        return parts.joined(separator: " ")
    }
    
    // MARK: - Note Management
    private func deleteNote() {
        guard let noteToDelete = note else {
            print("⚠️ No note to delete")
            return
        }
        
        print("🗑️ [DELETE] Starting note deletion process")
        
        // First abort any ongoing processing
        abortAllProcessing()
        
        // Clean up audio player
        cleanupAudioPlayer()
        
        // Delete the note from Core Data
        viewContext.delete(noteToDelete)
        
        // Save the context
        do {
            try viewContext.save()
            print("✅ Note deleted successfully")
            
            // Dismiss the view after successful deletion
            DispatchQueue.main.async {
                dismiss()
            }
        } catch {
            print("❌ Failed to delete note: \(error.localizedDescription)")
            
            // If there's an error, we could show an alert to the user
            // For now, we'll just log it
        }
    }
    
    // MARK: - Helper Functions
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "it_IT")
        formatter.dateFormat = "d "
        
        let dayPart = formatter.string(from: date)
        
        formatter.dateFormat = "MMM"
        let monthPart = formatter.string(from: date).capitalized
        
        formatter.dateFormat = " yyyy — HH:mm"
        let restPart = formatter.string(from: date)
        
        return dayPart + monthPart + restPart
    }
}

// Audio player delegate to handle completion
class AudioPlayerDelegateObject: NSObject, ObservableObject, AVAudioPlayerDelegate {
    var onAudioFinished: (() -> Void)?
    
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        if flag {
            // Execute on main thread to ensure UI updates properly
            DispatchQueue.main.async {
                self.onAudioFinished?()
            }
        }
    }
}

struct StreamingTextView: View {
    @Binding var streamingText: String

    var body: some View {
        VStack(alignment: .leading) {
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    Text(streamingText)
                        .opacity(0.5)
                        .padding(.horizontal, 4)
                        .id("BOTTOM")
                }
                .frame(height: 300)
                .onChange(of: streamingText) {
                    withAnimation(.linear(duration: 0.1)) {
                        proxy.scrollTo("BOTTOM", anchor: .bottom)
                    }
                }
                .mask(
                    VStack(spacing: 0) {
                        LinearGradient(
                            gradient: Gradient(colors: [.clear, .black]),
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 50) // Adjust fade height
                        
                        Rectangle()
                            .fill(.black)
                    }
                )
                .allowsHitTesting(false)
            }
        }
    }
}
