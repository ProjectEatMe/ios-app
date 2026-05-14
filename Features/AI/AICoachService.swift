import Foundation

// MARK: - Protocol

protocol AICoaching: Sendable {
    func sendMessage(_ request: CoachMessageRequest) async throws -> CoachMessageResponse
}

// MARK: - Request/Response Models

struct CoachMessageRequest: Sendable {
    let userMessage: String
    let conversationHistory: [ChatMessage]
    let userContext: CoachUserContext
}

struct CoachMessageResponse: Sendable {
    let message: String
    let proposedChange: ProposedChange?
}

struct CoachUserContext: Sendable {
    let displayName: String
    let age: Int
    let gender: String
    let heightFeet: Int
    let heightInches: Int
    let weightLbs: Int
    let goalWeightLbs: Int
    let activityLevel: String
    let goalType: String
    let calorieGoal: Int
    let proteinGoal: Double
    let carbGoal: Double
    let fatGoal: Double
    let fiberGoal: Double
    let todayCalories: Int
    let todayProtein: Double
    let todayCarbs: Double
    let todayFat: Double
    let todayFiber: Double
    let todayMeals: [CoachMealSummary]
}

struct CoachMealSummary: Sendable {
    let title: String
    let calories: Int
    let protein: Double
    let carbs: Double
    let fat: Double
    let fiber: Double
    let time: String
}

// MARK: - Proposed Change

enum ProposedChangeType: String, Codable, Sendable {
    case updateGoals = "update_goals"
    case updateProfile = "update_profile"
}

struct ProposedChange: Sendable, Identifiable {
    let id: UUID
    let type: ProposedChangeType
    let description: String
    let changes: [String: ChangeValue]

    init(id: UUID = UUID(), type: ProposedChangeType, description: String, changes: [String: ChangeValue]) {
        self.id = id
        self.type = type
        self.description = description
        self.changes = changes
    }
}

enum ChangeValue: Sendable, Equatable {
    case int(Int)
    case double(Double)
    case string(String)

    var intValue: Int? {
        if case .int(let v) = self { return v }
        if case .double(let v) = self { return Int(v) }
        return nil
    }

    var doubleValue: Double? {
        if case .double(let v) = self { return v }
        if case .int(let v) = self { return Double(v) }
        return nil
    }

    var stringValue: String? {
        if case .string(let v) = self { return v }
        return nil
    }
}

// MARK: - Supabase Edge Function Implementation

struct SupabaseCoachService: AICoaching {
    private let session: URLSession
    private let model: String
    private let edgeFunctionURL: URL
    private let requestTimeout: TimeInterval
    private let retryPolicy: KimiRetryPolicy
    private let maxEmptyContentAttempts = 2

    init(
        session: URLSession = .shared,
        model: String = KimiClientConfig.defaultModel,
        requestTimeout: TimeInterval = KimiClientConfig.defaultRequestTimeout,
        retryPolicy: KimiRetryPolicy = .default
    ) {
        self.session = session
        self.model = model
        self.requestTimeout = requestTimeout
        self.retryPolicy = retryPolicy
        self.edgeFunctionURL = SupabaseConfig.projectURL
            .appendingPathComponent("functions")
            .appendingPathComponent("v1")
            .appendingPathComponent("moonshot-proxy")
    }

    func sendMessage(_ request: CoachMessageRequest) async throws -> CoachMessageResponse {
        let systemPrompt = try await buildSystemPrompt(context: request.userContext)

        var messages: [KimiChatMessage] = [
            KimiChatMessage(role: "system", content: .text(systemPrompt))
        ]

        for chatMessage in request.conversationHistory {
            let role = chatMessage.role == .user ? "user" : "assistant"
            messages.append(KimiChatMessage(role: role, content: .text(chatMessage.content)))
        }

        messages.append(KimiChatMessage(role: "user", content: .text(request.userMessage)))

        let payload = KimiChatRequest(
            model: model,
            messages: messages,
            responseFormat: .jsonObject,
            maxCompletionTokens: 1600,
            thinking: .disabled
        )

        var lastEmptyResponse: KimiChatResponse?
        for attempt in 1...maxEmptyContentAttempts {
            let decoded = try await sendToEdgeFunction(payload)
            if let responseText = decoded.messageText {
                return parseResponse(responseText)
            }

            lastEmptyResponse = decoded
            guard attempt < maxEmptyContentAttempts else {
                break
            }

            try await Task.sleep(nanoseconds: retryPolicy.delayNanoseconds(forAttempt: attempt))
        }

        throw CoachServiceError.emptyMessageContent(
            diagnostic: lastEmptyResponse?.diagnosticSummary ?? "Coach response did not include visible message content."
        )
    }

    static func prewarmPromptTemplate() async {
        await CoachPromptTemplateStore.shared.prewarm()
    }

    private func buildSystemPrompt(context: CoachUserContext) async throws -> String {
        var template = try await CoachPromptTemplateStore.shared.load()
        template = template.replacingOccurrences(of: "{{USER_NAME}}", with: context.displayName.isEmpty ? "there" : context.displayName)
        template = template.replacingOccurrences(of: "{{USER_AGE}}", with: String(context.age))
        template = template.replacingOccurrences(of: "{{USER_GENDER}}", with: context.gender)
        template = template.replacingOccurrences(of: "{{USER_HEIGHT_FEET}}", with: String(context.heightFeet))
        template = template.replacingOccurrences(of: "{{USER_HEIGHT_INCHES}}", with: String(context.heightInches))
        template = template.replacingOccurrences(of: "{{USER_WEIGHT}}", with: String(context.weightLbs))
        template = template.replacingOccurrences(of: "{{USER_GOAL_WEIGHT}}", with: String(context.goalWeightLbs))
        template = template.replacingOccurrences(of: "{{USER_ACTIVITY_LEVEL}}", with: context.activityLevel)
        template = template.replacingOccurrences(of: "{{USER_GOAL_TYPE}}", with: context.goalType)
        template = template.replacingOccurrences(of: "{{CALORIE_GOAL}}", with: String(context.calorieGoal))
        template = template.replacingOccurrences(of: "{{PROTEIN_GOAL}}", with: String(Int(context.proteinGoal)))
        template = template.replacingOccurrences(of: "{{CARB_GOAL}}", with: String(Int(context.carbGoal)))
        template = template.replacingOccurrences(of: "{{FAT_GOAL}}", with: String(Int(context.fatGoal)))
        template = template.replacingOccurrences(of: "{{FIBER_GOAL}}", with: String(Int(context.fiberGoal)))
        template = template.replacingOccurrences(of: "{{TODAY_CALORIES}}", with: String(context.todayCalories))
        template = template.replacingOccurrences(of: "{{TODAY_PROTEIN}}", with: String(Int(context.todayProtein)))
        template = template.replacingOccurrences(of: "{{TODAY_CARBS}}", with: String(Int(context.todayCarbs)))
        template = template.replacingOccurrences(of: "{{TODAY_FAT}}", with: String(Int(context.todayFat)))
        template = template.replacingOccurrences(of: "{{TODAY_FIBER}}", with: String(Int(context.todayFiber)))

        let mealsSummary: String
        if context.todayMeals.isEmpty {
            mealsSummary = "No meals logged yet today."
        } else {
            mealsSummary = context.todayMeals.map { meal in
                "- \(meal.title) at \(meal.time): \(meal.calories) kcal, \(Int(meal.protein))g protein, \(Int(meal.carbs))g carbs, \(Int(meal.fat))g fat, \(Int(meal.fiber))g fiber"
            }.joined(separator: "\n")
        }
        template = template.replacingOccurrences(of: "{{TODAY_MEALS}}", with: mealsSummary)

        return template
    }

    private func parseResponse(_ text: String) -> CoachMessageResponse {
        if let structuredResponse = parseStructuredResponse(text) {
            return structuredResponse
        }

        let proposedChange = extractProposedChange(from: text)
        let cleanedMessage = removeJSONBlock(from: text)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return CoachMessageResponse(
            message: cleanedMessage.isEmpty ? "I found an update for you to review." : cleanedMessage,
            proposedChange: proposedChange
        )
    }

    private func parseStructuredResponse(_ text: String) -> CoachMessageResponse? {
        guard let jsonString = extractFirstJSONObject(from: text),
              let data = jsonString.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(CoachStructuredResponse.self, from: data) else {
            return nil
        }

        let message = decoded.message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard message.isEmpty == false else {
            return nil
        }

        return CoachMessageResponse(
            message: message,
            proposedChange: decoded.proposedChange?.proposedChange
        )
    }

    private func extractProposedChange(from text: String) -> ProposedChange? {
        guard let jsonStart = text.range(of: "```json"),
              let jsonEnd = text.range(of: "```", range: jsonStart.upperBound..<text.endIndex) else {
            return extractInlineChange(from: text)
        }

        let jsonString = String(text[jsonStart.upperBound..<jsonEnd.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return parseChangeJSON(jsonString)
    }

    private func extractInlineChange(from text: String) -> ProposedChange? {
        guard let actionStart = text.range(of: "{\"action\""),
              let jsonEnd = findMatchingBrace(in: text, from: actionStart.lowerBound) else {
            return nil
        }

        let jsonString = String(text[actionStart.lowerBound...jsonEnd])
        return parseChangeJSON(jsonString)
    }

    private func findMatchingBrace(in text: String, from start: String.Index) -> String.Index? {
        var depth = 0
        var index = start

        while index < text.endIndex {
            let char = text[index]
            if char == "{" {
                depth += 1
            } else if char == "}" {
                depth -= 1
                if depth == 0 {
                    return index
                }
            }
            index = text.index(after: index)
        }

        return nil
    }

    private func extractFirstJSONObject(from text: String) -> String? {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmedText.hasPrefix("```"),
           let firstNewline = trimmedText.firstIndex(of: "\n"),
           let closingFence = trimmedText.range(of: "```", options: .backwards),
           closingFence.lowerBound > firstNewline {
            let fencedBody = trimmedText[firstNewline..<closingFence.lowerBound]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return extractFirstJSONObject(from: fencedBody)
        }

        guard let start = trimmedText.firstIndex(of: "{"),
              let end = findMatchingBrace(in: trimmedText, from: start) else {
            return nil
        }

        return String(trimmedText[start...end])
    }

    private func parseChangeJSON(_ jsonString: String) -> ProposedChange? {
        guard let data = jsonString.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let actionString = json["action"] as? String,
              let changesDict = json["changes"] as? [String: Any] else {
            return nil
        }

        guard let actionType = ProposedChangeType(rawValue: actionString) else {
            return nil
        }

        var changes: [String: ChangeValue] = [:]
        for (key, value) in changesDict {
            if let intValue = value as? Int {
                changes[key] = .int(intValue)
            } else if let doubleValue = value as? Double {
                changes[key] = .double(doubleValue)
            } else if let stringValue = value as? String {
                changes[key] = .string(stringValue)
            }
        }

        let description = json["description"] as? String ?? "Update your settings"

        return ProposedChange(
            type: actionType,
            description: description,
            changes: changes
        )
    }

    private func removeJSONBlock(from text: String) -> String {
        var result = text

        while let jsonStart = result.range(of: "```json"),
              let jsonEnd = result.range(of: "```", range: jsonStart.upperBound..<result.endIndex) {
            result.removeSubrange(jsonStart.lowerBound...jsonEnd.upperBound)
        }

        while let actionStart = result.range(of: "{\"action\""),
              let jsonEnd = findMatchingBrace(in: result, from: actionStart.lowerBound) {
            result.removeSubrange(actionStart.lowerBound...jsonEnd)
        }

        return result
    }

    private func sendToEdgeFunction(_ chatRequest: KimiChatRequest) async throws -> KimiChatResponse {
        guard let accessToken = try? await supabase.auth.session.accessToken else {
            throw CoachServiceError.missingAPIKey
        }

        let requestBody = try JSONEncoder().encode(chatRequest)
        let maxAttempts = max(1, retryPolicy.maxAttempts)

        for attempt in 1...maxAttempts {
            do {
                return try await sendEncodedRequest(body: requestBody, accessToken: accessToken)
            } catch let CoachServiceError.apiError(statusCode, _) where retryPolicy.shouldRetry(statusCode: statusCode, attempt: attempt) {
                try await Task.sleep(nanoseconds: retryPolicy.delayNanoseconds(forAttempt: attempt))
            } catch let error {
                guard let urlError = error as? URLError, retryPolicy.shouldRetry(urlError: urlError, attempt: attempt) else {
                    throw error
                }
                try await Task.sleep(nanoseconds: retryPolicy.delayNanoseconds(forAttempt: attempt))
            }
        }

        return try await sendEncodedRequest(body: requestBody, accessToken: accessToken)
    }

    private func sendEncodedRequest(body: Data, accessToken: String) async throws -> KimiChatResponse {
        var urlRequest = URLRequest(url: edgeFunctionURL)
        urlRequest.httpMethod = "POST"
        urlRequest.timeoutInterval = requestTimeout
        urlRequest.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        urlRequest.setValue(SupabaseConfig.anonKey, forHTTPHeaderField: "apikey")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = body

        let (data, response) = try await session.data(for: urlRequest)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw CoachServiceError.invalidResponse
        }

        guard (200 ... 299).contains(httpResponse.statusCode) else {
            let errorMessage = parseErrorMessage(from: data) ?? "Unknown error"
            throw CoachServiceError.apiError(statusCode: httpResponse.statusCode, message: errorMessage)
        }

        let rawResponseBody = String(data: data, encoding: .utf8)
        return try JSONDecoder()
            .decode(KimiChatResponse.self, from: data)
            .withRawResponseBody(rawResponseBody)
    }

    private func parseErrorMessage(from data: Data) -> String? {
        struct ErrorEnvelope: Decodable {
            let error: String?
        }

        if let envelope = try? JSONDecoder().decode(ErrorEnvelope.self, from: data) {
            return envelope.error
        }

        return String(data: data, encoding: .utf8)
    }
}

private actor CoachPromptTemplateStore {
    static let shared = CoachPromptTemplateStore()

    private var cachedTemplate: String?

    func load() throws -> String {
        if let cachedTemplate {
            return cachedTemplate
        }

        guard let url = Bundle.main.url(forResource: "coach-system-prompt", withExtension: "txt") else {
            throw CoachServiceError.missingPromptTemplate
        }

        let template = try String(contentsOf: url, encoding: .utf8)
        cachedTemplate = template
        return template
    }

    func prewarm() {
        _ = try? load()
    }
}

private struct CoachStructuredResponse: Decodable {
    let message: String
    let proposedChange: CoachStructuredChange?

    enum CodingKeys: String, CodingKey {
        case message
        case proposedChange
        case change
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        message = try container.decodeIfPresent(String.self, forKey: .message) ?? ""
        proposedChange = try container.decodeIfPresent(CoachStructuredChange.self, forKey: .proposedChange)
            ?? container.decodeIfPresent(CoachStructuredChange.self, forKey: .change)
    }
}

private struct CoachStructuredChange: Decodable {
    let action: String
    let description: String
    let changes: [String: StructuredChangeValue]

    enum CodingKeys: String, CodingKey {
        case action
        case type
        case description
        case changes
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        action = try container.decodeIfPresent(String.self, forKey: .action)
            ?? container.decodeIfPresent(String.self, forKey: .type)
            ?? ""
        description = try container.decodeIfPresent(String.self, forKey: .description) ?? "Update your settings"
        changes = try container.decodeIfPresent([String: StructuredChangeValue].self, forKey: .changes) ?? [:]
    }

    var proposedChange: ProposedChange? {
        guard let type = ProposedChangeType(rawValue: action), changes.isEmpty == false else {
            return nil
        }

        return ProposedChange(
            type: type,
            description: description,
            changes: changes.mapValues(\.changeValue)
        )
    }
}

private struct StructuredChangeValue: Decodable {
    let changeValue: ChangeValue

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        if let intValue = try? container.decode(Int.self) {
            changeValue = .int(intValue)
        } else if let doubleValue = try? container.decode(Double.self) {
            changeValue = .double(doubleValue)
        } else if let stringValue = try? container.decode(String.self) {
            changeValue = .string(stringValue)
        } else {
            throw DecodingError.typeMismatch(
                StructuredChangeValue.self,
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "Unsupported coach change value."
                )
            )
        }
    }
}

// MARK: - Error Types

enum CoachServiceError: LocalizedError {
    case missingAPIKey
    case missingPromptTemplate
    case invalidResponse
    case emptyMessageContent(diagnostic: String)
    case apiError(statusCode: Int, message: String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "No Moonshot API key found."
        case .missingPromptTemplate:
            return "Coach system prompt template not found."
        case .invalidResponse:
            return "Coach response was unreadable. Please try again."
        case .emptyMessageContent:
            return "Coach returned an empty answer. Please try again."
        case .apiError(let statusCode, let message):
            return "AI error (\(statusCode)): \(message)"
        }
    }

    var diagnosticSummary: String? {
        if case .emptyMessageContent(let diagnostic) = self {
            return diagnostic
        }
        return nil
    }
}
