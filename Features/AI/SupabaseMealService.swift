import Foundation

struct SupabaseMealService: AIImageUploading, AITextAnalyzing, AIMealEditing {
    private let session: URLSession
    private let model: String
    private let edgeFunctionURL: URL
    private let requestTimeout: TimeInterval
    private let retryPolicy: KimiRetryPolicy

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

    func editMeal(_ request: AIMealEditRequest) async throws -> AIMealEditResponse {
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
        - Fiber: \(request.currentMeal.totals.fiberGrams)g

        The user will provide corrections or clarifications. Update the nutrition analysis accordingly.
        IMPORTANT: If the user's correction changes what the meal actually is (e.g., "that's milk not water"), you MUST update the meal_title to reflect the corrected food items.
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
            model: model,
            messages: messages,
            responseFormat: .jsonObject,
            maxCompletionTokens: 2048,
            thinking: .disabled
        )

        let decodedResponse = try await sendToEdgeFunction(payload)
        guard let responseText = decodedResponse.messageText else {
            throw AIImageUploadError.invalidMealAnalysis(
                reason: "Response did not include message content",
                responseText: decodedResponse.rawResponseBody
            )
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
        let promptTemplate = try PromptTemplateLoader().loadMealAnalysisPrompt()

        let textPrompt = """
        \(promptTemplate)

        The user has described their meal as follows (no image provided):
        \(request.mealDescription)

        Based on this description, estimate the nutritional content as accurately as possible.
        """

        let payload = KimiChatRequest(
            model: resolvedModelName(from: request.modelHint),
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

        let decodedResponse = try await sendToEdgeFunction(payload)
        guard let responseText = decodedResponse.messageText else {
            throw AIImageUploadError.invalidMealAnalysis(
                reason: "Response did not include message content",
                responseText: decodedResponse.rawResponseBody
            )
        }

        let analysis = try MealAnalysisParser().parse(text: responseText)

        return AITextAnalysisResponse(
            requestID: decodedResponse.id,
            statusMessage: "Supabase Edge Function completed.",
            modelName: decodedResponse.model,
            createdAt: decodedResponse.created.map(Date.init(timeIntervalSince1970:)) ?? Date(),
            responseText: responseText,
            analysis: analysis
        )
    }

    func upload(_ request: AIImageUploadRequest) async throws -> AIImageUploadResponse {
        let promptTemplate = try PromptTemplateLoader().loadMealAnalysisPrompt()
        let payload = KimiChatRequest(
            model: resolvedModelName(from: request.modelHint),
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

        let decodedResponse = try await sendToEdgeFunction(payload)
        guard let responseText = decodedResponse.messageText else {
            throw AIImageUploadError.invalidMealAnalysis(
                reason: "Response did not include message content",
                responseText: decodedResponse.rawResponseBody
            )
        }

        let analysis = try MealAnalysisParser().parse(text: responseText)

        return AIImageUploadResponse(
            requestID: decodedResponse.id,
            statusMessage: "Supabase Edge Function completed.",
            modelName: decodedResponse.model,
            endpointSummary: edgeFunctionURL.host ?? edgeFunctionURL.absoluteString,
            uploadedByteCount: request.imageData.count,
            createdAt: decodedResponse.created.map(Date.init(timeIntervalSince1970:)) ?? Date(),
            responseText: responseText,
            analysis: analysis
        )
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

    private func sendToEdgeFunction(_ chatRequest: KimiChatRequest) async throws -> KimiChatResponse {
        guard let accessToken = try? await supabase.auth.session.accessToken else {
            throw AIImageUploadError.missingAPIKey
        }

        let requestBody = try JSONEncoder().encode(chatRequest)
        let maxAttempts = max(1, retryPolicy.maxAttempts)

        for attempt in 1...maxAttempts {
            do {
                return try await sendEncodedRequest(body: requestBody, accessToken: accessToken)
            } catch let AIImageUploadError.apiRequestFailed(statusCode, _) where retryPolicy.shouldRetry(statusCode: statusCode, attempt: attempt) {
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
            throw AIImageUploadError.invalidResponse
        }

        guard (200 ... 299).contains(httpResponse.statusCode) else {
            let errorMessage = parseErrorMessage(from: data) ?? "Unknown error"
            throw AIImageUploadError.apiRequestFailed(statusCode: httpResponse.statusCode, message: errorMessage)
        }

        return try JSONDecoder().decode(KimiChatResponse.self, from: data)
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
