import Foundation

struct KimiClientConfig: Sendable {
    static let defaultModel = "kimi-k2.6"
    static let defaultEndpoint = URL(string: "https://api.moonshot.ai/v1/chat/completions")!

    let apiKey: String
    let model: String
    let endpoint: URL

    init(apiKey: String, model: String = Self.defaultModel, endpoint: URL = Self.defaultEndpoint) {
        self.apiKey = apiKey
        self.model = model
        self.endpoint = endpoint
    }
}

struct KimiClient: Sendable {
    let config: KimiClientConfig
    private let session: URLSession
    private let retryPolicy: KimiRetryPolicy

    init(config: KimiClientConfig, session: URLSession = .shared, retryPolicy: KimiRetryPolicy = .default) {
        self.config = config
        self.session = session
        self.retryPolicy = retryPolicy
    }

    func send(_ chatRequest: KimiChatRequest) async throws -> KimiChatResponse {
        let requestBody = try JSONEncoder().encode(chatRequest)
        let maxAttempts = max(1, retryPolicy.maxAttempts)

        for attempt in 1...maxAttempts {
            do {
                return try await sendEncodedRequest(body: requestBody)
            } catch let KimiClientError.apiRequestFailed(statusCode, _) where retryPolicy.shouldRetry(statusCode: statusCode, attempt: attempt) {
                try await Task.sleep(nanoseconds: retryPolicy.delayNanoseconds(forAttempt: attempt))
            }
        }

        return try await sendEncodedRequest(body: requestBody)
    }

    private func sendEncodedRequest(body: Data) async throws -> KimiChatResponse {
        var urlRequest = URLRequest(url: config.endpoint)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = body

        let (data, response) = try await session.data(for: urlRequest)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw KimiClientError.invalidResponse
        }

        guard (200 ... 299).contains(httpResponse.statusCode) else {
            throw Self.apiError(from: data, statusCode: httpResponse.statusCode)
        }

        let rawResponseBody = String(data: data, encoding: .utf8)
        return try JSONDecoder()
            .decode(KimiChatResponse.self, from: data)
            .withRawResponseBody(rawResponseBody)
    }

    static func apiError(from data: Data, statusCode: Int) -> KimiClientError {
        if
            let decodedError = try? JSONDecoder().decode(KimiErrorEnvelope.self, from: data),
            let message = decodedError.error?.message,
            message.isEmpty == false
        {
            return .apiRequestFailed(statusCode: statusCode, message: message)
        }

        let fallbackMessage = String(data: data, encoding: .utf8) ?? "Unknown API error."
        return .apiRequestFailed(statusCode: statusCode, message: fallbackMessage)
    }
}

struct KimiRetryPolicy: Sendable {
    static let `default` = KimiRetryPolicy(
        maxAttempts: 3,
        baseDelayNanoseconds: 1_000_000_000
    )

    let maxAttempts: Int
    let baseDelayNanoseconds: UInt64

    func shouldRetry(statusCode: Int, attempt: Int) -> Bool {
        attempt < maxAttempts && (statusCode == 429 || statusCode == 500 || statusCode == 502 || statusCode == 503 || statusCode == 504)
    }

    func delayNanoseconds(forAttempt attempt: Int) -> UInt64 {
        let multiplier = UInt64(max(1, attempt))
        return baseDelayNanoseconds * multiplier
    }
}

enum KimiClientError: LocalizedError, Equatable, Sendable {
    case missingAPIKey
    case invalidResponse
    case apiRequestFailed(statusCode: Int, message: String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "No Moonshot API key was found. Add MOONSHOT_API_KEY to a local .env file."
        case .invalidResponse:
            return "Kimi returned a response that the app could not read."
        case let .apiRequestFailed(statusCode, message):
            return "Kimi request failed (\(statusCode)): \(message)"
        }
    }
}

struct KimiChatRequest: Encodable, Sendable {
    let model: String
    let messages: [KimiChatMessage]
    let responseFormat: KimiResponseFormat?
    let maxCompletionTokens: Int?
    let thinking: KimiThinkingConfig?

    enum CodingKeys: String, CodingKey {
        case model
        case messages
        case responseFormat = "response_format"
        case maxCompletionTokens = "max_completion_tokens"
        case thinking
    }

    init(
        model: String,
        messages: [KimiChatMessage],
        responseFormat: KimiResponseFormat? = nil,
        maxCompletionTokens: Int? = nil,
        thinking: KimiThinkingConfig? = nil
    ) {
        self.model = model
        self.messages = messages
        self.responseFormat = responseFormat
        self.maxCompletionTokens = maxCompletionTokens
        self.thinking = thinking
    }
}

struct KimiChatMessage: Encodable, Sendable {
    let role: String
    let content: KimiMessageContent

    init(role: String, content: KimiMessageContent) {
        self.role = role
        self.content = content
    }
}

enum KimiMessageContent: Encodable, Sendable {
    case text(String)
    case parts([KimiContentPart])

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .text(text):
            try container.encode(text)
        case let .parts(parts):
            try container.encode(parts)
        }
    }
}

struct KimiContentPart: Encodable, Sendable {
    let type: String
    let text: String?
    let imageURL: KimiImageURL?

    enum CodingKeys: String, CodingKey {
        case type
        case text
        case imageURL = "image_url"
    }

    static func text(_ value: String) -> KimiContentPart {
        KimiContentPart(type: "text", text: value, imageURL: nil)
    }

    static func imageURL(_ value: String) -> KimiContentPart {
        KimiContentPart(type: "image_url", text: nil, imageURL: KimiImageURL(url: value))
    }
}

struct KimiImageURL: Encodable, Sendable {
    let url: String
}

struct KimiResponseFormat: Encodable, Sendable {
    static let jsonObject = KimiResponseFormat(type: "json_object")

    let type: String
}

struct KimiThinkingConfig: Encodable, Sendable {
    static let disabled = KimiThinkingConfig(type: "disabled")

    let type: String
}

struct KimiChatResponse: Decodable, Sendable {
    let id: String
    let created: TimeInterval?
    let model: String
    let choices: [Choice]
    let rawResponseBody: String?

    enum CodingKeys: String, CodingKey {
        case id
        case created
        case model
        case choices
    }

    init(
        id: String,
        created: TimeInterval?,
        model: String,
        choices: [Choice],
        rawResponseBody: String? = nil
    ) {
        self.id = id
        self.created = created
        self.model = model
        self.choices = choices
        self.rawResponseBody = rawResponseBody
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        id = try container.decode(String.self, forKey: .id)
        created = try container.decodeIfPresent(TimeInterval.self, forKey: .created)
        model = try container.decode(String.self, forKey: .model)
        choices = try container.decodeIfPresent([Choice].self, forKey: .choices) ?? []
        rawResponseBody = nil
    }

    var messageText: String? {
        for choice in choices {
            if let text = choice.message.textContent {
                return text
            }
        }

        return nil
    }

    var diagnosticSummary: String {
        guard choices.isEmpty == false else {
            return "Kimi response contained zero choices."
        }

        return choices.enumerated().map { index, choice in
            let contentLength = choice.message.content?.text?.trimmingCharacters(in: .whitespacesAndNewlines).count ?? 0
            let reasoningLength = choice.message.reasoningContent?.trimmingCharacters(in: .whitespacesAndNewlines).count ?? 0
            let refusalLength = choice.message.refusal?.trimmingCharacters(in: .whitespacesAndNewlines).count ?? 0

            return "#\(index): finish_reason=\(choice.finishReason ?? "none"), role=\(choice.message.role ?? "none"), contentLength=\(contentLength), reasoningContentLength=\(reasoningLength), refusalLength=\(refusalLength)"
        }
        .joined(separator: "; ")
    }

    func withRawResponseBody(_ rawResponseBody: String?) -> KimiChatResponse {
        KimiChatResponse(
            id: id,
            created: created,
            model: model,
            choices: choices,
            rawResponseBody: rawResponseBody
        )
    }

    struct Choice: Decodable, Sendable {
        let message: Message
        let finishReason: String?

        enum CodingKeys: String, CodingKey {
            case message
            case finishReason = "finish_reason"
        }
    }

    struct Message: Decodable, Sendable {
        let role: String?
        let content: DecodedMessageContent?
        let refusal: String?
        let reasoningContent: String?

        enum CodingKeys: String, CodingKey {
            case role
            case content
            case refusal
            case reasoningContent = "reasoning_content"
        }

        var textContent: String? {
            let trimmedText = content?.text?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let trimmedText, trimmedText.isEmpty == false {
                return trimmedText
            }

            return nil
        }
    }
}

struct DecodedMessageContent: Decodable, Sendable {
    let text: String?

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        if container.decodeNil() {
            text = nil
            return
        }

        if let stringValue = try? container.decode(String.self) {
            text = stringValue
            return
        }

        if let parts = try? container.decode([DecodedContentPart].self) {
            text = parts
                .compactMap(\.text)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { $0.isEmpty == false }
                .joined(separator: "\n")
            return
        }

        if let part = try? container.decode(DecodedContentPart.self) {
            text = part.text
            return
        }

        text = nil
    }
}

private struct DecodedContentPart: Decodable {
    let text: String?

    enum CodingKeys: String, CodingKey {
        case text
        case content
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        text = try container.decodeIfPresent(String.self, forKey: .text)
            ?? container.decodeIfPresent(String.self, forKey: .content)
    }
}

struct KimiSecretsLoader {
    func moonshotAPIKey() throws -> String {
        if let processValue = sanitizedValue(ProcessInfo.processInfo.environment["MOONSHOT_API_KEY"]) {
            return processValue
        }

        guard let url = Bundle.main.url(forResource: "RuntimeSecrets", withExtension: "env") else {
            throw KimiClientError.missingAPIKey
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
            guard key == "MOONSHOT_API_KEY" else {
                continue
            }

            if let value = sanitizedValue(String(components[1])) {
                return value
            }
        }

        throw KimiClientError.missingAPIKey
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

private struct KimiErrorEnvelope: Decodable {
    let error: KimiErrorBody?

    struct KimiErrorBody: Decodable {
        let message: String?
    }
}
