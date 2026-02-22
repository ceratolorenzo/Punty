import CoreData
import Combine

class CoreDataManager: ObservableObject {
    static let shared = CoreDataManager()

    @Published var isStoreLoaded = false

    // Use lazy var if you prefer lazy initialization; here we initialize in init for clarity.
    let persistentContainer: NSPersistentContainer

    private init(inMemory: Bool = false) {
        // Use the model name that matches your .xcdatamodeld filename (without extension)
        persistentContainer = NSPersistentContainer(name: "Model")

        // Configure the store description(s) to enable lightweight migration
        if let description = persistentContainer.persistentStoreDescriptions.first {
            // Enable automatic lightweight migration
            description.shouldMigrateStoreAutomatically = true
            description.shouldInferMappingModelAutomatically = true

            // Optionally set journal mode or other pragmas by adding options if needed:
            // description.setOption(true as NSNumber, forKey: NSMigratePersistentStoresAutomaticallyOption)
            // description.setOption(true as NSNumber, forKey: NSInferMappingModelAutomaticallyOption)
        }

        if inMemory {
            // For previews or testing, use an in-memory store
            persistentContainer.persistentStoreDescriptions.first?.url = URL(fileURLWithPath: "/dev/null")
        }

        persistentContainer.loadPersistentStores { [weak self] description, error in
            if let error = error as NSError? {
                // Better error message for debugging during development
                fatalError("Unresolved error loading Core Data store: \(error), \(error.userInfo)")
            }

            // Configure viewContext behavior
            let ctx = self?.persistentContainer.viewContext
            ctx?.automaticallyMergesChangesFromParent = true
            ctx?.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy // choose merge policy that fits your app

            DispatchQueue.main.async {
                self?.isStoreLoaded = true
                print("Core Data store loaded successfully: \(description)")
            }
        }
    }

    var context: NSManagedObjectContext {
        return persistentContainer.viewContext
    }

    func saveContext() {
        let context = persistentContainer.viewContext
        if context.hasChanges {
            do {
                try context.save()
            } catch {
                let nsError = error as NSError
                fatalError("Unresolved error saving context: \(nsError), \(nsError.userInfo)")
            }
        }
    }

    static var preview: CoreDataManager = {
        let manager = CoreDataManager(inMemory: true)
        let context = manager.context
        for i in 0..<3 {
            let newNote = Note(context: context)
            newNote.id = UUID()
            newNote.createdAt = Date().addingTimeInterval(Double(i * -3600))
            // set any other preview fields you need, and set isPending if needed:
            newNote.isPending = false
        }
        manager.saveContext()
        manager.isStoreLoaded = true
        return manager
    }()
}

