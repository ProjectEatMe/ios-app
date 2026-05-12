import Foundation

protocol AIImageUploading: Sendable {
    func upload(_ request: AIImageUploadRequest) async throws -> AIImageUploadResponse
}

protocol AITextAnalyzing: Sendable {
    func analyze(_ request: AITextAnalysisRequest) async throws -> AITextAnalysisResponse
}

protocol AIMealEditing: Sendable {
    func editMeal(_ request: AIMealEditRequest) async throws -> AIMealEditResponse
}

struct AIMealEditRequest: Sendable {
    let currentMeal: Meal
    let chatHistory: [ChatMessage]
    let newUserMessage: String
}

struct AIMealEditResponse: Sendable {
    let updatedAnalysis: MealAnalysis
    let assistantMessage: String
}

struct AIImageUploadRequest: Sendable {
    let imageData: Data
    let mimeType: String
    let fileName: String
    let prompt: String?
    let modelHint: String?
}

struct AIImageUploadResponse: Sendable {
    let requestID: String
    let statusMessage: String
    let modelName: String
    let endpointSummary: String
    let uploadedByteCount: Int
    let createdAt: Date
    let responseText: String?
    let analysis: MealAnalysis
}

struct AITextAnalysisRequest: Sendable {
    let mealDescription: String
    let modelHint: String?
}

struct AITextAnalysisResponse: Sendable {
    let requestID: String
    let statusMessage: String
    let modelName: String
    let createdAt: Date
    let responseText: String?
    let analysis: MealAnalysis
}

struct MealAnalysis: Decodable, Sendable {
    let mealTitle: String?
    let summary: String
    let items: [MealAnalysisItem]
    let totals: MealAnalysisTotals
    let confidence: String
    let assumptions: [String]

    enum CodingKeys: String, CodingKey {
        case mealTitle = "meal_title"
        case mealTitleCamel = "mealTitle"
        case title
        case summary
        case items
        case foods
        case mealItems = "meal_items"
        case totals
        case total
        case nutrition
        case totalNutrition = "total_nutrition"
        case confidence
        case assumptions
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedItems = container.decodeFirst([MealAnalysisItem].self, for: [.items, .foods, .mealItems]) ?? []

        mealTitle = container.decodeFlexibleString(for: [.mealTitle, .mealTitleCamel, .title])
        summary = container.decodeFlexibleString(for: [.summary], defaultValue: mealTitle ?? "Meal analysis")
        items = decodedItems
        totals = container.decodeFirst(MealAnalysisTotals.self, for: [.totals, .total, .nutrition, .totalNutrition])
            ?? MealAnalysisTotals(items: decodedItems)
        confidence = container.decodeFlexibleString(for: [.confidence], defaultValue: "medium")
        assumptions = container.decodeFirst([String].self, for: [.assumptions]) ?? []
    }
}

struct MealAnalysisItem: Decodable, Sendable {
    let name: String
    let portionEstimate: String
    let calories: Int
    let proteinGrams: Double
    let carbGrams: Double
    let fatGrams: Double

    enum CodingKeys: String, CodingKey {
        case name
        case food
        case item
        case portionEstimate = "portion_estimate"
        case portionEstimateCamel = "portionEstimate"
        case portion
        case serving
        case calories
        case caloriesKcal = "calories_kcal"
        case kcal
        case proteinGrams = "protein_g"
        case proteinGramsAlt = "protein_grams"
        case proteinGramsCamel = "proteinGrams"
        case protein
        case carbGrams = "carbs_g"
        case carbGramsAlt = "carb_g"
        case carbGramsLong = "carbs_grams"
        case carbGramsCamel = "carbGrams"
        case carbs
        case carbohydrates
        case carbohydratesGrams = "carbohydrates_g"
        case fatGrams = "fat_g"
        case fatGramsAlt = "fat_grams"
        case fatGramsCamel = "fatGrams"
        case fat
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        name = container.decodeFlexibleString(for: [.name, .food, .item], defaultValue: "Unknown item")
        portionEstimate = container.decodeFlexibleString(
            for: [.portionEstimate, .portionEstimateCamel, .portion, .serving],
            defaultValue: "estimated portion"
        )
        calories = container.decodeFlexibleInt(for: [.calories, .caloriesKcal, .kcal], defaultValue: 0)
        proteinGrams = container.decodeFlexibleDouble(
            for: [.proteinGrams, .proteinGramsAlt, .proteinGramsCamel, .protein],
            defaultValue: 0
        )
        carbGrams = container.decodeFlexibleDouble(
            for: [.carbGrams, .carbGramsAlt, .carbGramsLong, .carbGramsCamel, .carbs, .carbohydrates, .carbohydratesGrams],
            defaultValue: 0
        )
        fatGrams = container.decodeFlexibleDouble(
            for: [.fatGrams, .fatGramsAlt, .fatGramsCamel, .fat],
            defaultValue: 0
        )
    }
}

struct MealAnalysisTotals: Decodable, Sendable {
    let calories: Int
    let proteinGrams: Double
    let carbGrams: Double
    let fatGrams: Double

    enum CodingKeys: String, CodingKey {
        case calories
        case caloriesKcal = "calories_kcal"
        case kcal
        case proteinGrams = "protein_g"
        case proteinGramsAlt = "protein_grams"
        case proteinGramsCamel = "proteinGrams"
        case protein
        case carbGrams = "carbs_g"
        case carbGramsAlt = "carb_g"
        case carbGramsLong = "carbs_grams"
        case carbGramsCamel = "carbGrams"
        case carbs
        case carbohydrates
        case carbohydratesGrams = "carbohydrates_g"
        case fatGrams = "fat_g"
        case fatGramsAlt = "fat_grams"
        case fatGramsCamel = "fatGrams"
        case fat
    }

    init(calories: Int, proteinGrams: Double, carbGrams: Double, fatGrams: Double) {
        self.calories = calories
        self.proteinGrams = proteinGrams
        self.carbGrams = carbGrams
        self.fatGrams = fatGrams
    }

    init(items: [MealAnalysisItem]) {
        self.init(
            calories: items.reduce(0) { $0 + $1.calories },
            proteinGrams: items.reduce(0) { $0 + $1.proteinGrams },
            carbGrams: items.reduce(0) { $0 + $1.carbGrams },
            fatGrams: items.reduce(0) { $0 + $1.fatGrams }
        )
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        calories = container.decodeFlexibleInt(for: [.calories, .caloriesKcal, .kcal], defaultValue: 0)
        proteinGrams = container.decodeFlexibleDouble(
            for: [.proteinGrams, .proteinGramsAlt, .proteinGramsCamel, .protein],
            defaultValue: 0
        )
        carbGrams = container.decodeFlexibleDouble(
            for: [.carbGrams, .carbGramsAlt, .carbGramsLong, .carbGramsCamel, .carbs, .carbohydrates, .carbohydratesGrams],
            defaultValue: 0
        )
        fatGrams = container.decodeFlexibleDouble(
            for: [.fatGrams, .fatGramsAlt, .fatGramsCamel, .fat],
            defaultValue: 0
        )
    }
}

enum AIImageUploadError: LocalizedError {
    case failedToPrepareImageData
    case missingAPIKey
    case missingPromptTemplate
    case invalidResponse
    case invalidMealAnalysis(reason: String, responseText: String?)
    case rateLimited(message: String)
    case apiRequestFailed(statusCode: Int, message: String)

    var errorDescription: String? {
        switch self {
        case .failedToPrepareImageData:
            return "The captured image could not be converted into upload data."
        case .missingAPIKey:
            return "No Moonshot API key was found. Add MOONSHOT_API_KEY to a local .env file."
        case .missingPromptTemplate:
            return "The bundled meal-analysis prompt file is missing."
        case .invalidResponse:
            return "Kimi returned a response that the app could not read."
        case .invalidMealAnalysis:
            return "The AI response could not be converted into meal data."
        case .rateLimited:
            return "Kimi is rate limiting requests right now. Please wait a minute and try again."
        case let .apiRequestFailed(statusCode, message):
            return "Kimi request failed (\(statusCode)): \(message)"
        }
    }
}

enum AIAnalysisDebugLogger {
    static func logSuccess(
        source: String,
        requestID: String,
        statusMessage: String,
        modelName: String,
        createdAt: Date,
        analysis: MealAnalysis,
        responseText: String?,
        context: [String: String] = [:]
    ) {
        let contextLines = context
            .sorted { $0.key < $1.key }
            .map { "\($0.key): \($0.value)" }
            .joined(separator: "\n")

        print(
            """
            [Kimi][\(source)] Completed analysis
            requestID: \(requestID)
            status: \(statusMessage)
            model: \(modelName)
            createdAt: \(createdAt)
            mealTitle: \(analysis.mealTitle ?? "<none>")
            totals: kcal=\(analysis.totals.calories), protein=\(analysis.totals.proteinGrams), carbs=\(analysis.totals.carbGrams), fat=\(analysis.totals.fatGrams)
            itemsDetected: \(analysis.items.count)
            \(contextLines.isEmpty ? "context: none" : contextLines)
            responseSnippet: \(responseSnippet(from: responseText) ?? "none")
            """
        )
    }

    static func logFailure(
        source: String,
        error: Error,
        context: [String: String] = [:],
        file: StaticString = #fileID,
        line: UInt = #line
    ) {
        let details = details(for: error)
        let contextLines = context
            .sorted { $0.key < $1.key }
            .map { "\($0.key): \($0.value)" }
            .joined(separator: "\n")

        print(
            """
            [Kimi][\(source)] Failed analysis
            statusCode: \(details.statusCode.map(String.init) ?? "none")
            userMessage: \(error.localizedDescription)
            providerMessage: \(details.providerMessage ?? "none")
            parseReason: \(details.parseReason ?? "none")
            errorType: \(String(describing: type(of: error)))
            file: \(file):\(line)
            \(contextLines.isEmpty ? "context: none" : contextLines)
            responseSnippet: \(details.responseSnippet ?? "none")
            """
        )
    }

    private static func details(for error: Error) -> (
        statusCode: Int?,
        providerMessage: String?,
        parseReason: String?,
        responseSnippet: String?
    ) {
        switch error {
        case let AIImageUploadError.apiRequestFailed(statusCode, message):
            return (statusCode, message, nil, nil)
        case let AIImageUploadError.invalidMealAnalysis(reason, responseText):
            return (nil, nil, reason, responseSnippet(from: responseText))
        case let AIImageUploadError.rateLimited(message):
            return (429, message, nil, nil)
        case let KimiClientError.apiRequestFailed(statusCode, message):
            return (statusCode, message, nil, nil)
        default:
            return (nil, nil, nil, nil)
        }
    }

    private static func responseSnippet(from responseText: String?, maxLength: Int = 2_000) -> String? {
        guard let responseText else {
            return nil
        }

        let trimmedText = responseText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedText.isEmpty == false else {
            return nil
        }

        guard trimmedText.count > maxLength else {
            return trimmedText
        }

        let endIndex = trimmedText.index(trimmedText.startIndex, offsetBy: maxLength)
        return "\(trimmedText[..<endIndex])...[truncated]"
    }
}

struct KimiMealService: AIImageUploading, AITextAnalyzing, AIMealEditing {
    private let session: URLSession
    private let model: String
    private let endpoint: URL

    init(
        session: URLSession = .shared,
        model: String = KimiClientConfig.defaultModel,
        endpoint: URL = KimiClientConfig.defaultEndpoint
    ) {
        self.session = session
        self.model = model
        self.endpoint = endpoint
    }

    func editMeal(_ request: AIMealEditRequest) async throws -> AIMealEditResponse {
        let client = try makeClient()
        let promptTemplate = try PromptTemplateLoader().loadMealAnalysisPrompt()

        let systemContext = """
        \(promptTemplate)

        The user is editing an existing meal. Here is the current state:
        Meal Title: \(request.currentMeal.title)
        Summary: \(request.currentMeal.summary)
        Detected Items: \(request.currentMeal.detectedItems.joined(separator: ", "))
        Current Nutrition:
        - Calories: \(request.currentMeal.totals.calories) kcal
        - Protein: \(request.currentMeal.totals.proteinGrams)g
        - Carbs: \(request.currentMeal.totals.carbGrams)g
        - Fat: \(request.currentMeal.totals.fatGrams)g

        The user will provide corrections or clarifications. Update the nutrition analysis accordingly.
        """

        var messages: [KimiChatMessage] = [
            KimiChatMessage(role: "system", content: .text(systemContext))
        ]

        for chatMessage in request.chatHistory {
            let role = chatMessage.role == .user ? "user" : "assistant"
            messages.append(KimiChatMessage(role: role, content: .text(chatMessage.content)))
        }

        messages.append(KimiChatMessage(
            role: "user",
            content: .text(request.newUserMessage)
        ))

        let payload = KimiChatRequest(
            model: client.config.model,
            messages: messages,
            responseFormat: .jsonObject,
            maxCompletionTokens: 2048,
            thinking: .disabled
        )

        let decodedResponse = try await send(payload, using: client)
        let responseText = try responseText(from: decodedResponse)

        let analysis = try MealAnalysisParser().parse(text: responseText)
        let assistantMessage = buildAssistantMessage(from: analysis, originalMeal: request.currentMeal)

        return AIMealEditResponse(
            updatedAnalysis: analysis,
            assistantMessage: assistantMessage
        )
    }

    private func buildAssistantMessage(from analysis: MealAnalysis, originalMeal: Meal) -> String {
        let calorieDiff = analysis.totals.calories - originalMeal.totals.calories
        let calorieChange: String
        if calorieDiff > 0 {
            calorieChange = "+\(calorieDiff) kcal"
        } else if calorieDiff < 0 {
            calorieChange = "\(calorieDiff) kcal"
        } else {
            calorieChange = "no change"
        }

        let itemsList = analysis.items.map { "\($0.name) (\($0.calories) kcal)" }.joined(separator: ", ")

        return "Updated: \(itemsList). Total: \(analysis.totals.calories) kcal (\(calorieChange))."
    }

    func analyze(_ request: AITextAnalysisRequest) async throws -> AITextAnalysisResponse {
        let client = try makeClient(modelHint: request.modelHint)
        let promptTemplate = try PromptTemplateLoader().loadMealAnalysisPrompt()

        let textPrompt = """
        \(promptTemplate)

        The user has described their meal as follows (no image provided):
        \(request.mealDescription)

        Based on this description, estimate the nutritional content as accurately as possible.
        """

        let payload = KimiChatRequest(
            model: client.config.model,
            messages: [
                KimiChatMessage(
                    role: "user",
                    content: .text(textPrompt)
                )
            ],
            responseFormat: .jsonObject,
            maxCompletionTokens: 2048,
            thinking: .disabled
        )

        let decodedResponse = try await send(payload, using: client)
        let responseText = try responseText(from: decodedResponse)

        let analysis = try MealAnalysisParser().parse(text: responseText)

        return AITextAnalysisResponse(
            requestID: decodedResponse.id,
            statusMessage: "Kimi request completed.",
            modelName: decodedResponse.model,
            createdAt: decodedResponse.created.map(Date.init(timeIntervalSince1970:)) ?? Date(),
            responseText: responseText,
            analysis: analysis
        )
    }

    func upload(_ request: AIImageUploadRequest) async throws -> AIImageUploadResponse {
        let client = try makeClient(modelHint: request.modelHint)
        let promptTemplate = try PromptTemplateLoader().loadMealAnalysisPrompt()
        let payload = KimiChatRequest(
            model: client.config.model,
            messages: [
                KimiChatMessage(
                    role: "user",
                    content: .parts([
                        .imageURL(dataURL(for: request)),
                        .text(combinedPrompt(promptTemplate: promptTemplate, userPrompt: request.prompt))
                    ])
                )
            ],
            responseFormat: .jsonObject,
            maxCompletionTokens: 2048,
            thinking: .disabled
        )

        let decodedResponse = try await send(payload, using: client)
        let responseText = try responseText(from: decodedResponse)

        let analysis = try MealAnalysisParser().parse(text: responseText)

        return AIImageUploadResponse(
            requestID: decodedResponse.id,
            statusMessage: "Kimi request completed.",
            modelName: decodedResponse.model,
            endpointSummary: endpoint.host ?? endpoint.absoluteString,
            uploadedByteCount: request.imageData.count,
            createdAt: decodedResponse.created.map(Date.init(timeIntervalSince1970:)) ?? Date(),
            responseText: responseText,
            analysis: analysis
        )
    }

    private func makeClient(modelHint: String? = nil) throws -> KimiClient {
        do {
            let apiKey = try KimiSecretsLoader().moonshotAPIKey()
            let config = KimiClientConfig(
                apiKey: apiKey,
                model: resolvedModelName(from: modelHint),
                endpoint: endpoint
            )
            return KimiClient(config: config, session: session)
        } catch KimiClientError.missingAPIKey {
            throw AIImageUploadError.missingAPIKey
        }
    }

    private func resolvedModelName(from modelHint: String?) -> String {
        guard let modelHint else {
            return model
        }
        let trimmedValue = modelHint.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedValue.isEmpty ? model : trimmedValue
    }

    private func combinedPrompt(promptTemplate: String, userPrompt: String?) -> String {
        guard let userPrompt else {
            return promptTemplate
        }

        return """
        \(promptTemplate)

        Additional user context:
        \(userPrompt)
        """
    }

    private func dataURL(for request: AIImageUploadRequest) -> String {
        "data:\(request.mimeType);base64,\(request.imageData.base64EncodedString())"
    }

    private func responseText(from response: KimiChatResponse) throws -> String {
        guard let responseText = response.messageText else {
            throw AIImageUploadError.invalidMealAnalysis(
                reason: "Kimi response did not include message content. \(response.diagnosticSummary)",
                responseText: response.rawResponseBody
            )
        }

        return responseText
    }

    private func send(_ request: KimiChatRequest, using client: KimiClient) async throws -> KimiChatResponse {
        do {
            return try await client.send(request)
        } catch KimiClientError.invalidResponse {
            throw AIImageUploadError.invalidResponse
        } catch let KimiClientError.apiRequestFailed(statusCode, message) {
            if statusCode == 429 {
                throw AIImageUploadError.rateLimited(message: message)
            }
            throw AIImageUploadError.apiRequestFailed(statusCode: statusCode, message: message)
        }
    }
}

struct MealAnalysisParser {
    private let decoder = JSONDecoder()

    func parse(text: String) throws -> MealAnalysis {
        let sanitizedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var failures: [String] = []

        if let analysis = decodeAnalysis(from: sanitizedText, label: "full response", failures: &failures) {
            return analysis
        }

        let strippedCodeFence = stripCodeFence(from: sanitizedText)
        if strippedCodeFence != sanitizedText,
           let analysis = decodeAnalysis(from: strippedCodeFence, label: "code-fence-stripped response", failures: &failures)
        {
            return analysis
        }

        if let extractedJSONObject = extractJSONObject(from: strippedCodeFence) {
            if let analysis = decodeAnalysis(from: extractedJSONObject, label: "extracted JSON object", failures: &failures) {
                return analysis
            }
        } else {
            failures.append("extracted JSON object: no JSON object found in response")
        }

        throw AIImageUploadError.invalidMealAnalysis(
            reason: failures.joined(separator: "; "),
            responseText: sanitizedText
        )
    }

    private func decodeAnalysis(from text: String, label: String, failures: inout [String]) -> MealAnalysis? {
        guard text.isEmpty == false else {
            failures.append("\(label): empty response")
            return nil
        }

        guard let data = text.data(using: .utf8) else {
            failures.append("\(label): response was not valid UTF-8")
            return nil
        }

        do {
            let analysis = try decoder.decode(MealAnalysis.self, from: data)
            guard isUsable(analysis) else {
                failures.append("\(label): decoded JSON did not contain meal items or calories")
                return nil
            }
            return analysis
        } catch {
            failures.append("\(label): \(Self.decodingDescription(for: error))")
            return nil
        }
    }

    private func isUsable(_ analysis: MealAnalysis) -> Bool {
        analysis.items.isEmpty == false || analysis.totals.calories > 0
    }

    private func stripCodeFence(from text: String) -> String {
        guard text.hasPrefix("```"), text.hasSuffix("```") else {
            return text
        }

        var lines = text.components(separatedBy: .newlines)
        if lines.isEmpty == false {
            lines.removeFirst()
        }

        if lines.isEmpty == false {
            lines.removeLast()
        }

        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func extractJSONObject(from text: String) -> String? {
        guard let firstBraceIndex = text.firstIndex(of: "{"), let lastBraceIndex = text.lastIndex(of: "}") else {
            return nil
        }

        guard firstBraceIndex <= lastBraceIndex else {
            return nil
        }

        return String(text[firstBraceIndex ... lastBraceIndex])
    }

    private static func decodingDescription(for error: Error) -> String {
        guard let decodingError = error as? DecodingError else {
            return error.localizedDescription
        }

        switch decodingError {
        case let .dataCorrupted(context):
            return contextDescription(prefix: "data corrupted", context: context)
        case let .keyNotFound(key, context):
            return contextDescription(prefix: "missing key '\(key.stringValue)'", context: context)
        case let .typeMismatch(type, context):
            return contextDescription(prefix: "type mismatch for \(type)", context: context)
        case let .valueNotFound(type, context):
            return contextDescription(prefix: "missing value for \(type)", context: context)
        @unknown default:
            return decodingError.localizedDescription
        }
    }

    private static func contextDescription(prefix: String, context: DecodingError.Context) -> String {
        let path = context.codingPath.map(\.stringValue).joined(separator: ".")
        let pathDescription = path.isEmpty ? "" : " at \(path)"
        return "\(prefix)\(pathDescription): \(context.debugDescription)"
    }
}

private extension KeyedDecodingContainer {
    func decodeFirst<Value: Decodable>(_ type: Value.Type, for keys: [Key]) -> Value? {
        for key in keys {
            if let value = try? decode(Value.self, forKey: key) {
                return value
            }
        }
        return nil
    }

    func decodeFlexibleString(for keys: [Key], defaultValue: String? = nil) -> String? {
        for key in keys {
            if let value = try? decode(String.self, forKey: key) {
                let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmedValue.isEmpty == false {
                    return trimmedValue
                }
            }

            if let value = try? decode(Int.self, forKey: key) {
                return String(value)
            }

            if let value = try? decode(Double.self, forKey: key) {
                if value.rounded() == value {
                    return String(Int(value))
                }
                return String(value)
            }
        }

        return defaultValue
    }

    func decodeFlexibleString(for keys: [Key], defaultValue: String) -> String {
        decodeFlexibleString(for: keys, defaultValue: Optional(defaultValue)) ?? defaultValue
    }

    func decodeFlexibleDouble(for keys: [Key], defaultValue: Double) -> Double {
        for key in keys {
            if let value = try? decode(Double.self, forKey: key) {
                return value
            }

            if let value = try? decode(Int.self, forKey: key) {
                return Double(value)
            }

            if let value = try? decode(String.self, forKey: key), let number = parsedNumber(from: value) {
                return number
            }
        }

        return defaultValue
    }

    func decodeFlexibleInt(for keys: [Key], defaultValue: Int) -> Int {
        for key in keys {
            if let value = try? decode(Int.self, forKey: key) {
                return value
            }

            if let value = try? decode(Double.self, forKey: key) {
                return Int(value.rounded())
            }

            if let value = try? decode(String.self, forKey: key), let number = parsedNumber(from: value) {
                return Int(number.rounded())
            }
        }

        return defaultValue
    }

    private func parsedNumber(from string: String) -> Double? {
        let trimmedString = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if let directValue = Double(trimmedString) {
            return directValue
        }

        if let range = trimmedString.range(of: #"[-+]?\d*\.?\d+"#, options: .regularExpression) {
            return Double(trimmedString[range])
        }

        return nil
    }
}

private struct PromptTemplateLoader {
    func loadMealAnalysisPrompt() throws -> String {
        guard let url = Bundle.main.url(forResource: "meal-analysis-prompt", withExtension: "txt") else {
            throw AIImageUploadError.missingPromptTemplate
        }

        let prompt = try String(contentsOf: url, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        guard prompt.isEmpty == false else {
            throw AIImageUploadError.missingPromptTemplate
        }

        return prompt
    }
}
