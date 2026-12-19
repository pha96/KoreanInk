#if SWIFT_PACKAGE
@testable import KoreanInkCore
#else
@testable import KoreanInk
#endif

import Foundation
import Testing

@Suite struct OpenAIClientTests {
    private let client = OpenAIClient(session: StubURLProtocol.makeSession())

    private func failure(
        apiKey: String,
        model: String = "gpt-5.6-sol"
    ) async -> Error? {
        do {
            _ = try await client.answer(prompt: "물 trong tiếng Hàn là gì?", model: model, apiKey: apiKey, safetyIdentifier: "id")
            return nil
        } catch {
            return error
        }
    }

    @Test func sendsResponsesRequestAndReturnsText() async throws {
        let apiKey = StubURLProtocol.register(.answer("Nước"))

        let answer = try await client.answer(
            prompt: "물 trong tiếng Hàn là gì?",
            model: "  gpt-5.6-sol ",
            apiKey: " \(apiKey)\n",
            safetyIdentifier: "user-123"
        )
        #expect(answer == "Nước")

        let recorded = StubURLProtocol.requests(for: apiKey)
        #expect(recorded.count == 1)
        let request = try #require(recorded.first)
        #expect(request.request.url?.absoluteString == "https://api.openai.com/v1/responses")
        #expect(request.request.httpMethod == "POST")
        #expect(request.request.value(forHTTPHeaderField: "Content-Type") == "application/json")

        let body = try #require(JSONSerialization.jsonObject(with: request.body) as? [String: Any])
        #expect(body["model"] as? String == "gpt-5.6-sol")
        #expect(body["input"] as? String == "물 trong tiếng Hàn là gì?")
        #expect(body["instructions"] as? String == PromptBuilder.responseInstructions)
        #expect(body["safety_identifier"] as? String == "user-123")
        #expect(body["store"] as? Bool == false)
        #expect((body["reasoning"] as? [String: Any])?["effort"] as? String == "low")
    }

    @Test func omitsReasoningForOtherModelFamilies() async throws {
        let apiKey = StubURLProtocol.register(.answer("ok"))
        _ = try await client.answer(prompt: "p", model: "gpt-4.1", apiKey: apiKey, safetyIdentifier: "id")

        let request = try #require(StubURLProtocol.requests(for: apiKey).first)
        let body = try #require(JSONSerialization.jsonObject(with: request.body) as? [String: Any])
        #expect(body["reasoning"] == nil)
    }

    @Test func rejectsMissingKeyAndModelBeforeAnyRequest() async {
        guard case .missingAPIKey? = await failure(apiKey: "  \n") as? OpenAIClientError else {
            Issue.record("Thiếu key phải báo missingAPIKey")
            return
        }

        let apiKey = StubURLProtocol.register(.answer("không được gọi"))
        guard case .missingModel? = await failure(apiKey: apiKey, model: " ") as? OpenAIClientError else {
            Issue.record("Thiếu model phải báo missingModel")
            return
        }
        #expect(StubURLProtocol.requests(for: apiKey).isEmpty)
    }

    @Test func reportsServerErrorWithRequestID() async {
        let apiKey = StubURLProtocol.register(
            .json(
                #"{"error":{"message":"Incorrect API key provided","type":"invalid_request_error","code":"invalid_api_key","param":null}}"#,
                statusCode: 401,
                headers: ["x-request-id": "req_123"]
            )
        )

        let error = await failure(apiKey: apiKey)
        guard case let .server(statusCode, message, code, requestID)? = error as? OpenAIClientError else {
            Issue.record("Sai loại lỗi: \(String(describing: error))")
            return
        }
        #expect(statusCode == 401)
        #expect(message == "Incorrect API key provided")
        #expect(code == "invalid_api_key")
        #expect(requestID == "req_123")
        #expect(error?.localizedDescription == "OpenAI trả về lỗi 401: Incorrect API key provided (mã yêu cầu: req_123)")
    }

    @Test func reportsServerErrorWithoutJSONBody() async {
        let apiKey = StubURLProtocol.register(.json("<html>Bad Gateway</html>", statusCode: 502))

        guard case let .server(statusCode, _, code, requestID)? = await failure(apiKey: apiKey) as? OpenAIClientError else {
            Issue.record("Lỗi 502 phải thành .server")
            return
        }
        #expect(statusCode == 502)
        #expect(code == nil)
        #expect(requestID == nil)
    }

    @Test func reportsIncompleteResponse() async {
        let apiKey = StubURLProtocol.register(
            .json(#"{"status":"incomplete","incomplete_details":{"reason":"max_output_tokens"},"output":[]}"#)
        )

        guard case let .incomplete(reason, _)? = await failure(apiKey: apiKey) as? OpenAIClientError else {
            Issue.record("Phải báo .incomplete")
            return
        }
        #expect(reason == "max_output_tokens")
    }

    @Test func reportsUnexpectedStatus() async {
        let apiKey = StubURLProtocol.register(.json(#"{"status":"queued","output":[]}"#))

        guard case let .unexpectedStatus(status, _)? = await failure(apiKey: apiKey) as? OpenAIClientError else {
            Issue.record("Phải báo .unexpectedStatus")
            return
        }
        #expect(status == "queued")
    }

    @Test func reportsFailureEmbeddedInSuccessfulResponse() async {
        let apiKey = StubURLProtocol.register(
            .json(#"{"status":"failed","error":{"code":"server_error","message":"Model quá tải"}}"#)
        )

        guard case let .server(statusCode, message, code, _)? = await failure(apiKey: apiKey) as? OpenAIClientError else {
            Issue.record("Phải báo .server")
            return
        }
        #expect(statusCode == 200)
        #expect(message == "Model quá tải")
        #expect(code == "server_error")
    }

    @Test func reportsRefusal() async {
        let apiKey = StubURLProtocol.register(
            .json(#"{"status":"completed","output":[{"type":"message","content":[{"type":"refusal","refusal":"Tôi không thể hỗ trợ."}]}]}"#)
        )

        guard case let .refusal(message)? = await failure(apiKey: apiKey) as? OpenAIClientError else {
            Issue.record("Phải báo .refusal")
            return
        }
        #expect(message == "Tôi không thể hỗ trợ.")
    }

    @Test func reportsEmptyOutput() async {
        let apiKey = StubURLProtocol.register(
            .json(#"{"status":"completed","output":[]}"#, headers: ["x-request-id": "req_empty"])
        )

        guard case let .emptyOutput(requestID)? = await failure(apiKey: apiKey) as? OpenAIClientError else {
            Issue.record("Phải báo .emptyOutput")
            return
        }
        #expect(requestID == "req_empty")
    }

    @Test func reportsUnreadablePayload() async {
        let apiKey = StubURLProtocol.register(.json("không phải JSON"))

        guard case .invalidPayload? = await failure(apiKey: apiKey) as? OpenAIClientError else {
            Issue.record("Phải báo .invalidPayload")
            return
        }
    }

    @Test func mapsCancelledTransportToCancellationError() async {
        let apiKey = StubURLProtocol.register(.init(error: URLError(.cancelled)))
        #expect(await failure(apiKey: apiKey) is CancellationError)
    }

    @Test func passesThroughNetworkErrors() async {
        let apiKey = StubURLProtocol.register(.init(error: URLError(.notConnectedToInternet)))
        #expect((await failure(apiKey: apiKey) as? URLError)?.code == .notConnectedToInternet)
    }
}
