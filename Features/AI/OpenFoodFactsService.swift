import Foundation

struct OpenFoodFactsProduct: Sendable {
    let barcode: String
    let name: String
    let brands: String?
    let servingSize: String?
    let servingSizeGrams: Double
    let calories: Int
    let proteinGrams: Double
    let carbGrams: Double
    let fatGrams: Double
    let fiberGrams: Double
    let imageUrl: String?
}

actor OpenFoodFactsService {
    static let shared = OpenFoodFactsService()

    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 10
        return URLSession(configuration: config)
    }()

    func fetchProduct(barcode: String) async throws -> OpenFoodFactsProduct {
        let urlString = "https://world.openfoodfacts.org/api/v2/product/\(barcode).json?fields=product_name,brands,serving_size,serving_quantity,nutriments,image_url"
        guard let url = URL(string: urlString) else {
            throw OpenFoodFactsError.invalidBarcode
        }

        var request = URLRequest(url: url)
        request.setValue("EatMe iOS App - contact@example.com", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw OpenFoodFactsError.networkError
        }

        guard httpResponse.statusCode == 200 else {
            throw OpenFoodFactsError.networkError
        }

        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]

        guard let status = json?["status"] as? Int, status == 1,
              let product = json?["product"] as? [String: Any] else {
            throw OpenFoodFactsError.productNotFound
        }

        let nutriments = product["nutriments"] as? [String: Any] ?? [:]

        let name = product["product_name"] as? String ?? "Unknown Product"
        let brands = product["brands"] as? String
        let servingSize = product["serving_size"] as? String

        let calories = nutrimentValue(nutriments, key: "energy-kcal_100g")
        let protein = nutrimentDouble(nutriments, key: "proteins_100g")
        let carbs = nutrimentDouble(nutriments, key: "carbohydrates_100g")
        let fat = nutrimentDouble(nutriments, key: "fat_100g")
        let fiber = nutrimentDouble(nutriments, key: "fiber_100g")

        // Parse serving size in grams from the API or string
        var servingSizeGrams: Double = 100 // default to 100g
        // Try to get serving_quantity from API (grams per serving)
        if let qty = product["serving_quantity"] as? Double, qty > 0 {
            servingSizeGrams = qty
        } else if let qty = product["serving_quantity"] as? Int, qty > 0 {
            servingSizeGrams = Double(qty)
        } else if let sizeStr = servingSize {
            // Parse grams from serving_size string (e.g., "30g", "1 cup (240g)")
            servingSizeGrams = parseGramsFromString(sizeStr) ?? 100
        }

        // Always use per-100g values for consistency
        // The UI will calculate actual nutrition based on weight
        return OpenFoodFactsProduct(
            barcode: barcode,
            name: name.isEmpty ? "Unknown Product" : name,
            brands: brands,
            servingSize: servingSize,
            servingSizeGrams: servingSizeGrams,
            calories: calories,
            proteinGrams: protein,
            carbGrams: carbs,
            fatGrams: fat,
            fiberGrams: fiber,
            imageUrl: product["image_url"] as? String
        )
    }

    private func nutrimentValue(_ nutriments: [String: Any], key: String) -> Int {
        if let val = nutriments[key] as? Double { return Int(val.rounded()) }
        if let val = nutriments[key] as? Int { return val }
        return 0
    }

    private func nutrimentDouble(_ nutriments: [String: Any], key: String) -> Double {
        if let val = nutriments[key] as? Double { return val }
        if let val = nutriments[key] as? Int { return Double(val) }
        return 0
    }

    private func parseGramsFromString(_ str: String) -> Double? {
        // Match patterns like "30g", "30 g", "100 grams", "(240g)", etc.
        let pattern = #"(\d+(?:\.\d+)?)\s*(?:g|grams?)\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return nil
        }
        let range = NSRange(str.startIndex..., in: str)
        guard let match = regex.firstMatch(in: str, options: [], range: range),
              let numRange = Range(match.range(at: 1), in: str) else {
            return nil
        }
        return Double(str[numRange])
    }
}

enum OpenFoodFactsError: LocalizedError {
    case invalidBarcode
    case productNotFound
    case networkError

    var errorDescription: String? {
        switch self {
        case .invalidBarcode: return "Invalid barcode format."
        case .productNotFound: return "Product not found in database. You can log it manually."
        case .networkError: return "Could not reach the food database. Check your connection."
        }
    }
}
