//
//  CategoryView.swift
//  Punty
//
//  Created by Lorenzo Cerato on 19/08/25.
//

import Foundation
import SwiftUI
import CoreData

struct CategoryView: View {
    @EnvironmentObject private var transcriptionManager: TranscriptionManager
    @Binding var selectedCategory: String
    @Binding var selectedHue: Double
    @Environment(\.dismiss) private var dismiss
    @Environment(\.managedObjectContext) private var viewContext

    // Caller-provided closure. If non-nil, CategoryView will call it and then dismiss
    // instead of running the note-creation flow.
    var onCategorySelected: ((String, Double) -> Void)? = nil

    // NEW: if true the view will present itself as an editor (title shows "Modifica le categorie"
    // and we start in edit mode). Default false keeps legacy behaviour.
    var forceEditorMode: Bool = false

    // NEW: optional category name — if provided, CategoryView will open the edit sheet
    // for the category with this name as soon as it appears (useful for AccountView).
    var initialCategoryToEditName: String? = nil

    // Core Data fetch for categories
    @FetchRequest(
        entity: Category.entity(),
        sortDescriptors: [NSSortDescriptor(keyPath: \Category.name, ascending: true)]
    ) private var categories: FetchedResults<Category>

    @State private var showingNewCategorySheet = false
    @State private var sheetHeight: CGFloat = .zero
    @State private var isEditMode = false
    @State private var selectedCategoryForEdit: Category?

    // Used to force-refresh the grid when exiting edit mode (fixes stale UI of hueRotation).
    @State private var gridRefreshID = UUID()

    // Adaptive grid: as many columns as fit, each min 100 wide
    let columns = [
        GridItem(.adaptive(minimum: 100), spacing: 16)
    ]

    var body: some View {
        VStack {
            ZStack(alignment: .center) {
                HStack {
                    // Modify categories button / Back button
                    Button {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            isEditMode.toggle()
                        }
                    } label: {
                        Image(systemName: isEditMode ? "chevron.left" : "square.and.pencil")
                            .frame(width: 32, height: 32)
                            .background(
                                Circle()
                                    .fill(.gray.opacity(0.1))
                            )
                            .foregroundStyle(.black.opacity(0.5))
                    }
                    Spacer()
                }

                HStack {
                    Spacer()
                    // Title: show "Modifica le categorie" if we're in edit mode OR caller forced editor mode
                    Text((forceEditorMode || isEditMode) ? "Modifica le categorie" : "Scegli la categoria")
                        .font(.title2)
                        .fontWeight(.semibold)
                    Spacer()
                }
            }
            .padding()
            // Ensure that if caller asked for editor mode we open it immediately
            .onAppear {
                if forceEditorMode {
                    // small async ensure to avoid weird animation timing issues
                    DispatchQueue.main.async {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isEditMode = true
                        }
                    }
                }

                // If caller provided an initial category name, try to find it and open the edit sheet.
                if let initialName = initialCategoryToEditName {
                    // queue to next runloop so FetchRequest has a chance to populate
                    DispatchQueue.main.async {
                        if let found = categories.first(where: { $0.name == initialName }) {
                            selectedCategoryForEdit = found
                            showingNewCategorySheet = true
                            // ensure we are in edit mode
                            isEditMode = true
                        } else {
                            // If not found, we quietly do nothing (maybe it's a newly created name).
                            // Optionally you could create the category here, but we keep behaviour minimal.
                            print("CategoryView: initialCategoryToEditName '\(initialName)' not found.")
                        }
                    }
                }
            }
            // When leaving edit mode, force the grid to refresh so pins re-render with updated hue.
            .onChange(of: isEditMode) { newValue in
                if !newValue {
                    // Recreate the id to force LazyVGrid and its children to re-evaluate.
                    gridRefreshID = UUID()
                }
            }

            ScrollView { // keep vertical scroll if content grows
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(categories, id: \.self) { category in
                        if isEditMode {
                            CategoryPinWithEdit(
                                category: category,
                                isEditMode: isEditMode,
                                onEllipsisPressed: { selectedCategory in
                                    selectedCategoryForEdit = selectedCategory
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                        showingNewCategorySheet = true
                                    }
                                }
                            )
                        } else {
                            Button(action: {
                                selectedCategory = category.name ?? "Senza nome"
                                selectedHue = category.hue

                                if let onSelect = onCategorySelected {
                                    // Used by NoteView to update already existing note
                                    onSelect(selectedCategory, selectedHue)
                                    dismiss()
                                } else {
                                    proceedAction()
                                }
                            }) {
                                CategoryPinWithEdit(
                                    category: category,
                                    isEditMode: isEditMode,
                                    onEllipsisPressed: { _ in }
                                )
                            }
                        }
                    }

                    if !isEditMode {
                        Button(action: {
                            showingNewCategorySheet = true
                        }) {
                            CategoryPin(
                                name: "+ Nuova",
                                grayscale: true
                            )
                        }
                    }
                }
                .padding(.horizontal)
                // Force SwiftUI to treat this grid as "new" when gridRefreshID changes
                .id(gridRefreshID)
            }
        }
        .padding(.vertical)
        .sheet(isPresented: $showingNewCategorySheet, onDismiss: {
            selectedCategoryForEdit = nil
            isEditMode = false
        }) {
            NewCategoryView(categoryToEdit: selectedCategoryForEdit)
                .presentationDetents([.large])
                .presentationCornerRadius(42)
                .presentationDragIndicator(.hidden)
        }
    }
    
    private func deleteCategory(_ category: Category) {
        viewContext.delete(category)
        do {
            try viewContext.save()
            print("✅ Category deleted successfully")
        } catch {
            print("❌ Failed to delete category: \(error.localizedDescription)")
        }
    }
    
    private func proceedAction() {
        // This closure is used by NoteView to update an existing note's category.
        // If onCategorySelected is present, the logic is handled by the caller.
        // The calling Button's action has the logic to check this.
        // We only proceed here if onCategorySelected is NIL (i.e., new recording flow from ContentView).
        
        if onCategorySelected != nil {
            // Should not happen if calling button action is correct, but safe check:
            print("⚠️ proceedAction called with onCategorySelected not nil, dismissing.")
            dismiss()
            return
        }
        
        guard let noteID = transcriptionManager.currentNoteID else {
            print("❌ Cannot proceed - missing current note ID. Falling back to InputView flow.")
            
            // Fallback for immediate category selection before recording even starts (InputView flow)
            DispatchQueue.main.async {
                self.transcriptionManager.selectedCategoryName = self.selectedCategory
                self.transcriptionManager.selectedCategoryHue = self.selectedHue
                self.transcriptionManager.isCategorySelected = true
                dismiss() // Dismiss the category sheet
            }
            return
        }
        
        // If here, we are finalizing a NEW note from the *end* of the recording flow.
        print("✅ Finalizing note (\(noteID)) with category: \(selectedCategory)")
        
        transcriptionManager.viewContext = viewContext
        
        Task {
            // 1. Update the note's state. This will publish changes to ContentView.
            await transcriptionManager.completePendingNote(
                noteID: noteID,
                categoryName: selectedCategory,
                categoryHue: selectedHue
            )
            
            await MainActor.run {
                transcriptionManager.isFinalized = true
            }
            
            // 2. Introduce a tiny delay to allow ContentView's .onChange to fire
            //    before the sheet is dismissed. 50ms is imperceptible to the user.
            try? await Task.sleep(for: .milliseconds(50))
            
            // 3. Now, dismiss the sheet.
            await MainActor.run {
                dismiss()
            }
        }
    }
    
    private func createNoteWithCategory() {
        // Check if we're completing a pending note
        if let pendingID = transcriptionManager.pendingNoteID {
            print("Completing pending note: \(pendingID)")
            transcriptionManager.viewContext = viewContext
            
            Task {
                await transcriptionManager.completePendingNote(
                    noteID: pendingID,
                    categoryName: selectedCategory,
                    categoryHue: selectedHue
                )
                
                // Dismiss and let ContentView handle navigation via recentlyCreatedNoteID
                await MainActor.run {
                    dismiss()
                }
            }
            return
        }
        
        let noteID = UUID()
        transcriptionManager.currentNoteID = noteID
        
        let childContext = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        childContext.parent = viewContext
        
        let newNote = Note(context: childContext)
        newNote.id = noteID
        newNote.createdAt = Date()
        newNote.updatedAt = Date()
        newNote.content = ""
        newNote.isPending = false
        
        do {
            let categoryFetchRequest: NSFetchRequest<Category> = Category.fetchRequest()
            categoryFetchRequest.predicate = NSPredicate(format: "name == %@", selectedCategory)
            
            let existingCategories = try viewContext.fetch(categoryFetchRequest)
            let category: Category
            
            if let existingCategory = existingCategories.first {
                let existingCategoryObjectID = existingCategory.objectID
                category = childContext.object(with: existingCategoryObjectID) as! Category
            } else {
                category = Category(context: childContext)
                category.name = selectedCategory
                category.hue = selectedHue
            }
            
            newNote.category = category
            newNote.title = ""
            newNote.transcription = ""
            newNote.audioFileURL = nil
            
            try childContext.save()
            try viewContext.save()
            print("✅ Note created successfully")
            print("   - Note ID: \(noteID)")
            print("   - Category: \(selectedCategory)")
            
            // CRITICAL FIX: Don't set recentlyCreatedNoteID here for non-pending notes
            // Let the existing flow in ContentView handle it
            DispatchQueue.main.async {
                dismiss()  // Just dismiss, don't trigger navigation again
            }
        } catch {
            print("❌ Failed to create note: \(error.localizedDescription)")
            DispatchQueue.main.async {
                dismiss()
            }
        }
    }
}

struct CategoryPin: View {
    var name: String
    var hue: Double = 0
    var grayscale: Bool = false
    
    var body: some View {
        ZStack {
            Image("Pin")
                .resizable()
                .scaledToFill()
                .frame(width: 100, height: 120)
                .hueRotation(Angle(degrees: hue))
                .contrast(1.2)
                .opacity(0.9)
                .grayscale(grayscale ? 1 : 0)
                .shadow(
                    color: grayscale ? .black.opacity(0.5)
                    : Color(hue: hue / 360, saturation: Theme.Saturation.primary, brightness: Theme.Brightness.primary).opacity(0.5),
                    radius: 6, y: 8
                )
            
            Text(name)
                .padding(10)
                .padding(.horizontal, 4)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(
                    grayscale ? .gray
                    : Color(hue: hue / 360, saturation: Theme.Saturation.primary, brightness: Theme.Brightness.primary)
                )
                .background {
                    Capsule()
                        .pillowMaterial()
                }
        }
    }
}

struct CategoryPinWithEdit: View {
    // Make the Category an observed object so changes to its properties (like `hue`)
    // immediately trigger a view refresh.
    @ObservedObject var category: Category
    let isEditMode: Bool
    let onEllipsisPressed: (Category) -> Void

    @State private var trembleAngle: Double = 0
    @State private var isAnimating = false

    // Random values for each pin to make animations unique
    @State private var randomDelay: Double = 0
    @State private var randomIntensity: Double = 0

    var body: some View {
        ZStack {
            CategoryPin(
                name: category.name ?? "Senza nome",
                hue: category.hue
            )
            .rotationEffect(.degrees(trembleAngle))
            .onAppear {
                // Generate random values for this specific pin
                randomDelay = Double.random(in: 0...0.2)
                randomIntensity = Double.random(in: 0.8...1.2)

                if isEditMode {
                    startTrembling()
                }
            }
            .onChange(of: isEditMode) { _, newValue in
                if newValue {
                    startTrembling()
                } else {
                    stopTrembling()
                }
            }

            if isEditMode {
                VStack {
                    HStack {
                        Spacer()
                        Button {
                            onEllipsisPressed(category)
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 26, height: 26)
                                .background(
                                    Circle()
                                        .fill(.black)
                                )
                        }
                        .offset(x: -5, y: 5)
                    }
                    Spacer()
                }
            }
        }
        .frame(width: 100, height: 120)
    }
    
    private func startTrembling() {
        guard !isAnimating else { return }
        isAnimating = true
        
        // Start with random delay to desynchronize animations
        DispatchQueue.main.asyncAfter(deadline: .now() + randomDelay) {
            guard isAnimating else { return }
            
            let baseIntensity = 3.0 * randomIntensity
            let duration = 0.16 + Double.random(in: -0.02...0.02)
            
            let animation = Animation.easeInOut(duration: duration)
                .repeatForever(autoreverses: true)
            
            withAnimation(animation) {
                trembleAngle = baseIntensity
            }
            
            // Add secondary random movement
            DispatchQueue.main.asyncAfter(deadline: .now() + duration / 2) {
                guard isAnimating else { return }
                withAnimation(animation) {
                    trembleAngle = -baseIntensity * Double.random(in: 0.7...1.3)
                }
            }
        }
    }
    
    private func stopTrembling() {
        isAnimating = false
        withAnimation(.easeOut(duration: 0.2)) {
            trembleAngle = 0
        }
    }
}

struct CategoryEditorSheet: View {
    // optional: pass which category name to open directly in edit
    var initialCategoryName: String? = nil

    // Local bindings used only by the sheet — AccountView does not need them.
    @State private var selectedCategory: String = ""
    @State private var selectedHue: Double = 0

    var body: some View {
        CategoryView(
            selectedCategory: $selectedCategory,
            selectedHue: $selectedHue,
            onCategorySelected: { _, _ in
                // intentionally a no-op — CategoryView will call dismiss()
                print("Account category sheet: category tapped (sheet will dismiss).")
            },
            forceEditorMode: true, // open in editor mode for AccountView usage
            initialCategoryToEditName: initialCategoryName
        )
        .onAppear {
            // optional: init local values if you want
            selectedCategory = ""
            selectedHue = 0
        }
    }
}
