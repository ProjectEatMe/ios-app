import XCTest
@testable import EatMe

final class KimiClientTests: XCTestCase {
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
}
