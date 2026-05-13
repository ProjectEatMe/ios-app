import XCTest
import UIKit
@testable import EatMe

final class KimiClientTests: XCTestCase {
    override func tearDown() {
        MockURLProtocol.reset()
        super.tearDown()
    }

    func testPhotoRequestEncodesImageAndTextParts() throws {
        let imageURL = "data:image/jpeg;base64,abc123"
        let request = KimiChatRequest(
            model: "kimi-k2.6",
            messages: [
                KimiChatMessage(
                    role: "user",
                    content: .parts([
                        .imageURL(imageURL),
                        .text("Analyze this meal.")
                    ])
                )
            ]
        )

        let object = try encodedJSONObject(from: request)
        let messages = try XCTUnwrap(object["messages"] as? [[String: Any]])
        let firstMessage = try XCTUnwrap(messages.first)
        let content = try XCTUnwrap(firstMessage["content"] as? [[String: Any]])

        XCTAssertEqual(firstMessage["role"] as? String, "user")
        XCTAssertEqual(content[0]["type"] as? String, "image_url")
        XCTAssertEqual((content[0]["image_url"] as? [String: Any])?["url"] as? String, imageURL)
        XCTAssertEqual(content[1]["type"] as? String, "text")
        XCTAssertEqual(content[1]["text"] as? String, "Analyze this meal.")
    }

    func testMealRequestIncludesJSONMode() throws {
        let request = KimiChatRequest(
            model: "kimi-k2.6",
            messages: [
                KimiChatMessage(role: "user", content: .text("Return a meal JSON object."))
            ],
            responseFormat: .jsonObject
        )

        let object = try encodedJSONObject(from: request)
        let responseFormat = try XCTUnwrap(object["response_format"] as? [String: Any])

        XCTAssertEqual(responseFormat["type"] as? String, "json_object")
    }

    func testMealRequestCanDisableKimiThinking() throws {
        let request = KimiChatRequest(
            model: "kimi-k2.6",
            messages: [
                KimiChatMessage(role: "user", content: .text("Return a compact meal JSON object."))
            ],
            responseFormat: .jsonObject,
            maxCompletionTokens: 2048,
            thinking: .disabled
        )

        let object = try encodedJSONObject(from: request)
        let thinking = try XCTUnwrap(object["thinking"] as? [String: Any])

        XCTAssertEqual(thinking["type"] as? String, "disabled")
        XCTAssertEqual(object["max_completion_tokens"] as? Int, 2048)
    }

    func testPhotoUploadPreparerDownsamplesLargeImages() throws {
        let sourceImage = testImage(size: CGSize(width: 3_000, height: 2_000))

        let data = try XCTUnwrap(MealPhotoUploadPreparer.jpegData(for: sourceImage))
        let preparedImage = try XCTUnwrap(UIImage(data: data))

        XCTAssertLessThanOrEqual(max(preparedImage.pixelWidth, preparedImage.pixelHeight), 1_280)
        XCTAssertLessThanOrEqual(data.count, MealPhotoUploadPreparer.maxUploadByteCount)
    }

    func testRetryPolicyRetriesTransientNetworkFailures() {
        let retryPolicy = KimiRetryPolicy.default

        XCTAssertTrue(retryPolicy.shouldRetry(urlError: URLError(.networkConnectionLost), attempt: 1))
        XCTAssertTrue(retryPolicy.shouldRetry(urlError: URLError(.timedOut), attempt: 1))
        XCTAssertFalse(retryPolicy.shouldRetry(urlError: URLError(.badURL), attempt: 1))
        XCTAssertFalse(retryPolicy.shouldRetry(urlError: URLError(.networkConnectionLost), attempt: retryPolicy.maxAttempts))
    }

    func testKimiClientRetriesTransientNetworkFailureAndSucceeds() async throws {
        MockURLProtocol.handlers = [
            { _ in
                throw URLError(.networkConnectionLost)
            },
            { request in
                XCTAssertEqual(request.timeoutInterval, 12)
                return (Self.httpResponse(statusCode: 200), Self.successfulChatResponseData())
            }
        ]

        let client = makeMockClient(requestTimeout: 12)
        let response = try await client.send(makeTextRequest())

        XCTAssertEqual(response.id, "cmpl-ok")
        XCTAssertEqual(response.messageText, "{\"summary\":\"ok\"}")
        XCTAssertEqual(MockURLProtocol.receivedRequests.count, 2)
        XCTAssertEqual(MockURLProtocol.receivedRequests.last?.value(forHTTPHeaderField: "Authorization"), "Bearer test-key")
    }

    func testKimiClientRetriesRetryableHTTPStatusAndSucceeds() async throws {
        MockURLProtocol.handlers = [
            { _ in
                (Self.httpResponse(statusCode: 500), Self.errorResponseData(message: "temporary upstream failure"))
            },
            { _ in
                (Self.httpResponse(statusCode: 200), Self.successfulChatResponseData())
            }
        ]

        let client = makeMockClient()
        let response = try await client.send(makeTextRequest())

        XCTAssertEqual(response.id, "cmpl-ok")
        XCTAssertEqual(MockURLProtocol.receivedRequests.count, 2)
    }

    func testKimiClientDoesNotRetryNonTransientNetworkFailure() async throws {
        MockURLProtocol.handlers = [
            { _ in
                throw URLError(.badURL)
            }
        ]

        let client = makeMockClient()

        do {
            _ = try await client.send(makeTextRequest())
            XCTFail("Expected badURL to be thrown.")
        } catch let error as URLError {
            XCTAssertEqual(error.code, .badURL)
            XCTAssertEqual(MockURLProtocol.receivedRequests.count, 1)
        } catch {
            XCTFail("Expected URLError.badURL, got \(error)")
        }
    }

    func testChatResponseDecodesFirstChoiceContent() throws {
        let data = """
        {
          "id": "cmpl-test",
          "object": "chat.completion",
          "created": 1710000000,
          "model": "kimi-k2.6",
          "choices": [
            {
              "index": 0,
              "message": {
                "role": "assistant",
                "content": "  {\\\"summary\\\":\\\"ok\\\"}  "
              },
              "finish_reason": "stop"
            }
          ]
        }
        """.data(using: .utf8)!

        let response = try JSONDecoder().decode(KimiChatResponse.self, from: data)

        XCTAssertEqual(response.id, "cmpl-test")
        XCTAssertEqual(response.model, "kimi-k2.6")
        XCTAssertEqual(response.messageText, "{\"summary\":\"ok\"}")
    }

    func testChatResponseDecodesArrayContentText() throws {
        let data = """
        {
          "id": "cmpl-test",
          "model": "kimi-k2.6",
          "choices": [
            {
              "message": {
                "role": "assistant",
                "content": [
                  { "type": "text", "text": "  {\\\"summary\\\":\\\"ok\\\"}  " }
                ]
              },
              "finish_reason": "stop"
            }
          ]
        }
        """.data(using: .utf8)!

        let response = try JSONDecoder().decode(KimiChatResponse.self, from: data)

        XCTAssertEqual(response.messageText, "{\"summary\":\"ok\"}")
    }

    func testChatResponseDiagnosticExplainsEmptyContent() throws {
        let data = """
        {
          "id": "cmpl-empty",
          "model": "kimi-k2.6",
          "choices": [
            {
              "message": {
                "role": "assistant",
                "content": "",
                "reasoning_content": "I should answer with JSON."
              },
              "finish_reason": "length"
            }
          ]
        }
        """.data(using: .utf8)!

        let response = try JSONDecoder().decode(KimiChatResponse.self, from: data)

        XCTAssertNil(response.messageText)
        XCTAssertTrue(response.diagnosticSummary.contains("finish_reason=length"))
        XCTAssertTrue(response.diagnosticSummary.contains("contentLength=0"))
        XCTAssertTrue(response.diagnosticSummary.contains("reasoningContentLength=26"))
    }

    func testProviderErrorBodyMapsToKimiClientError() throws {
        let data = """
        {
          "error": {
            "message": "invalid api key"
          }
        }
        """.data(using: .utf8)!

        let error = KimiClient.apiError(from: data, statusCode: 401)

        switch error {
        case let .apiRequestFailed(statusCode, message):
            XCTAssertEqual(statusCode, 401)
            XCTAssertEqual(message, "invalid api key")
        default:
            XCTFail("Expected apiRequestFailed, got \(error)")
        }
    }

    func testMealAnalysisParserAcceptsCommonProviderJSONVariations() throws {
        let responseText = """
        ```json
        {
          "mealTitle": "Egg breakfast",
          "foods": [
            {
              "food": "Eggs",
              "portion": "2 large eggs",
              "calories": "140 kcal",
              "protein": "12 g",
              "carbohydrates": "1 g",
              "fat": "10 g"
            }
          ],
          "nutrition": {
            "kcal": "140",
            "protein": "12 g",
            "carbohydrates": "1 g",
            "fat": "10 g"
          }
        }
        ```
        """

        let analysis = try MealAnalysisParser().parse(text: responseText)

        XCTAssertEqual(analysis.mealTitle, "Egg breakfast")
        XCTAssertEqual(analysis.items.first?.name, "Eggs")
        XCTAssertEqual(analysis.items.first?.portionEstimate, "2 large eggs")
        XCTAssertEqual(analysis.totals.calories, 140)
        XCTAssertEqual(analysis.totals.proteinGrams, 12)
    }

    func testMealAnalysisParserIncludesRawResponseWhenParsingFails() {
        XCTAssertThrowsError(try MealAnalysisParser().parse(text: "I cannot analyze this image.")) { error in
            guard case let AIImageUploadError.invalidMealAnalysis(reason, responseText) = error else {
                XCTFail("Expected invalidMealAnalysis, got \(error)")
                return
            }

            XCTAssertTrue(reason.contains("no JSON object"))
            XCTAssertEqual(responseText, "I cannot analyze this image.")
        }
    }

    private func encodedJSONObject(from request: KimiChatRequest) throws -> [String: Any] {
        let data = try JSONEncoder().encode(request)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func makeMockClient(requestTimeout: TimeInterval = 180) -> KimiClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let config = KimiClientConfig(
            apiKey: "test-key",
            endpoint: URL(string: "https://example.test/v1/chat/completions")!,
            requestTimeout: requestTimeout
        )
        let retryPolicy = KimiRetryPolicy(maxAttempts: 3, baseDelayNanoseconds: 1)
        return KimiClient(config: config, session: session, retryPolicy: retryPolicy)
    }

    private func makeTextRequest() -> KimiChatRequest {
        KimiChatRequest(
            model: "kimi-k2.6",
            messages: [
                KimiChatMessage(role: "user", content: .text("Return JSON."))
            ],
            responseFormat: .jsonObject
        )
    }

    private static func httpResponse(statusCode: Int) -> HTTPURLResponse {
        HTTPURLResponse(
            url: URL(string: "https://example.test/v1/chat/completions")!,
            statusCode: statusCode,
            httpVersion: nil,
            headerFields: ["Content-Type": "application/json"]
        )!
    }

    private static func successfulChatResponseData() -> Data {
        """
        {
          "id": "cmpl-ok",
          "model": "kimi-k2.6",
          "choices": [
            {
              "message": {
                "role": "assistant",
                "content": "{\\"summary\\":\\"ok\\"}"
              },
              "finish_reason": "stop"
            }
          ]
        }
        """.data(using: .utf8)!
    }

    private static func errorResponseData(message: String) -> Data {
        """
        {
          "error": {
            "message": "\(message)"
          }
        }
        """.data(using: .utf8)!
    }

    private func testImage(size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1

        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.systemGreen.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }
}

private extension UIImage {
    var pixelWidth: Int {
        cgImage?.width ?? Int(size.width * scale)
    }

    var pixelHeight: Int {
        cgImage?.height ?? Int(size.height * scale)
    }
}

final class MealPersistenceTests: XCTestCase {
    func testEditedMealPreservesPersistenceImageStatusIDAndDate() {
        let mealID = UUID()
        let createdAt = Date(timeIntervalSince1970: 1_800_000_000)
        let thumbnailData = Data([1, 2, 3])
        let originalChat = ChatMessage(id: UUID(), role: .assistant, content: "Original")
        let editedChat = ChatMessage(id: UUID(), role: .user, content: "More protein")
        let meal = Meal(
            id: mealID,
            title: "Original",
            summary: "Original summary",
            totals: NutritionTotals(calories: 400, proteinGrams: 20, carbGrams: 30, fatGrams: 10),
            detectedItems: ["eggs"],
            createdAt: createdAt,
            status: .failed("retry later"),
            thumbnailData: thumbnailData,
            thumbnailUrl: "https://example.test/original.jpg",
            isPersisted: true,
            chatHistory: [originalChat]
        )

        let editedMeal = meal.editedCopy(
            title: "Edited",
            totals: NutritionTotals(calories: 500, proteinGrams: 35, carbGrams: 25, fatGrams: 12),
            chatHistory: [editedChat]
        )

        XCTAssertEqual(editedMeal.id, mealID)
        XCTAssertEqual(editedMeal.createdAt, createdAt)
        XCTAssertEqual(editedMeal.title, "Edited")
        XCTAssertEqual(editedMeal.summary, "Original summary")
        XCTAssertEqual(editedMeal.totals.calories, 500)
        XCTAssertEqual(editedMeal.totals.proteinGrams, 35)
        XCTAssertEqual(editedMeal.detectedItems, ["eggs"])
        XCTAssertEqual(editedMeal.thumbnailData, thumbnailData)
        XCTAssertEqual(editedMeal.thumbnailUrl, "https://example.test/original.jpg")
        XCTAssertTrue(editedMeal.isPersisted)
        XCTAssertEqual(editedMeal.chatHistory.map(\.id), [editedChat.id])

        guard case let .failed(message) = editedMeal.status else {
            XCTFail("Expected edited meal to preserve failed status.")
            return
        }
        XCTAssertEqual(message, "retry later")
    }

    @MainActor
    func testUpdateMealMergesExistingPersistenceAndImageMetadata() {
        let mealID = UUID()
        let thumbnailData = Data([7, 8, 9])
        let existingMeal = Meal(
            id: mealID,
            title: "Existing",
            summary: "Existing summary",
            totals: NutritionTotals(calories: 300, proteinGrams: 15, carbGrams: 20, fatGrams: 8),
            detectedItems: ["toast"],
            createdAt: Date(timeIntervalSince1970: 1_800_100_000),
            status: .ready,
            thumbnailData: thumbnailData,
            thumbnailUrl: "https://example.test/thumb.jpg",
            isPersisted: true
        )
        let store = NutritionStore(meals: [existingMeal])
        let incomingEdit = Meal(
            id: mealID,
            title: "Edited",
            summary: "Edited summary",
            totals: NutritionTotals(calories: 450, proteinGrams: 30, carbGrams: 25, fatGrams: 11),
            detectedItems: ["toast"],
            createdAt: existingMeal.createdAt,
            isPersisted: false
        )

        store.updateMeal(incomingEdit)

        let storedMeal = store.meals[0]
        XCTAssertEqual(storedMeal.title, "Edited")
        XCTAssertEqual(storedMeal.totals.calories, 450)
        XCTAssertEqual(storedMeal.thumbnailData, thumbnailData)
        XCTAssertEqual(storedMeal.thumbnailUrl, "https://example.test/thumb.jpg")
        XCTAssertTrue(storedMeal.isPersisted)
        XCTAssertEqual(store.totals.calories, 450)
    }

    @MainActor
    func testTodayMealMergeDeduplicatesLocalAndFetchedRowsWithSameID() {
        let mealID = UUID()
        let thumbnailData = Data([4, 5, 6])
        let localMeal = Meal(
            id: mealID,
            title: "Local",
            summary: "Local summary",
            totals: NutritionTotals(calories: 300, proteinGrams: 15, carbGrams: 35, fatGrams: 9),
            detectedItems: ["local"],
            createdAt: Date(timeIntervalSince1970: 1_800_200_000),
            status: .analyzing,
            thumbnailData: thumbnailData,
            isPersisted: false
        )
        let fetchedMeal = Meal(
            id: mealID,
            title: "Fetched",
            summary: "Fetched summary",
            totals: NutritionTotals(calories: 320, proteinGrams: 18, carbGrams: 34, fatGrams: 10),
            detectedItems: ["fetched"],
            createdAt: localMeal.createdAt,
            status: .ready,
            thumbnailUrl: "https://example.test/fetched.jpg",
            isPersisted: true
        )

        let mergedMeals = NutritionStore.mergedTodaysMeals(
            existingMeals: [localMeal],
            loadedMeals: [fetchedMeal]
        )

        XCTAssertEqual(mergedMeals.count, 1)
        XCTAssertEqual(mergedMeals[0].id, mealID)
        XCTAssertEqual(mergedMeals[0].title, "Fetched")
        XCTAssertEqual(mergedMeals[0].thumbnailData, thumbnailData)
        XCTAssertEqual(mergedMeals[0].thumbnailUrl, "https://example.test/fetched.jpg")
        XCTAssertTrue(mergedMeals[0].isPersisted)
    }

    @MainActor
    func testTodayMealMergeKeepsUnrelatedPendingRows() {
        let pendingMeal = Meal(
            id: UUID(),
            title: "Analyzing...",
            summary: "",
            totals: .zero,
            detectedItems: [],
            createdAt: Date(timeIntervalSince1970: 1_800_300_000),
            status: .analyzing,
            isPersisted: false
        )
        let fetchedMeal = Meal(
            id: UUID(),
            title: "Fetched",
            summary: "Fetched summary",
            totals: NutritionTotals(calories: 600, proteinGrams: 40, carbGrams: 50, fatGrams: 20),
            detectedItems: ["fetched"],
            createdAt: pendingMeal.createdAt,
            isPersisted: true
        )

        let mergedMeals = NutritionStore.mergedTodaysMeals(
            existingMeals: [pendingMeal],
            loadedMeals: [fetchedMeal]
        )

        XCTAssertEqual(mergedMeals.map(\.id), [pendingMeal.id, fetchedMeal.id])
        XCTAssertFalse(mergedMeals[0].isPersisted)
        XCTAssertTrue(mergedMeals[0].isAnalyzing)
        XCTAssertTrue(mergedMeals[1].isPersisted)
    }
}

private final class MockURLProtocol: URLProtocol {
    typealias Handler = (URLRequest) throws -> (HTTPURLResponse, Data)

    nonisolated(unsafe) static var handlers: [Handler] = []
    nonisolated(unsafe) static var receivedRequests: [URLRequest] = []

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        Self.receivedRequests.append(request)

        guard Self.handlers.isEmpty == false else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }

        let handler = Self.handlers.removeFirst()

        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    static func reset() {
        handlers = []
        receivedRequests = []
    }
}
