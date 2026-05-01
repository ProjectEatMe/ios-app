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

// MARK: - OpenAI Implementation

struct OpenAICoachService: AICoaching {
    private let session: URLSession
    private let defaultModel = "gpt-4o"
    private let endpoint = URL(string: "https://api.openai.com/v1/chat/completions")!

    init(session: URLSession = .shared) {
        self.session = session
    }

    func sendMessage(_ request: CoachMessageRequest) async throws -> CoachMessageResponse {
        let apiKey = try RuntimeSecretsLoader().openAIAPIKey()
        let systemPrompt = try buildSystemPrompt(context: request.userContext)

        var messages: [[String: Any]] = [
            ["role": "system", "content": systemPrompt]
        ]

        // Add conversation history
        for chatMessage in request.conversationHistory {
            let role = chatMessage.role == .user ? "user" : "assistant"
            messages.append(["role": role, "content": chatMessage.content])
        }

        // Add the new user message
        messages.append(["role": "user", "content": request.userMessage])

        let payload: [String: Any] = [
            "model": defaultModel,
            "messages": messages,
            "temperature": 0.7,
            "max_tokens": 1000
        ]

        var urlRequest = URLRequest(url: endpoint)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await session.data(for: urlRequest)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw CoachServiceError.invalidResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            throw parseAPIError(from: data, statusCode: httpResponse.statusCode)
        }

        let decoded = try JSONDecoder().decode(OpenAIChatResponse.self, from: data)
        guard let responseText = decoded.choices.first?.message.content else {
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

    private func parseAPIError(from data: Data, statusCode: Int) -> CoachServiceError {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let error = json["error"] as? [String: Any],
           let message = error["message"] as? String {
            return .apiError(statusCode: statusCode, message: message)
        }

        let fallback = String(data: data, encoding: .utf8) ?? "Unknown error"
        return .apiError(statusCode: statusCode, message: fallback)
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
            return "No OpenAI API key found."
        case .missingPromptTemplate:
            return "Coach system prompt template not found."
        case .invalidResponse:
            return "Invalid response from AI service."
        case .apiError(let statusCode, let message):
            return "API error (\(statusCode)): \(message)"
        }
    }
}

// MARK: - OpenAI Response Models

private struct OpenAIChatResponse: Decodable {
    let choices: [Choice]

    struct Choice: Decodable {
        let message: Message
    }

    struct Message: Decodable {
        let content: String
    }
}

// MARK: - RuntimeSecretsLoader Extension

private struct RuntimeSecretsLoader {
    func openAIAPIKey() throws -> String {
        if let processValue = sanitizedValue(ProcessInfo.processInfo.environment["OPENAI_API_KEY"]) {
            return processValue
        }

        guard let url = Bundle.main.url(forResource: "RuntimeSecrets", withExtension: "env") else {
            throw CoachServiceError.missingAPIKey
        }

        let contents = try String(contentsOf: url, encoding: .utf8)
        let lines = contents.components(separatedBy: .newlines)

        for line in lines {
            let trimmedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedLine.isEmpty, !trimmedLine.hasPrefix("#") else {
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

        throw CoachServiceError.missingAPIKey
    }

    private func sanitizedValue(_ rawValue: String?) -> String? {
        guard var value = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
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
