import Foundation

struct OpenFoodFactsProduct: Sendable {
    let barcode: String
    let name: String
    let brands: String?
    let servingSize: String?
    let calories: Int
    let proteinGrams: Double
    let carbGrams: Double
    let fatGrams: Double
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
        let urlString = "https://world.openfoodfacts.org/api/v2/product/\(barcode).json?fields=product_name,brands,serving_size,nutriments,image_url"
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

        let perServingCalories = nutrimentValue(nutriments, key: "energy-kcal_serving")
        let perServingProtein = nutrimentDouble(nutriments, key: "proteins_serving")
        let perServingCarbs = nutrimentDouble(nutriments, key: "carbohydrates_serving")
        let perServingFat = nutrimentDouble(nutriments, key: "fat_serving")

        let useServing = perServingCalories > 0

        return OpenFoodFactsProduct(
            barcode: barcode,
            name: name.isEmpty ? "Unknown Product" : name,
            brands: brands,
            servingSize: servingSize,
            calories: useServing ? perServingCalories : calories,
            proteinGrams: useServing ? perServingProtein : protein,
            carbGrams: useServing ? perServingCarbs : carbs,
            fatGrams: useServing ? perServingFat : fat,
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
