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
        case summary
        case items
        case totals
        case confidence
        case assumptions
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
        case portionEstimate = "portion_estimate"
        case calories
        case proteinGrams = "protein_g"
        case carbGrams = "carbs_g"
        case fatGrams = "fat_g"
    }
}

struct MealAnalysisTotals: Decodable, Sendable {
    let calories: Int
    let proteinGrams: Double
    let carbGrams: Double
    let fatGrams: Double

    enum CodingKeys: String, CodingKey {
        case calories
        case proteinGrams = "protein_g"
        case carbGrams = "carbs_g"
        case fatGrams = "fat_g"
    }
}

enum AIImageUploadError: LocalizedError {
    case failedToPrepareImageData
    case missingAPIKey
    case missingPromptTemplate
    case invalidResponse
    case invalidMealAnalysis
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
        case let .apiRequestFailed(statusCode, message):
            return "Kimi request failed (\(statusCode)): \(message)"
        }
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
            maxCompletionTokens: 2048
        )

        let decodedResponse = try await send(payload, using: client)
        guard let responseText = decodedResponse.messageText else {
            throw AIImageUploadError.invalidMealAnalysis
        }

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
            maxCompletionTokens: 2048
        )

        let decodedResponse = try await send(payload, using: client)
        guard let responseText = decodedResponse.messageText else {
            throw AIImageUploadError.invalidMealAnalysis
        }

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
            maxCompletionTokens: 2048
        )

        let decodedResponse = try await send(payload, using: client)
        guard let responseText = decodedResponse.messageText else {
            throw AIImageUploadError.invalidMealAnalysis
        }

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

    private func send(_ request: KimiChatRequest, using client: KimiClient) async throws -> KimiChatResponse {
        do {
            return try await client.send(request)
        } catch KimiClientError.invalidResponse {
            throw AIImageUploadError.invalidResponse
        } catch let KimiClientError.apiRequestFailed(statusCode, message) {
            throw AIImageUploadError.apiRequestFailed(statusCode: statusCode, message: message)
        }
    }
}

private struct MealAnalysisParser {
    private let decoder = JSONDecoder()

    func parse(text: String) throws -> MealAnalysis {
        let sanitizedText = text.trimmingCharacters(in: .whitespacesAndNewlines)

        if let data = sanitizedText.data(using: .utf8), let analysis = try? decoder.decode(MealAnalysis.self, from: data) {
            return analysis
        }

        let strippedCodeFence = stripCodeFence(from: sanitizedText)
        if let data = strippedCodeFence.data(using: .utf8), let analysis = try? decoder.decode(MealAnalysis.self, from: data) {
            return analysis
        }

        if let extractedJSONObject = extractJSONObject(from: strippedCodeFence),
           let data = extractedJSONObject.data(using: .utf8),
           let analysis = try? decoder.decode(MealAnalysis.self, from: data)
        {
            return analysis
        }

        throw AIImageUploadError.invalidMealAnalysis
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
