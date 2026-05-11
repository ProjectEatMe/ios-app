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

    init(config: KimiClientConfig, session: URLSession = .shared) {
        self.config = config
        self.session = session
    }

    func send(_ chatRequest: KimiChatRequest) async throws -> KimiChatResponse {
        var urlRequest = URLRequest(url: config.endpoint)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = try JSONEncoder().encode(chatRequest)

        let (data, response) = try await session.data(for: urlRequest)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw KimiClientError.invalidResponse
        }

        guard (200 ... 299).contains(httpResponse.statusCode) else {
            throw Self.apiError(from: data, statusCode: httpResponse.statusCode)
        }

        return try JSONDecoder().decode(KimiChatResponse.self, from: data)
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

    enum CodingKeys: String, CodingKey {
        case model
        case messages
        case responseFormat = "response_format"
        case maxCompletionTokens = "max_completion_tokens"
    }

    init(
        model: String,
        messages: [KimiChatMessage],
        responseFormat: KimiResponseFormat? = nil,
        maxCompletionTokens: Int? = nil
    ) {
        self.model = model
        self.messages = messages
        self.responseFormat = responseFormat
        self.maxCompletionTokens = maxCompletionTokens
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

struct KimiChatResponse: Decodable, Sendable {
    let id: String
    let created: TimeInterval?
    let model: String
    let choices: [Choice]

    var messageText: String? {
        let text = choices.first?.message.content.trimmingCharacters(in: .whitespacesAndNewlines)
        return text?.isEmpty == false ? text : nil
    }

    struct Choice: Decodable, Sendable {
        let message: Message
    }

    struct Message: Decodable, Sendable {
        let content: String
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
