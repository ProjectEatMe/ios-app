import Foundation

struct RememberedMeal: Codable, Identifiable {
    let id: UUID
    var title: String
    var calories: Int
    var proteinGrams: Double
    var carbGrams: Double
    var fatGrams: Double
    var barcode: String?
    var normalizedKey: String
    var lastUsed: Date
    var useCount: Int

    init(title: String, calories: Int, proteinGrams: Double, carbGrams: Double, fatGrams: Double, barcode: String? = nil) {
        self.id = UUID()
        self.title = title
        self.calories = calories
        self.proteinGrams = proteinGrams
        self.carbGrams = carbGrams
        self.fatGrams = fatGrams
        self.barcode = barcode
        self.normalizedKey = Self.normalize(title)
        self.lastUsed = Date()
        self.useCount = 1
    }

    static func normalize(_ title: String) -> String {
        title
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}

@MainActor
final class MealMemoryService: ObservableObject {
    static let shared = MealMemoryService()

    @Published private(set) var memories: [RememberedMeal] = []
    private static let storageKey = "mealMemory.rememberedMeals"

    private init() {
        load()
    }

    // MARK: - Remember

    func remember(title: String, calories: Int, proteinGrams: Double, carbGrams: Double, fatGrams: Double, barcode: String? = nil) {
        let key = RememberedMeal.normalize(title)
        guard !key.isEmpty else { return }

        if let index = memories.firstIndex(where: { matchesKey($0, key: key, barcode: barcode) }) {
            memories[index].title = title
            memories[index].calories = calories
            memories[index].proteinGrams = proteinGrams
            memories[index].carbGrams = carbGrams
            memories[index].fatGrams = fatGrams
            memories[index].lastUsed = Date()
            memories[index].useCount += 1
            if let barcode { memories[index].barcode = barcode }
        } else {
            let meal = RememberedMeal(
                title: title,
                calories: calories,
                proteinGrams: proteinGrams,
                carbGrams: carbGrams,
                fatGrams: fatGrams,
                barcode: barcode
            )
            memories.insert(meal, at: 0)
        }

        save()
    }

    // MARK: - Recall

    func recall(title: String) -> RememberedMeal? {
        let key = RememberedMeal.normalize(title)
        return memories.first { $0.normalizedKey == key }
    }

    func recall(barcode: String) -> RememberedMeal? {
        memories.first { $0.barcode == barcode }
    }

    func search(query: String) -> [RememberedMeal] {
        let normalized = RememberedMeal.normalize(query)
        guard !normalized.isEmpty else { return recentMeals() }

        return memories.filter { meal in
            meal.normalizedKey.contains(normalized) || normalized.contains(meal.normalizedKey)
        }
    }

    func recentMeals(limit: Int = 10) -> [RememberedMeal] {
        Array(memories.sorted { $0.lastUsed > $1.lastUsed }.prefix(limit))
    }

    func forget(id: UUID) {
        memories.removeAll { $0.id == id }
        save()
    }

    // MARK: - Persistence

    private func save() {
        guard let data = try? JSONEncoder().encode(memories) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey),
              let decoded = try? JSONDecoder().decode([RememberedMeal].self, from: data) else { return }
        memories = decoded
    }

    private func matchesKey(_ meal: RememberedMeal, key: String, barcode: String?) -> Bool {
        if let barcode, let mealBarcode = meal.barcode, mealBarcode == barcode {
            return true
        }
        return meal.normalizedKey == key
    }
}
