//
//  ContentView.swift
//  Punty
//
//  Created by Lorenzo Cerato on 01/05/25.
//

import SwiftUI
import CoreData
import ConfidentialKit
import UserNotifications
import RevenueCat
import RevenueCatUI

struct ContentView: View {
    @EnvironmentObject private var transcriptionManager: TranscriptionManager
    @EnvironmentObject private var authManager: AuthManager
    @EnvironmentObject private var purchaseManager: PurchaseManager
    @Environment(\.managedObjectContext) private var viewContext
    
    @StateObject private var gptService = GPTService(apiKey: "\(Secrets.$apiKey)")
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var streakManager: StreakManager
    @Environment(\.scenePhase) private var scenePhase

    // Gift presentation state
    @State private var showingGiftStreak: Bool = false
    @State private var giftAmount: Int? = nil
    
    @StateObject private var motion = MotionManager()
    
    // Search and filter states
    @State private var searchText = ""
    @State private var isSearchActive = false
    @FocusState private var isSearchFocused: Bool
    
    @State private var showFomoPopup: Bool = false
    @State private var fomoContent: String = ""
    @State private var hasShownFomoForSession: Bool = false
    @State private var fomoColor: Color = .orange
    
    @State private var categorySelected = false
    
    @State private var showNoMinutesAlert: Bool = false
    @State private var showingPaywall = false
    
    @FetchRequest(
        entity: Note.entity(),
        sortDescriptors: [NSSortDescriptor(keyPath: \Note.createdAt, ascending: false)]
    ) private var allNotes: FetchedResults<Note>
    
    // Computed property for filtered notes
    private var filteredNotes: [Note] {
        // Filtra per ricerca
        let searchResults: [Note]
        if searchText.isEmpty {
            searchResults = Array(allNotes)
        } else {
            let searchTerms = searchText.lowercased().components(separatedBy: .whitespaces)
            searchResults = allNotes.filter { note in
                searchTerms.allSatisfy { term in
                    (note.title?.lowercased().contains(term) ?? false) ||
                    (note.content?.lowercased().contains(term) ?? false) ||
                    formatDateForSearch(note.createdAt).lowercased().contains(term)
                }
            }
        }

        // Separate pending and completed notes from the search results
        let pending = searchResults.filter { $0.isPending == true }
        let completed = searchResults.filter { $0.isPending == false }
        
        // Return pending notes first, then completed notes
        return pending + completed
    }
    
    private var pendingNotes: [Note] {
        return allNotes.filter { $0.isPending == true }
    }
    
    private var completedNotes: [Note] {
        // This is only used for the old logic, we'll keep it for now but the main display will use filteredNotes
        return filteredNotes.filter { $0.isPending == false }
    }
    
    private var calculatedVerticalSpacing: CGFloat {
        let screenWidth = UIScreen.main.bounds.width
        let padding: CGFloat = 60
        let availableWidth = screenWidth - padding
        
        let minItemSize: CGFloat = 150
        let maxItemSize: CGFloat = 170
        let minSpacing: CGFloat = 20
        let maxSpacing: CGFloat = 30
        let minColumns = 2
        
        let maxPossibleColumns = Int((availableWidth + minSpacing) / (minItemSize + minSpacing))
        let columns = max(minColumns, maxPossibleColumns)
        
        let totalMinSpacing = CGFloat(columns - 1) * minSpacing
        let maxPossibleItemSize = (availableWidth - totalMinSpacing) / CGFloat(columns)
        let finalItemSize = min(maxItemSize, max(minItemSize, maxPossibleItemSize))
        
        let totalItemWidth = CGFloat(columns) * finalItemSize
        let remainingWidth = availableWidth - totalItemWidth
        let finalSpacing = min(maxSpacing, max(minSpacing, remainingWidth / CGFloat(columns - 1)))
        
        return finalSpacing
    }
    
    private var gridLayout: [GridItem] {
        let screenWidth = UIScreen.main.bounds.width
        let padding: CGFloat = 60
        let availableWidth = screenWidth - padding
        
        let minItemSize: CGFloat = 150
        let maxItemSize: CGFloat = 170
        let minSpacing: CGFloat = 20
        let maxSpacing: CGFloat = 30
        let minColumns = 2
        
        let maxPossibleColumns = Int((availableWidth + minSpacing) / (minItemSize + minSpacing))
        let columns = max(minColumns, maxPossibleColumns)
        
        let totalMinSpacing = CGFloat(columns - 1) * minSpacing
        let maxPossibleItemSize = (availableWidth - totalMinSpacing) / CGFloat(columns)
        let finalItemSize = min(maxItemSize, max(minItemSize, maxPossibleItemSize))
        
        let totalItemWidth = CGFloat(columns) * finalItemSize
        let remainingWidth = availableWidth - totalItemWidth
        let finalSpacing = min(maxSpacing, max(minSpacing, remainingWidth / CGFloat(columns - 1)))
        
        return Array(repeating: GridItem(.fixed(finalItemSize), spacing: finalSpacing), count: columns)
    }
    
    @State private var showingInputSheet = false
    @State private var showingActionSheet = false
    @State private var showingCategorySheet = false
    @State private var showingAccountSheet = false
    
    @State private var selectedCategory: String = "Senza nome"
    @State private var selectedHue: Double = 0.0
    
    @Namespace private var namespace
    private var hasiOS26Bug: Bool {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return v.majorVersion == 26
    }
    
    @State private var generatedNote: Note?
    @State private var isNoteViewActive = false
    @State private var sheetHeight: CGFloat = .zero
    
    // FIXED: Add state to track if API has already been called
    @State private var hasAPIBeenCalled = false
    
    // Computed property to handle the destination view safely
    @ViewBuilder
    private var destinationView: some View {
        if hasiOS26Bug {
            // iOS 26: avoid navigationTransition(.zoom) — fall back to normal navigation
            NoteView(note: generatedNote)
            .environmentObject(transcriptionManager)
            .environmentObject(gptService)
        } else {
            // other OS versions: keep the nice zoom transition
            NoteView(note: generatedNote)
            .navigationTransition(.zoom(sourceID: generatedNote?.id ?? UUID(), in: namespace))
            .environmentObject(transcriptionManager)
            .environmentObject(gptService)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                ScrollView(showsIndicators: false) {
                    //Hero section
                    Hero()
                    
                    // --- START MODIFICATION ---
                    // Combine Pending Notes and Completed Notes into one GridPostIt
                    if filteredNotes.count > 0 {
                        GridPostIt(for: filteredNotes)
                            .animation(.spring(response: 0.35, dampingFraction: 0.8, blendDuration: 0.2), value: filteredNotes.count)
                    } else if isSearchActive && !searchText.isEmpty {
                        NoResults()
                    } else if pendingNotes.isEmpty {
                        //No note view (only if no pending notes either)
                        NoNoteView()
                    }
                    // --- END MODIFICATION ---
                }
                
                if isSearchActive {
                    // Expanded search bar overlay when active
                    ExpandedSearchBar()
                } else {
                    //Background fade
                    if allNotes.count > 0 {
                        Fog()
                    }
                    CTA()
                }
                
                // Hidden NavigationLink for streaming notes (placed outside of LazyVGrid)
                NavigationLink(
                    destination: destinationView,
                    isActive: $isNoteViewActive
                ) {
                    EmptyView()
                }
                .hidden()
            }
            .background(
                Color.uiBackground
                    .ignoresSafeArea()
            )
            .onAppear {
                checkAndPresentPendingGift()
            }
            .onDisappear {
                if isSearchActive {
                    searchText = ""
                    isSearchActive = false
                    isSearchFocused = false
                }
            }
            .onChange(of: transcriptionManager.recentlyCreatedNoteID) { oldValue, newValue in
                // THIS MODIFIER IS NOW ONLY RESPONSIBLE FOR NAVIGATION
                if let newID = newValue {
                    print("✅ Navigation trigger: recentlyCreatedNoteID changed to \(newID).")
                    
                    // This flag prevents disruptive navigation if the user is already in NoteView
                    if transcriptionManager.isCompletingFromNoteView {
                        print("   - Completion was from NoteView, skipping navigation.")
//                        transcriptionManager.isCompletingFromNoteView = false // Reset flag
                    } else {
                        navigateToNewNote()
                    }
                    
                    // Reset the ID so it doesn't fire again on view reappearance
                    transcriptionManager.recentlyCreatedNoteID = nil
                }
            }
            .onChange(of: transcriptionManager.isTranscriptionComplete) { _, isComplete in
                if isComplete {
                    print("✅ API Check Trigger: isTranscriptionComplete changed to true.")
                    checkAndTriggerAPIIfReady()
                }
            }
            .onChange(of: transcriptionManager.isFinalized) { _, isFinal in
                if isFinal {
                    print("✅ API Check Trigger: isFinalized changed to true.")
                    checkAndTriggerAPIIfReady()
                }
            }
            .onChange(of: transcriptionManager.isRecording) { oldValue, newValue in
                if newValue {
                    // recording started
                    // show FOMO only once per recording session when credits <= 120 and > 0
                    if !hasShownFomoForSession {
                        let credits = purchaseManager.creditsLeft
                        if credits > 0 && credits <= 120 {
                            // Set the content text
                            fomoContent = "\(credits) minuti rimanenti!"

                            // Choose color by thresholds:
                            // - blue between 120 and 60 (credits > 60 && credits <= 120)
                            // - orange between 60 and 30 (credits > 30 && credits <= 60)
                            // - red between 30 and 0 (credits <= 30)
                            if credits > 60 {
                                fomoColor = Color.blue
                            } else if credits > 30 {
                                fomoColor = Color.orange
                            } else {
                                fomoColor = Color.red
                            }

                            // Show popup
                            withAnimation {
                                showFomoPopup = true
                            }
                            hasShownFomoForSession = true
                        }
                    }
                } else {
                    // recording stopped: reset session flag so next recording can show again
                    hasShownFomoForSession = false
                }
            }
            .onChange(of: isNoteViewActive) { oldValue, newValue in
                // User returned to ContentView if oldValue == true and newValue == false
                if oldValue == true && newValue == false {
                    checkAndPresentPendingGift()
                }
            }
            .onChange(of: scenePhase) { newPhase in
                if newPhase == .active {
                    // only present if ContentView is currently visible (i.e. not currently displaying the note)
                    if !isNoteViewActive {
                        checkAndPresentPendingGift()
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .puntyNoMinutesLeft)) { _ in
                // Show an alert telling the user they have no minutes left
                showNoMinutesAlert = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .puntyMinutesExceeded)) { _ in
                // Dismiss any open sheets
                showingInputSheet = false
                showingActionSheet = false
                showingCategorySheet = false
                // Optionally update any other UI state
            }
            .onReceive(NotificationCenter.default.publisher(for: .puntyContinueRecording)) { _ in
                // Start the flow to show the ActionView sheet
                // This replaces the old startNewRecordingFlow which reset state,
                // but since we are continuing, we only need to show the sheet.
                // We assume 'transcriptionManager' already holds the restored state.
                showingActionSheet = true
            }
            .alert("Minuti esauriti", isPresented: $showNoMinutesAlert, actions: {
                Button("OK", role: .cancel) {}
                Button("Aggiorna piano") {
                    // Qui potresti aprire l'account sheet o la pagina di upgrade
                    showingAccountSheet = true
                }
            }, message: {
                Text("Hai finito i minuti del tuo piano. Aggiorna il piano per continuare a registrare.")
            })
            .sheet(isPresented: $showingInputSheet) {
                InputView(showingActionSheet: $showingActionSheet)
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
            }
            .sheet(isPresented: $showingActionSheet) {
                ActionView(showingCategorySheet: $showingCategorySheet)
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
            .sheet(isPresented: $showingCategorySheet) {
                CategoryView(
                    selectedCategory: $selectedCategory,
                    selectedHue: $selectedHue
                )
                .presentationDetents([.medium, .large])
                .presentationCornerRadius(42)
                .presentationDragIndicator(.hidden)
                .interactiveDismissDisabled()
            }
            .sheet(isPresented: $showingAccountSheet) {
                AccountView()
                    .presentationDetents([.large])
                    .presentationCornerRadius(42)
                    .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showingPaywall) {
                PaywallView()
                    .presentationCornerRadius(42)
            }
            .sheet(isPresented: $showingGiftStreak, onDismiss: {
                // ensure we clear anything local on dismiss
                giftAmount = nil
            }) {
                GiftStreakView(amount: giftAmount ?? 0) {
                    streakManager.consumePendingGift()
                }
                .presentationDetents([.large])
                .presentationCornerRadius(42)
                .interactiveDismissDisabled()
            }
            .popUpNotification(isPresented: $showFomoPopup,
                               icon: "hourglass",
                               color: fomoColor,
                               content: fomoContent,
                               duration: 3)
        }
    }
    
    private func checkAndPresentPendingGift() {
        // Avoid showing if some other modal is currently presented (optional)
        // If you want to avoid collisions with input sheets, you can add checks like:
         guard !showingInputSheet && !showingActionSheet && !showingCategorySheet && !showingAccountSheet else { return }

        guard let pending = streakManager.pendingGiftAmount else { return }

        // Prevent double-showing
        if showingGiftStreak { return }

        giftAmount = pending
        // present sheet on main queue
        DispatchQueue.main.async {
            showingGiftStreak = true
        }
    }
    
    private func checkAndTriggerAPIIfReady() {
        let transcriptionComplete = transcriptionManager.isTranscriptionComplete
        let metadataComplete = transcriptionManager.isFinalized
        
        print("[API_CHECK] Checking API trigger conditions:")
        print("   - Transcription complete: \(transcriptionComplete)")
        print("   - Metadata complete: \(metadataComplete)")
        print("   - API already called: \(hasAPIBeenCalled)")
        print("   - Current note ID: \(transcriptionManager.currentNoteID?.uuidString ?? "nil")")
        print("   - Transcription data length: \(transcriptionManager.accumulatedTranscript.count) characters")
        
        // Verify the note exists in the database
        if let noteID = transcriptionManager.currentNoteID {
            let fetchRequest: NSFetchRequest<Note> = Note.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "id == %@", noteID as CVarArg)
            
            do {
                let notes = try viewContext.fetch(fetchRequest)
                if let note = notes.first {
                    print("Note exists in database:")
                    print("   - Category: \(note.category?.name ?? "nil")")
                    print("   - Has audio: \(note.audioFileURL?.isEmpty == false)")
                    print("   - Title: \(note.title ?? "nil")")
                    print("   - IsPending: \(note.isPending)")
                    print("   - Transcription length: \(note.transcription?.count ?? 0)")
                } else {
                    print("CRITICAL: Note with ID \(noteID) NOT FOUND in database!")
                }
            } catch {
                print("Database error checking note: \(error.localizedDescription)")
            }
        }
        
        // Only trigger API if BOTH conditions are met AND we haven't called it yet
        if transcriptionComplete && metadataComplete && !hasAPIBeenCalled {
            // Validate we have the data we need
            guard let noteID = transcriptionManager.currentNoteID else {
                print("CRITICAL ERROR: Cannot trigger API - no current note ID!")
                return
            }
            
            // Don't check accumulatedTranscript here - we'll get it from the database
            
            print("✅ All conditions met - triggering API")
            print("Using note ID: \(noteID)")
            
            hasAPIBeenCalled = true
            
            startTranscriptionAPI()
        } else {
            print("Waiting for all conditions to be met")
            
            if !transcriptionComplete {
                print("Still waiting for transcription to complete")
            }
            if !metadataComplete {
                print("Still waiting for user metadata to be completed")
            }
            if hasAPIBeenCalled {
                print("API has already been called for this session")
            }
        }
    }
    
    private func Hero() -> some View {
        HStack(alignment: .top) {
            //Title and note count
            VStack(alignment: .leading, spacing: 2) {
                if isSearchActive && !searchText.isEmpty {
                    // Search results section
                    Text("\(filteredNotes.count) risultat\(filteredNotes.count == 1 ? "o" : "i")")
                        .font(.system(size: 17))
                        .fontWeight(.semibold)
                        .opacity(0.3)
                } else {
                    Text("\(allNotes.count) Totali")
                        .font(.system(size: 17))
                        .fontWeight(.semibold)
                        .opacity(0.3)
                }
                
                Text("I Tuoi Appunti")
                    .font(.largeTitle)
                    .fontWeight(.semibold)
            }
            
            Spacer()
            
            //Account sheet
            Button {
                showingAccountSheet = true
            } label: {
                Image(systemName: "person.fill")
                    .frame(width: 24, height: 24)
                    .background(
                        Circle()
                            .fill(Color(UIColor.systemGray3))
                    )
                    .foregroundStyle(.white)
            }
        }
        .padding(.horizontal, 25)
        .padding(.top, 20)
    }
    
    private func NoResults() -> some View {
        VStack(spacing: 16) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 48))
                .foregroundColor(.secondary.opacity(0.5))
            
            VStack(spacing: 4) {
                Text("Nessun risultato")
                    .font(.headline)
                    .foregroundColor(.primary)
                
                Text("Prova con parole chiave diverse")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.top, 60)
    }
    
    private func NoNoteView() -> some View {
        HStack {
            Spacer()
            VStack {
                Text("Inizia a registrare!")
                    .font(.system(size: 22))
                    .foregroundStyle(.black.opacity(0.5))
                    .fontWeight(.semibold)
                    .multilineTextAlignment(.center)
                    .frame(width: 320)
                
                Image("Arrow")
            }
            Spacer()
        }
        .padding(.horizontal, 30)
        .padding(.vertical, 50)
        .frame(minHeight: UIScreen.main.bounds.height)
        .background {
            backgroundView
        }
        .overlay { NotebookLines() }
    }
    
    // FIXED: Extract complex background to separate computed property
    private var backgroundView: some View {
        ZStack {
            Rectangle()
                .fill(
                    ImagePaint(
                        image: Image("Paper"),
                        sourceRect: CGRect(x: 0, y: 0, width: 1, height: 1),
                        scale: 0.5
                    )
                    .opacity(0.4)
                )
            
            VStack {
                LinearGradient(
                    gradient: Gradient(colors: [
                        Color.uiBackground,
                        Color.uiBackground.opacity(0)
                    ]),
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 50)
                
                Spacer()
            }
        }
    }
    
    private func GridPostIt(for notes: [Note]) -> some View {
        LazyVGrid(columns: gridLayout, spacing: calculatedVerticalSpacing) {
            ForEach(notes, id: \.self) { note in
                NavigationLink {
                    if hasiOS26Bug {
                        NoteView(note: note)
                            .environmentObject(transcriptionManager)
                            .environmentObject(gptService)
                    } else {
                        NoteView(note: note)
                            .navigationTransition(.zoom(sourceID: note.id, in: namespace))
                            .environmentObject(transcriptionManager)
                            .environmentObject(gptService)
                    }
                } label: {
                    postItView(for: note)
                }
            }
        }
        .frame(minHeight: UIScreen.main.bounds.height - 150, alignment: .top)
        .padding(30)
        .background {
            gridBackgroundView
        }
        .clipped()
    }
    
    // Extract PostIt view to separate computed property
    private func postItView(for note: Note) -> some View {
        Group {
            if hasiOS26Bug {
                // iOS 26: do not use matchedTransitionSource (workaround)
                PostIt(hue: note.category?.hue ?? 314, note: note)
                    .rotationEffect(Angle(degrees: motion.roll), anchor: .top)
                    .shadow(
                        color: Color.black.opacity(0.08),
                        radius: 12,
                        x: 0,
                        y: 10
                    )
                    .overlay(alignment: .top) {
                        pinOverlay(for: note)
                    }
            } else {
                // pre-/post-iOS26: normal behavior with matched transition
                PostIt(hue: note.category?.hue ?? 314, note: note)
                    .matchedTransitionSource(id: note.id, in: namespace)
                    .rotationEffect(Angle(degrees: motion.roll), anchor: .top)
                    .shadow(
                        color: Color.black.opacity(0.08),
                        radius: 12,
                        x: 0,
                        y: 10
                    )
                    .overlay(alignment: .top) {
                        pinOverlay(for: note)
                    }
            }
        }
    }
    
    // Extract pin overlay to separate computed property
    private func pinOverlay(for note: Note) -> some View {
        let isWelcomeNote = note.id?.uuidString == "00000000-0000-0000-0000-000000000001"
        let isPendingNote = note.isPending // Use orange for pending
        let displayHue = isWelcomeNote ? 250.0 : (isPendingNote ? 30.0 : (note.category?.hue ?? 314))
        
        return ZStack(alignment: .bottom) {
            Circle()
                .frame(width: 16)
                .shadow(
                    color: Color(
                        hue: displayHue / 360,
                        saturation: Theme.Saturation.primary,
                        brightness: Theme.Brightness.primary
                    ),
                    radius: 4, x: 2, y: 2
                )
                .offset(y: -2)
            
            Image("Pin")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 22)
                .hueRotation(Angle(degrees: displayHue))
        }
        .offset(y: -8)
    }
    
    // Extract grid background to separate computed property
    private var gridBackgroundView: some View {
        ZStack {
            Rectangle()
                .fill(
                    ImagePaint(
                        image: Image("Paper"),
                        sourceRect: CGRect(x: 0, y: 0, width: 1, height: 1),
                        scale: 0.5
                    )
                    .opacity(0.4)
                )
            
            VStack {
                LinearGradient(
                    gradient: Gradient(colors: [
                        Color.uiBackground,
                        Color.uiBackground.opacity(0)
                    ]),
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 50)
                
                Spacer()
            }
            .overlay { NotebookLines() }
        }
    }
    
    private func ExpandedSearchBar() -> some View {
        VStack {
            Spacer()
            
            HStack(spacing: 12) {
                // Expanded search bar
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.white.opacity(0.7))
                        .font(.system(size: 16))
                    
                    TextField("", text: $searchText)
                        .focused($isSearchFocused)
                        .textFieldStyle(PlainTextFieldStyle())
                        .foregroundStyle(.white)
                        .font(.system(size: 16))
                        .onSubmit {
                            isSearchFocused = false
                        }
                    
                    if !searchText.isEmpty {
                        Button(action: { searchText = "" }) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.white.opacity(0.7))
                                .font(.system(size: 16))
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .background {
                    RoundedRectangle(cornerRadius: 30)
                        .fill(.black)
                        .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
                }
                
                // Cancel button
                Button(action: {
                    withAnimation(.spring(duration: 0.4, bounce: 0.3)) {
                        searchText = ""
                        isSearchActive = false
                        isSearchFocused = false
                    }
                }) {
                    Text("Annulla")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.black.opacity(0.3))
                }
            }
            .padding(15)
            .background {
                searchBarBackground
            }
        }
        .transition(
            .asymmetric(
                insertion: .scale(scale: 0.8, anchor: .bottomTrailing)
                    .combined(with: .move(edge: .bottom))
                    .combined(with: .opacity),
                removal: .scale(scale: 0.9, anchor: .bottomTrailing)
                    .combined(with: .move(edge: .bottom))
                    .combined(with: .opacity)
            )
        )
    }
    
    // FIXED: Extract search bar background
    private var searchBarBackground: some View {
        Rectangle()
            .fill(
                LinearGradient(
                    gradient: Gradient(stops: [
                        .init(color: .uiBackground.opacity(0), location: 0.0),
                        .init(color: .uiBackground.opacity(0.8), location: 0.3),
                        .init(color: .uiBackground.opacity(1), location: 1.0)
                    ]),
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(maxWidth: .infinity)
    }
    
    private func Fog() -> some View {
        VStack {
            Spacer()
            LinearGradient(
                gradient: Gradient(colors: [.clear, Color(.systemBackground)]),
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            .frame(height: 150)
            .frame(maxWidth: .infinity)
            .allowsHitTesting(false)
        }
    }
    
    private func CTA() -> some View {
        VStack {
            Spacer()
            HStack(spacing: 16) {
                //CTA
                Button(action: {
                    handleCTACreateButtonTap()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .medium))
                        Text("Crea Nuovo")
                            .font(.system(size: 15, weight: .medium))
                    }
                    .foregroundStyle(.white)
                    .frame(height: 54)
                    .padding(.horizontal, 26)
                    .background {
                        Capsule()
                            .fill(.black)
                            .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
                    }
                }
                
                Spacer()
                
                // Circular search button (now on the right)
                Button(action: {
                    withAnimation(.spring(response: 0.6, dampingFraction: 0.7, blendDuration: 0.3)) {
                        isSearchActive = true
                        isSearchFocused = true
                    }
                }) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.white)
                        .frame(width: 54, height: 54)
                        .background {
                            Circle()
                                .fill(.black)
                                .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
                        }
                }
            }
            .padding(.horizontal, 30)
        }
        .padding(.bottom, 10)
    }
    
    private func handleCTACreateButtonTap() {
        Task {
            await decideCreateOrPaywall()
        }
    }
    
    @MainActor
    private func decideCreateOrPaywall() async {
        // Se è in corso il fetch, aspettiamo un attimo
        if purchaseManager.isLoadingCredits {
            try? await Task.sleep(for: .milliseconds(200))
        } else {
            await purchaseManager.fetchCreditsLeft()
        }

        let credits = purchaseManager.creditsLeft
        print("[CTA] creditsLeft = \(credits) (plan: \(purchaseManager.planName))")

        if credits <= 0 {
            // Mostra prima la popup FOMO (rosso)
            fomoContent = "Hai terminato i minuti!"
            fomoColor = .red
            withAnimation {
                showFomoPopup = true
            }

            // Dopo 2 secondi apri il Paywall
            Task {
                try? await Task.sleep(for: .seconds(2))
                // assicurati di mostrare il paywall sul MainActor (sei già qui)
                showingPaywall = true
            }
        } else {
            // minuti disponibili: procedi con il flusso normale
            startNewRecordingFlow()
        }
    }
    
    private func startNewRecordingFlow() {
        hasShownFomoForSession = false

        // CRITICAL: Reset ALL navigation and API state
        generatedNote = nil
        isNoteViewActive = false
        hasAPIBeenCalled = false // This is the correct and only place to reset this for a new flow.
        categorySelected = false

        // FIXED: Also reset TranscriptionManager state completely
        transcriptionManager.reset()

        showingInputSheet = true
    }
    
    private func NotebookLines() -> some View {
        Canvas { context, size in
            let lineSpacing: CGFloat = 24
            let lineCount = Int(size.height / lineSpacing)

            for i in 0..<lineCount {
                let y = CGFloat(i) * lineSpacing + 10
                let start = CGPoint(x: 5, y: y)
                let end = CGPoint(x: size.width - 5, y: y)

                var path = Path()
                path.move(to: start)
                path.addLine(to: end)

                context.stroke(
                    path,
                    with: .linearGradient(
                        Gradient(stops: [
                            .init(color: .gray.opacity(0), location: 0),
                            .init(color: .gray.opacity(0.3), location: 0.25),
                            .init(color: .gray.opacity(0.3), location: 0.75),
                            .init(color: .gray.opacity(0), location: 1)
                        ]),
                        startPoint: CGPoint(x: 0, y: 0),
                        endPoint: CGPoint(x: size.width, y: 0)
                    ),
                    lineWidth: 0.5
                )
            }
        }
    }
    
    private func createGridColumns(for width: CGFloat) -> [GridItem] {
        let postItSize: CGFloat = min(width / 2, 200) //clamp size
        let availableWidth = width
        let itemsPerRow = Int(availableWidth / (postItSize))
        let actualItemsPerRow = max(1, itemsPerRow)
        
        return Array(repeating: GridItem(.flexible(), spacing: 30), count: actualItemsPerRow)
    }
    
    private var formattedDateTitle: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "d MMM yyyy" //12 giu 2025
        formatter.locale = Locale(identifier: "it_IT") //italiano
        let dateString = formatter.string(from: Date())
        return dateString.replacingOccurrences(of: " ", with: " ").capitalized(with: formatter.locale)
    }
    
    // Helper function to format date for searching
    private func formatDateForSearch(_ date: Date?) -> String {
        guard let date = date else { return "" }
        
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "it_IT")
        
        // Create multiple date formats for comprehensive searching
        var searchableText = ""
        
        // Full date formats
        formatter.dateStyle = .full
        searchableText += formatter.string(from: date) + " "
        
        formatter.dateStyle = .long
        searchableText += formatter.string(from: date) + " "
        
        formatter.dateStyle = .medium
        searchableText += formatter.string(from: date) + " "
        
        formatter.dateStyle = .short
        searchableText += formatter.string(from: date) + " "
        
        // Month and year combinations
        formatter.dateFormat = "MMMM yyyy"
        searchableText += formatter.string(from: date) + " "
        
        formatter.dateFormat = "MMM yyyy"
        searchableText += formatter.string(from: date) + " "
        
        // Individual components
        formatter.dateFormat = "MMMM"
        searchableText += formatter.string(from: date) + " "
        
        formatter.dateFormat = "yyyy"
        searchableText += formatter.string(from: date) + " "
        
        // Day of week
        formatter.dateFormat = "EEEE"
        searchableText += formatter.string(from: date) + " "
        
        return searchableText
    }
    
    //Weekly notification
    func scheduleRecurringNotifications() {
        // Lun-sab alle 8:00 del mattino
        for day in 2...7 { // Lun-Sab
            NotificationManager.shared.scheduleWeeklyNotification(
                title: "Pronto per la lezione?",
                body: "Non dimenticarti di registrare tutto per dopo!",
                weekday: day,
                hour: 8,
                minute: 0
            )
        }
    }
    
    // Navigation Helper
    func navigateToNewNote() {
        // CRITICAL FIX: Reset the previous note reference first
        generatedNote = nil
        isNoteViewActive = false
        
        // Find and set up the note for navigation
        guard let noteID = transcriptionManager.currentNoteID else {
            print("No current note ID available for navigation")
            return
        }
        
        let fetchRequest: NSFetchRequest<Note> = Note.fetchRequest()
        fetchRequest.predicate = NSPredicate(format: "id == %@", noteID as CVarArg)
        
        do {
            let fetchedNotes = try viewContext.fetch(fetchRequest)
            guard let note = fetchedNotes.first else {
                print("Could not find note with ID: \(noteID)")
                return
            }
            
            // ADDITIONAL FIX: Double-check we have the right note
            if note.id == noteID {
                print("Found correct note for navigation: \(noteID)")
                generatedNote = note
                
                // Small delay to ensure state is properly updated
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    self.isNoteViewActive = true
                }
            } else {
                print("Note ID mismatch - expected: \(noteID), found: \(note.id?.uuidString ?? "nil")")
            }
            
        } catch {
            print("Error fetching note for navigation: \(error.localizedDescription)")
        }
    }
    
    //Backend
    private func startTranscriptionAPI() {
        Task {
            // CRITICAL: Fetch the latest note data from Core Data before API call
            guard let noteID = transcriptionManager.currentNoteID else {
                print("API CALL ABORTED: No current note ID")
                return
            }
            
            // Refresh the note data from database
            let fetchRequest: NSFetchRequest<Note> = Note.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "id == %@", noteID as CVarArg)
            
            do {
                let notes = try viewContext.fetch(fetchRequest)
                guard let note = notes.first else {
                    print("API CALL ABORTED: Note with ID \(noteID) not found in database!")
                    return
                }
                
                print("✅ Refreshed note data from database before API call:")
                print("   - Note ID: \(noteID)")
                print("   - Category: \(note.category?.name ?? "nil")")
                print("   - Transcription length: \(note.transcription?.count ?? 0)")
                print("   - Audio path: \(note.audioFileURL ?? "nil")")
                print("   - isPending: \(note.isPending)")
                
                // Verify we have the necessary data
                guard let transcription = note.transcription, !transcription.isEmpty else {
                    print("API CALL ABORTED: No transcription data in note!")
                    return
                }
                
                // CRITICAL: Use the transcription from the database, not from TranscriptionManager
                // This ensures we get the latest merged data
                let finalTranscription = transcription
                
                print("Starting API call with:")
                print("   - Note ID: \(noteID)")
                print("   - Transcription length: \(finalTranscription.count)")
                print("   - Transcription preview: \(String(finalTranscription.prefix(100)))...")
                
                // Verify audio exists if we have a path
                if let audioPath = note.audioFileURL, !audioPath.isEmpty {
                    let audioURL = URL(fileURLWithPath: audioPath)
                    if FileManager.default.fileExists(atPath: audioURL.path) {
                        if let attrs = try? FileManager.default.attributesOfItem(atPath: audioURL.path),
                           let fileSize = attrs[.size] as? Int64 {
                            print("   - Audio file verified: \(audioURL.lastPathComponent) (\(fileSize) bytes)")
                        }
                    } else {
                        print("⚠️ Audio file not found at: \(audioPath)")
                    }
                }
                
            } catch {
                print("API CALL ABORTED: Database error: \(error.localizedDescription)")
                return
            }
            
            do {
                // *** CRITICAL FIX 1: Only reset streaming if we are navigating to a new note ***
                let isAlreadyViewing =  isNoteViewActive && generatedNote?.id == noteID && !transcriptionManager.isCompletingFromNoteView
                
                if !isAlreadyViewing {
                    transcriptionManager.streamingText = ""
                }
                
                // Use the transcription from the database
                let fetchRequest: NSFetchRequest<Note> = Note.fetchRequest()
                fetchRequest.predicate = NSPredicate(format: "id == %@", noteID as CVarArg)
                guard let note = try viewContext.fetch(fetchRequest).first,
                      let finalTranscription = note.transcription else {
                    print("❌ Failed to get transcription from note")
                    return
                }
                
                try await gptService.streamTranscription(
                    transcription: finalTranscription,
                    context: viewContext,
                    noteID: noteID,
                    onFirstContent: {
                        DispatchQueue.main.async {
                            print("First content received from API")
                            // *** CRITICAL FIX 2: Only set isStreaming = true if we are the active note ***
                            if isAlreadyViewing || generatedNote?.id == noteID || transcriptionManager.isCompletingFromNoteView {
                                transcriptionManager.isStreaming = true
                            }
                        }
                    },
                    onUpdate: { partialText in
                        DispatchQueue.main.async {
                            transcriptionManager.streamingText = partialText
                        }
                    }
                )

                // Save to context when streaming is complete
                try viewContext.save()
                print("API call completed successfully")
                
                // End Live Activity when everything is complete
                NotificationManager.shared.endRecordingActivity()
                
                // Reset state variables after streaming completes
                transcriptionManager.isStreaming = false
                // NOTE: Do NOT reset transcriptionManager here. Only reset its transcription content.
                // We keep the currentNoteID set until the user is ready to start a new recording.
                // But the public `reset()` method clears it all, let's keep it for now.
                // For a successful completion, we reset state *except* for the note itself.
                // Resetting streamingText to "" on completion is fine.
                
                transcriptionManager.streamingText = ""
                // *** CRITICAL FIX 3: Do NOT call transcriptionManager.reset() here ***
                // This call clears currentNoteID, isTranscriptionComplete, isFinalized, which should
                // ONLY be cleared when a NEW recording starts. For now, we trust the flow
                // in the manager handles the new note flow. We must, however, clear `hasAPIBeenCalled`
                // to allow future re-runs if necessary (e.g., if API fails and we want to retry).
                hasAPIBeenCalled = false
                
                if transcriptionManager.isCompletingFromNoteView {
                    DispatchQueue.main.async {
                        print("🚀 [API] Resetting isCompletingFromNoteView flag after API completion.")
                        transcriptionManager.isCompletingFromNoteView = false
                    }
                }
            } catch let gptError as GPTError {
                transcriptionManager.isStreaming = false
                NotificationManager.shared.endRecordingActivity()
                if transcriptionManager.isCompletingFromNoteView {
                    DispatchQueue.main.async {
                        print("🚀 [API] Resetting isCompletingFromNoteView flag after API gptError.")
                        transcriptionManager.isCompletingFromNoteView = false
                    }
                }
            } catch {
                transcriptionManager.isStreaming = false
                NotificationManager.shared.endRecordingActivity()
                if transcriptionManager.isCompletingFromNoteView {
                    DispatchQueue.main.async {
                        print("🚀 [API] Resetting isCompletingFromNoteView flag after API general error.")
                        transcriptionManager.isCompletingFromNoteView = false
                    }
                }
            }
        }
    }
}

extension Note {
    static func fetchRequest(for id: UUID) -> NSFetchRequest<Note> {
        let request: NSFetchRequest<Note> = Note.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        return request
    }
}
