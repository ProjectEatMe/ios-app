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
    let todayCalories: Int
    let todayProtein: Double
    let todayCarbs: Double
    let todayFat: Double
    let todayMeals: [CoachMealSummary]
}

struct CoachMealSummary: Sendable {
    let title: String
    let calories: Int
    let protein: Double
    let carbs: Double
    let fat: Double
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

// MARK: - Kimi Implementation

struct KimiCoachService: AICoaching {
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

    func sendMessage(_ request: CoachMessageRequest) async throws -> CoachMessageResponse {
        let client = try makeClient()
        let systemPrompt = try buildSystemPrompt(context: request.userContext)

        var messages: [KimiChatMessage] = [
            KimiChatMessage(role: "system", content: .text(systemPrompt))
        ]

        for chatMessage in request.conversationHistory {
            let role = chatMessage.role == .user ? "user" : "assistant"
            messages.append(KimiChatMessage(role: role, content: .text(chatMessage.content)))
        }

        messages.append(KimiChatMessage(role: "user", content: .text(request.userMessage)))

        let payload = KimiChatRequest(
            model: client.config.model,
            messages: messages,
            maxCompletionTokens: 1000
        )

        let decoded = try await send(payload, using: client)
        guard let responseText = decoded.messageText else {
            throw CoachServiceError.invalidResponse
        }

        return parseResponse(responseText)
    }

    private func buildSystemPrompt(context: CoachUserContext) throws -> String {
        guard let url = Bundle.main.url(forResource: "coach-system-prompt", withExtension: "txt") else {
            throw CoachServiceError.missingPromptTemplate
        }

        var template = try String(contentsOf: url, encoding: .utf8)

        // Replace placeholders with actual values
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
        template = template.replacingOccurrences(of: "{{TODAY_CALORIES}}", with: String(context.todayCalories))
        template = template.replacingOccurrences(of: "{{TODAY_PROTEIN}}", with: String(Int(context.todayProtein)))
        template = template.replacingOccurrences(of: "{{TODAY_CARBS}}", with: String(Int(context.todayCarbs)))
        template = template.replacingOccurrences(of: "{{TODAY_FAT}}", with: String(Int(context.todayFat)))

        // Build meals summary
        let mealsSummary: String
        if context.todayMeals.isEmpty {
            mealsSummary = "No meals logged yet today."
        } else {
            mealsSummary = context.todayMeals.map { meal in
                "- \(meal.title) at \(meal.time): \(meal.calories) kcal, \(Int(meal.protein))g protein, \(Int(meal.carbs))g carbs, \(Int(meal.fat))g fat"
            }.joined(separator: "\n")
        }
        template = template.replacingOccurrences(of: "{{TODAY_MEALS}}", with: mealsSummary)

        return template
    }

    private func parseResponse(_ text: String) -> CoachMessageResponse {
        // Look for embedded JSON change request
        let proposedChange = extractProposedChange(from: text)

        // Clean the message by removing the JSON block if present
        let cleanedMessage = removeJSONBlock(from: text)

        return CoachMessageResponse(
            message: cleanedMessage.trimmingCharacters(in: .whitespacesAndNewlines),
            proposedChange: proposedChange
        )
    }

    private func extractProposedChange(from text: String) -> ProposedChange? {
        // Look for JSON blocks that indicate a proposed change
        guard let jsonStart = text.range(of: "```json"),
              let jsonEnd = text.range(of: "```", range: jsonStart.upperBound..<text.endIndex) else {
            // Try to find inline JSON with our action marker
            return extractInlineChange(from: text)
        }

        let jsonString = String(text[jsonStart.upperBound..<jsonEnd.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return parseChangeJSON(jsonString)
    }

    private func extractInlineChange(from text: String) -> ProposedChange? {
        // Look for {"action": pattern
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

        // Remove ```json ... ``` blocks
        while let jsonStart = result.range(of: "```json"),
              let jsonEnd = result.range(of: "```", range: jsonStart.upperBound..<result.endIndex) {
            result.removeSubrange(jsonStart.lowerBound...jsonEnd.upperBound)
        }

        // Remove inline {"action": ...} blocks
        while let actionStart = result.range(of: "{\"action\""),
              let jsonEnd = findMatchingBrace(in: result, from: actionStart.lowerBound) {
            result.removeSubrange(actionStart.lowerBound...jsonEnd)
        }

        return result
    }

    private func makeClient() throws -> KimiClient {
        do {
            let apiKey = try KimiSecretsLoader().moonshotAPIKey()
            let config = KimiClientConfig(apiKey: apiKey, model: model, endpoint: endpoint)
            return KimiClient(config: config, session: session)
        } catch KimiClientError.missingAPIKey {
            throw CoachServiceError.missingAPIKey
        }
    }

    private func send(_ request: KimiChatRequest, using client: KimiClient) async throws -> KimiChatResponse {
        do {
            return try await client.send(request)
        } catch KimiClientError.invalidResponse {
            throw CoachServiceError.invalidResponse
        } catch let KimiClientError.apiRequestFailed(statusCode, message) {
            throw CoachServiceError.apiError(statusCode: statusCode, message: message)
        }
    }
}

// MARK: - Error Types

enum CoachServiceError: LocalizedError {
    case missingAPIKey
    case missingPromptTemplate
    case invalidResponse
    case apiError(statusCode: Int, message: String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "No Moonshot API key found."
        case .missingPromptTemplate:
            return "Coach system prompt template not found."
        case .invalidResponse:
            return "Invalid response from Kimi."
        case .apiError(let statusCode, let message):
            return "Kimi API error (\(statusCode)): \(message)"
        }
    }
}
