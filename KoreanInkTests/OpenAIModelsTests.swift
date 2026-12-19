#if SWIFT_PACKAGE
@testable import KoreanInkCore
#else
@testable import KoreanInk
#endif

#if canImport(XCTest)
import XCTest

final class OpenAIModelsTests: XCTestCase {
    func testFindsTextAcrossMessageItems() throws {
        let json = """
        {
          "status": "completed",
          "output": [
            { "type": "reasoning" },
            {
              "type": "message",
              "content": [
                { "type": "output_text", "text": "Xin chào" }
              ]
            },
            {
              "type": "message",
              "content": [
                { "type": "output_text", "text": "annyeonghaseyo" }
              ]
            }
          ]
        }
        """

        let response = try JSONDecoder().decode(ResponseEnvelope.self, from: Data(json.utf8))

        XCTAssertEqual(response.outputText, "Xin chào\nannyeonghaseyo")
        XCTAssertNil(response.refusalText)
    }

    func testReadsRefusalContent() throws {
        let json = """
        {
          "status": "completed",
          "output": [
            {
              "type": "message",
              "content": [
                { "type": "refusal", "refusal": "Không thể trả lời." }
              ]
            }
          ]
        }
        """

        let response = try JSONDecoder().decode(ResponseEnvelope.self, from: Data(json.utf8))

        XCTAssertEqual(response.refusalText, "Không thể trả lời.")
        XCTAssertTrue(response.outputText.isEmpty)
    }

    func testPrefersFinalAnswerPhase() throws {
        let json = """
        {
          "status": "completed",
          "output": [
            {
              "type": "message",
              "phase": "commentary",
              "content": [{ "type": "output_text", "text": "Bản nháp" }]
            },
            {
              "type": "message",
              "phase": "final_answer",
              "content": [{ "type": "output_text", "text": "Câu trả lời" }]
            }
          ]
        }
        """

        let response = try JSONDecoder().decode(ResponseEnvelope.self, from: Data(json.utf8))

        XCTAssertEqual(response.outputText, "Câu trả lời")
    }

    func testEncodesPrivacyAndSafetyFields() throws {
        let request = CreateResponseRequest(
            model: "gpt-5.6-sol",
            input: "한글 trong tiếng Hàn là gì?",
            instructions: "Trả lời bằng tiếng Việt.",
            safetyIdentifier: "device-123",
            reasoning: ReasoningConfiguration(effort: "low")
        )

        let data = try JSONEncoder().encode(request)
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )

        XCTAssertEqual(object["model"] as? String, "gpt-5.6-sol")
        XCTAssertEqual(object["safety_identifier"] as? String, "device-123")
        XCTAssertEqual(object["store"] as? Bool, false)
        XCTAssertEqual(object["max_output_tokens"] as? Int, 600)
        XCTAssertEqual((object["reasoning"] as? [String: Any])?["effort"] as? String, "low")
    }
}

#elseif canImport(Testing)
import Foundation
import Testing

@Test
func findsTextAcrossMessageItems() throws {
    let json = """
    {
      "status": "completed",
      "output": [
        { "type": "reasoning" },
        {
          "type": "message",
          "content": [
            { "type": "output_text", "text": "Xin chào" }
          ]
        },
        {
          "type": "message",
          "content": [
            { "type": "output_text", "text": "annyeonghaseyo" }
          ]
        }
      ]
    }
    """

    let response = try JSONDecoder().decode(ResponseEnvelope.self, from: Data(json.utf8))
    #expect(response.outputText == "Xin chào\nannyeonghaseyo")
    #expect(response.refusalText == nil)
}

@Test
func readsRefusalContent() throws {
    let json = """
    {
      "status": "completed",
      "output": [
        {
          "type": "message",
          "content": [
            { "type": "refusal", "refusal": "Không thể trả lời." }
          ]
        }
      ]
    }
    """

    let response = try JSONDecoder().decode(ResponseEnvelope.self, from: Data(json.utf8))
    #expect(response.refusalText == "Không thể trả lời.")
    #expect(response.outputText.isEmpty)
}

@Test
func prefersFinalAnswerPhase() throws {
    let json = """
    {
      "status": "completed",
      "output": [
        {
          "type": "message",
          "phase": "commentary",
          "content": [{ "type": "output_text", "text": "Bản nháp" }]
        },
        {
          "type": "message",
          "phase": "final_answer",
          "content": [{ "type": "output_text", "text": "Câu trả lời" }]
        }
      ]
    }
    """

    let response = try JSONDecoder().decode(ResponseEnvelope.self, from: Data(json.utf8))
    #expect(response.outputText == "Câu trả lời")
}

@Test
func encodesPrivacyAndSafetyFields() throws {
    let request = CreateResponseRequest(
        model: "gpt-5.6-sol",
        input: "한글 trong tiếng Hàn là gì?",
        instructions: "Trả lời bằng tiếng Việt.",
        safetyIdentifier: "device-123",
        reasoning: ReasoningConfiguration(effort: "low")
    )

    let data = try JSONEncoder().encode(request)
    let object = try #require(
        JSONSerialization.jsonObject(with: data) as? [String: Any]
    )

    #expect(object["model"] as? String == "gpt-5.6-sol")
    #expect(object["safety_identifier"] as? String == "device-123")
    #expect(object["store"] as? Bool == false)
    #expect(object["max_output_tokens"] as? Int == 600)
    #expect((object["reasoning"] as? [String: Any])?["effort"] as? String == "low")
}
#endif
