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
            return "No OpenAI API key was found. Add OPENAI_API_KEY to a local .env file."
        case .missingPromptTemplate:
            return "The bundled meal-analysis prompt file is missing."
        case .invalidResponse:
            return "OpenAI returned a response that the app could not read."
        case .invalidMealAnalysis:
            return "The AI response could not be converted into meal data."
        case let .apiRequestFailed(statusCode, message):
            return "OpenAI request failed (\(statusCode)): \(message)"
        }
    }
}

struct OpenAIImageUploader: AIImageUploading, AITextAnalyzing, AIMealEditing {
    private let session: URLSession
    private let defaultModel = "gpt-4o"
    private let endpoint = URL(string: "https://api.openai.com/v1/responses")!

    init(session: URLSession = .shared) {
        self.session = session
    }

    func editMeal(_ request: AIMealEditRequest) async throws -> AIMealEditResponse {
        let apiKey = try RuntimeSecretsLoader().openAIAPIKey()
        let promptTemplate = try PromptTemplateLoader().loadMealAnalysisPrompt()

        // Build the conversation history as messages
        var messages: [OpenAIResponsesRequest.Message] = []

        // System context with current meal state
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

        messages.append(OpenAIResponsesRequest.Message(
            role: "user",
            content: [.init(type: "input_text", text: systemContext, imageURL: nil)]
        ))

        // Add chat history
        for chatMessage in request.chatHistory {
            if chatMessage.role == .user {
                messages.append(OpenAIResponsesRequest.Message(
                    role: "user",
                    content: [.init(type: "input_text", text: chatMessage.content, imageURL: nil)]
                ))
            } else {
                // Assistant messages use output_text type
                messages.append(OpenAIResponsesRequest.Message(
                    role: "assistant",
                    content: [.init(type: "output_text", text: chatMessage.content, imageURL: nil)]
                ))
            }
        }

        // Add the new user message
        messages.append(OpenAIResponsesRequest.Message(
            role: "user",
            content: [.init(type: "input_text", text: request.newUserMessage, imageURL: nil)]
        ))

        let payload = OpenAIResponsesRequest(
            model: defaultModel,
            input: messages
        )

        var urlRequest = URLRequest(url: endpoint)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = try JSONEncoder().encode(payload)

        let (data, response) = try await session.data(for: urlRequest)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw AIImageUploadError.invalidResponse
        }

        guard (200 ... 299).contains(httpResponse.statusCode) else {
            throw apiError(from: data, statusCode: httpResponse.statusCode)
        }

        let decodedResponse = try JSONDecoder().decode(OpenAIResponsesAPIResponse.self, from: data)
        guard let responseText = decodedResponse.outputText else {
            throw AIImageUploadError.invalidMealAnalysis
        }

        let analysis = try MealAnalysisParser().parse(text: responseText)

        // Create a user-friendly assistant message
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
        let apiKey = try RuntimeSecretsLoader().openAIAPIKey()
        let promptTemplate = try PromptTemplateLoader().loadMealAnalysisPrompt()

        let textPrompt = """
        \(promptTemplate)

        The user has described their meal as follows (no image provided):
        \(request.mealDescription)

        Based on this description, estimate the nutritional content as accurately as possible.
        """

        let payload = OpenAIResponsesRequest(
            model: resolvedModelName(from: request.modelHint),
            input: [
                OpenAIResponsesRequest.Message(
                    role: "user",
                    content: [
                        .init(type: "input_text", text: textPrompt, imageURL: nil)
                    ]
                )
            ]
        )

        var urlRequest = URLRequest(url: endpoint)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = try JSONEncoder().encode(payload)

        let (data, response) = try await session.data(for: urlRequest)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw AIImageUploadError.invalidResponse
        }

        guard (200 ... 299).contains(httpResponse.statusCode) else {
            throw apiError(from: data, statusCode: httpResponse.statusCode)
        }

        let decodedResponse = try JSONDecoder().decode(OpenAIResponsesAPIResponse.self, from: data)
        guard let responseText = decodedResponse.outputText else {
            throw AIImageUploadError.invalidMealAnalysis
        }

        let analysis = try MealAnalysisParser().parse(text: responseText)

        return AITextAnalysisResponse(
            requestID: decodedResponse.id,
            statusMessage: "OpenAI request completed.",
            modelName: decodedResponse.model,
            createdAt: decodedResponse.createdAt.map(Date.init(timeIntervalSince1970:)) ?? Date(),
            responseText: responseText,
            analysis: analysis
        )
    }

    func upload(_ request: AIImageUploadRequest) async throws -> AIImageUploadResponse {
        let apiKey = try RuntimeSecretsLoader().openAIAPIKey()
        let promptTemplate = try PromptTemplateLoader().loadMealAnalysisPrompt()
        let payload = OpenAIResponsesRequest(
            model: resolvedModelName(from: request.modelHint),
            input: [
                OpenAIResponsesRequest.Message(
                    role: "user",
                    content: [
                        .init(type: "input_text", text: combinedPrompt(promptTemplate: promptTemplate, userPrompt: request.prompt), imageURL: nil),
                        .init(type: "input_image", text: nil, imageURL: dataURL(for: request))
                    ]
                )
            ]
        )

        var urlRequest = URLRequest(url: endpoint)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = try JSONEncoder().encode(payload)

        let (data, response) = try await session.data(for: urlRequest)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw AIImageUploadError.invalidResponse
        }

        guard (200 ... 299).contains(httpResponse.statusCode) else {
            throw apiError(from: data, statusCode: httpResponse.statusCode)
        }

        let decodedResponse = try JSONDecoder().decode(OpenAIResponsesAPIResponse.self, from: data)
        guard let responseText = decodedResponse.outputText else {
            throw AIImageUploadError.invalidMealAnalysis
        }

        let analysis = try MealAnalysisParser().parse(text: responseText)

        return AIImageUploadResponse(
            requestID: decodedResponse.id,
            statusMessage: "OpenAI request completed.",
            modelName: decodedResponse.model,
            endpointSummary: endpoint.host ?? endpoint.absoluteString,
            uploadedByteCount: request.imageData.count,
            createdAt: decodedResponse.createdAt.map(Date.init(timeIntervalSince1970:)) ?? Date(),
            responseText: responseText,
            analysis: analysis
        )
    }

    private func resolvedModelName(from modelHint: String?) -> String {
        guard let modelHint else {
            return defaultModel
        }

        let trimmedValue = modelHint.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedValue.isEmpty ? defaultModel : trimmedValue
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

    private func apiError(from data: Data, statusCode: Int) -> AIImageUploadError {
        if
            let decodedError = try? JSONDecoder().decode(OpenAIErrorEnvelope.self, from: data),
            let message = decodedError.error?.message,
            message.isEmpty == false
        {
            return .apiRequestFailed(statusCode: statusCode, message: message)
        }

        let fallbackMessage = String(data: data, encoding: .utf8) ?? "Unknown API error."
        return .apiRequestFailed(statusCode: statusCode, message: fallbackMessage)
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

private struct RuntimeSecretsLoader {
    func openAIAPIKey() throws -> String {
        if let processValue = sanitizedValue(ProcessInfo.processInfo.environment["OPENAI_API_KEY"]) {
            return processValue
        }

        guard let url = Bundle.main.url(forResource: "RuntimeSecrets", withExtension: "env") else {
            throw AIImageUploadError.missingAPIKey
        }

        let contents = try String(contentsOf: url, encoding: .utf8)
        let lines = contents.components(separatedBy: .newlines)

        for line in lines {
            let trimmedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmedLine.isEmpty == false, trimmedLine.hasPrefix("#") == false else {
                continue
            }

            let components = trimmedLine.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard components.count == 2 else {
                continue
            }

            let key = String(components[0]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard key == "OPENAI_API_KEY" else {
                continue
            }

            if let value = sanitizedValue(String(components[1])) {
                return value
            }
        }

        throw AIImageUploadError.missingAPIKey
    }

    private func sanitizedValue(_ rawValue: String?) -> String? {
        guard var value = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines), value.isEmpty == false else {
            return nil
        }

        if value.hasPrefix("\""), value.hasSuffix("\""), value.count >= 2 {
            value.removeFirst()
            value.removeLast()
        } else if value.hasPrefix("'"), value.hasSuffix("'"), value.count >= 2 {
            value.removeFirst()
            value.removeLast()
        }

        return value.isEmpty ? nil : value
    }
}

private struct OpenAIResponsesRequest: Encodable {
    let model: String
    let input: [Message]

    struct Message: Encodable {
        let role: String
        let content: [Content]
    }

    struct Content: Encodable {
        let type: String
        let text: String?
        let imageURL: String?

        enum CodingKeys: String, CodingKey {
            case type
            case text
            case imageURL = "image_url"
        }

        init(type: String, text: String? = nil, imageURL: String? = nil) {
            self.type = type
            self.text = text
            self.imageURL = imageURL
        }
    }
}

private struct OpenAIResponsesAPIResponse: Decodable {
    let id: String
    let model: String
    let createdAt: TimeInterval?
    let output: [OutputItem]?

    enum CodingKeys: String, CodingKey {
        case id
        case model
        case createdAt = "created_at"
        case output
    }

    var outputText: String? {
        let text = output?
            .flatMap { $0.content ?? [] }
            .filter { $0.type == "output_text" }
            .compactMap(\.text)
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return text?.isEmpty == false ? text : nil
    }

    struct OutputItem: Decodable {
        let content: [OutputContent]?
    }

    struct OutputContent: Decodable {
        let type: String
        let text: String?
    }
}

private struct OpenAIErrorEnvelope: Decodable {
    let error: OpenAIErrorBody?

    struct OpenAIErrorBody: Decodable {
        let message: String?
    }
}
