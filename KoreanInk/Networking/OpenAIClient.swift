import Foundation

struct OpenAIClient {
    private let session: URLSession
    private let endpoint = URL(string: "https://api.openai.com/v1/responses")!
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(session: URLSession = .shared) {
        self.session = session
    }

    func answer(
        prompt: String,
        model: String,
        apiKey: String,
        safetyIdentifier: String
    ) async throws -> String {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedKey.isEmpty else {
            throw OpenAIClientError.missingAPIKey
        }
        guard !trimmedModel.isEmpty else {
            throw OpenAIClientError.missingModel
        }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 90
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try encoder.encode(
            CreateResponseRequest(
                model: trimmedModel,
                input: prompt,
                instructions: PromptBuilder.responseInstructions,
                safetyIdentifier: safetyIdentifier,
                reasoning: trimmedModel.hasPrefix("gpt-5.6")
                    ? ReasoningConfiguration(effort: "low")
                    : nil
            )
        )

        do {
            let (data, response) = try await session.data(for: request)
            try Task.checkCancellation()

            guard let httpResponse = response as? HTTPURLResponse else {
                throw OpenAIClientError.invalidResponse
            }

            let requestID = httpResponse.value(forHTTPHeaderField: "x-request-id")
            guard (200 ... 299).contains(httpResponse.statusCode) else {
                let payload = try? decoder.decode(APIErrorEnvelope.self, from: data)
                throw OpenAIClientError.server(
                    statusCode: httpResponse.statusCode,
                    message: payload?.error.message ?? HTTPURLResponse.localizedString(forStatusCode: httpResponse.statusCode),
                    code: payload?.error.code,
                    requestID: requestID
                )
            }

            let envelope: ResponseEnvelope
            do {
                envelope = try decoder.decode(ResponseEnvelope.self, from: data)
            } catch {
                throw OpenAIClientError.invalidPayload
            }

            if let failure = envelope.error {
                throw OpenAIClientError.server(
                    statusCode: httpResponse.statusCode,
                    message: failure.message,
                    code: failure.code,
                    requestID: requestID
                )
            }

            switch envelope.status {
            case nil, "completed":
                break
            case "incomplete":
                throw OpenAIClientError.incomplete(
                    reason: envelope.incompleteDetails?.reason,
                    requestID: requestID
                )
            case let status?:
                throw OpenAIClientError.unexpectedStatus(
                    status: status,
                    requestID: requestID
                )
            }

            if let refusal = envelope.refusalText, !refusal.isEmpty {
                throw OpenAIClientError.refusal(refusal)
            }

            guard !envelope.outputText.isEmpty else {
                throw OpenAIClientError.emptyOutput(requestID: requestID)
            }

            return envelope.outputText
        } catch is CancellationError {
            throw CancellationError()
        } catch let urlError as URLError where urlError.code == .cancelled {
            throw CancellationError()
        }
    }
}

enum OpenAIClientError: LocalizedError {
    case missingAPIKey
    case missingModel
    case invalidResponse
    case invalidPayload
    case server(statusCode: Int, message: String, code: String?, requestID: String?)
    case incomplete(reason: String?, requestID: String?)
    case unexpectedStatus(status: String, requestID: String?)
    case refusal(String)
    case emptyOutput(requestID: String?)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Chưa có API key. Hãy mở Cài đặt để thêm khóa OpenAI."
        case .missingModel:
            return "Tên model đang trống."
        case .invalidResponse:
            return "Phản hồi từ máy chủ không hợp lệ."
        case .invalidPayload:
            return "Không thể đọc phản hồi từ OpenAI."
        case let .server(statusCode, message, _, requestID):
            let reference = requestID.map { " (mã yêu cầu: \($0))" } ?? ""
            return "OpenAI trả về lỗi \(statusCode): \(message)\(reference)"
        case let .incomplete(reason, requestID):
            let detail = reason.map { ": \($0)" } ?? ""
            let reference = requestID.map { " (mã yêu cầu: \($0))" } ?? ""
            return "Phản hồi chưa hoàn tất\(detail)\(reference)"
        case let .unexpectedStatus(status, requestID):
            let reference = requestID.map { " (mã yêu cầu: \($0))" } ?? ""
            return "OpenAI trả về trạng thái không hoàn tất: \(status).\(reference)"
        case let .refusal(message):
            return message
        case let .emptyOutput(requestID):
            let reference = requestID.map { " (mã yêu cầu: \($0))" } ?? ""
            return "OpenAI không trả về nội dung văn bản.\(reference)"
        }
    }
}
