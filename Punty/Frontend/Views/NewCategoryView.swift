//
//  NewCategoryView.swift
//  Punty
//
//  Created by Lorenzo Cerato on 19/08/25.
//

import Foundation
import SwiftUI
import CoreData

struct NewCategoryView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.managedObjectContext) private var viewContext
    
    let categoryToEdit: Category?
    
    @State private var categoryName: String = ""
    @State private var categoryHue: Double = 210 // Default hue (blue)
    @State private var showingError = false
    @State private var errorMessage = ""
    
    init(categoryToEdit: Category? = nil) {
        self.categoryToEdit = categoryToEdit
    }
    
    var isEditingMode: Bool {
        categoryToEdit != nil
    }
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                //Title
                ZStack(alignment: .center) {
                    HStack {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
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
                        //Title
                        Text(isEditingMode ? "Modifica categoria" : "Editor categoria")
                            .font(.title2)
                            .fontWeight(.semibold)
                        Spacer()
                    }
                }
                .padding()
                
                // Preview of the category pin
                VStack(spacing: 16) {
                    CategoryPin(
                        name: categoryName.isEmpty ? "Categoria" : categoryName,
                        hue: categoryHue
                    )
                    .scaleEffect(1.2)
                }
                .padding(.vertical)
                
                VStack(alignment: .leading, spacing: 20) {
                    // Category name
                    TextField("Nome categoria", text: $categoryName)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 20)
                        .frame(height: 46)
                        .background(Color.gray.opacity(0.2))
                        .cornerRadius(40)
                    
                    // Rainbow color picker
                    VStack(alignment: .leading, spacing: 8) {
                        // Rainbow gradient bar with draggable circle
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                // Rainbow gradient background
                                LinearGradient(
                                    gradient: Gradient(colors: [
                                        Color(hue: 0/360, saturation: 1, brightness: 1),      // Red
                                        Color(hue: 60/360, saturation: 1, brightness: 1),     // Yellow
                                        Color(hue: 120/360, saturation: 1, brightness: 1),    // Green
                                        Color(hue: 180/360, saturation: 1, brightness: 1),    // Cyan
                                        Color(hue: 240/360, saturation: 1, brightness: 1),    // Blue
                                        Color(hue: 300/360, saturation: 1, brightness: 1),    // Magenta
                                        Color(hue: 360/360, saturation: 1, brightness: 1)     // Red again
                                    ]),
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                                .frame(height: 46)
                                .cornerRadius(40)
                                
                                // White circle indicator
                                Circle()
                                    .fill(Color(hue: categoryHue / 360, saturation: 1, brightness: 1))
                                    .stroke(.white, lineWidth: 3)
                                    .frame(width: 38, height: 38)
                                    .offset(x: (categoryHue / 360) * (geometry.size.width - 40))
                                    .gesture(
                                        DragGesture()
                                            .onChanged { value in
                                                let newHue = max(0, min(360, (value.location.x / (geometry.size.width - 40)) * 360))
                                                categoryHue = newHue
                                            }
                                    )
                            }
                        }
                        .frame(height: 50)
                    }
                }
                .padding(.horizontal, 20)
                
                // Save and Delete buttons
                HStack(spacing: 12) {
                    // Delete button (only show in edit mode)
                    if isEditingMode {
                        Button(action: deleteCategory) {
                            HStack(spacing: 4) {
                                Image(systemName: "trash.fill")
                                Text("Elimina")
                            }
                            .foregroundStyle(.white)
                            .frame(height: 54)
                            .padding(.horizontal, 20)
                            .background {
                                Capsule()
                                    .fill(.red)
                                    .shadow(color: .red.opacity(0.1), radius: 12, y: 6)
                            }
                        }
                    }
                    
                    Spacer()
                    
                    // Save/Update button
                    Button(action: saveCategory) {
                        HStack(spacing: 4) {
                            Image(systemName: "pin.fill")
                            Text(isEditingMode ? "Aggiorna" : "Procedi")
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
                    .disabled(categoryName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .opacity(categoryName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.6 : 1.0)
                }
                .padding(.horizontal)
                .padding(.vertical)
            }
            .alert("Errore", isPresented: $showingError) {
                Button("OK") { }
            } message: {
                Text(errorMessage)
            }
            .onAppear {
                // Pre-populate fields when editing
                if let categoryToEdit = categoryToEdit {
                    categoryName = categoryToEdit.name ?? ""
                    categoryHue = categoryToEdit.hue
                }
            }
        }
    }
    
    private func deleteCategory() {
        guard let categoryToEdit = categoryToEdit else {
            errorMessage = "Errore: categoria da eliminare non trovata."
            showingError = true
            return
        }
        
        viewContext.delete(categoryToEdit)
        
        do {
            try viewContext.save()
            print("✅ Category deleted successfully")
            dismiss()
        } catch {
            print("❌ Failed to delete category: \(error.localizedDescription)")
            errorMessage = "Impossibile eliminare la categoria. Riprova."
            showingError = true
        }
    }
    
    private func saveCategory() {
        let trimmedName = categoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Validate input
        guard !trimmedName.isEmpty else {
            errorMessage = "Il nome della categoria non può essere vuoto."
            showingError = true
            return
        }
        
        if isEditingMode {
            // Update existing category
            guard let categoryToEdit = categoryToEdit else {
                errorMessage = "Errore: categoria da modificare non trovata."
                showingError = true
                return
            }
            
            // Check if new name conflicts with existing categories (excluding current one)
            let fetchRequest: NSFetchRequest<Category> = Category.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "name ==[c] %@ AND self != %@", trimmedName, categoryToEdit)
            
            do {
                let existingCategories = try viewContext.fetch(fetchRequest)
                if !existingCategories.isEmpty {
                    errorMessage = "Una categoria con questo nome esiste già."
                    showingError = true
                    return
                }
            } catch {
                print("❌ Error checking for existing categories: \(error.localizedDescription)")
                errorMessage = "Errore durante il controllo delle categorie esistenti."
                showingError = true
                return
            }
            
            // Update the category
            categoryToEdit.name = trimmedName
            categoryToEdit.hue = categoryHue
            
            do {
                try viewContext.save()
                print("✅ Category updated successfully: \(trimmedName) with hue \(categoryHue)")
                dismiss()
            } catch {
                print("❌ Failed to update category: \(error.localizedDescription)")
                errorMessage = "Impossibile aggiornare la categoria. Riprova."
                showingError = true
            }
            
        } else {
            // Create new category (original logic)
            let fetchRequest: NSFetchRequest<Category> = Category.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "name ==[c] %@", trimmedName)
            
            do {
                let existingCategories = try viewContext.fetch(fetchRequest)
                if !existingCategories.isEmpty {
                    errorMessage = "Una categoria con questo nome esiste già."
                    showingError = true
                    return
                }
            } catch {
                print("❌ Error checking for existing categories: \(error.localizedDescription)")
                errorMessage = "Errore durante il controllo delle categorie esistenti."
                showingError = true
                return
            }
            
            // Create new category
            let newCategory = Category(context: viewContext)
            newCategory.name = trimmedName
            newCategory.hue = categoryHue
            
            do {
                try viewContext.save()
                print("✅ Category created successfully: \(trimmedName) with hue \(categoryHue)")
                dismiss()
            } catch {
                print("❌ Failed to save new category: \(error.localizedDescription)")
                errorMessage = "Impossibile salvare la categoria. Riprova."
                showingError = true
            }
        }
    }
}
