import Foundation

struct CreateResponseRequest: Encodable, Equatable {
    let model: String
    let input: String
    let instructions: String
    let safetyIdentifier: String
    let store: Bool
    let maxOutputTokens: Int
    let reasoning: ReasoningConfiguration?

    init(
        model: String,
        input: String,
        instructions: String,
        safetyIdentifier: String,
        store: Bool = false,
        maxOutputTokens: Int = 600,
        reasoning: ReasoningConfiguration? = nil
    ) {
        self.model = model
        self.input = input
        self.instructions = instructions
        self.safetyIdentifier = safetyIdentifier
        self.store = store
        self.maxOutputTokens = maxOutputTokens
        self.reasoning = reasoning
    }

    enum CodingKeys: String, CodingKey {
        case model
        case input
        case instructions
        case safetyIdentifier = "safety_identifier"
        case store
        case maxOutputTokens = "max_output_tokens"
        case reasoning
    }
}

struct ReasoningConfiguration: Encodable, Equatable {
    let effort: String
}

struct ResponseEnvelope: Decodable, Equatable {
    let status: String?
    let output: [OutputItem]?
    let error: ResponseFailure?
    let incompleteDetails: IncompleteDetails?

    enum CodingKeys: String, CodingKey {
        case status
        case output
        case error
        case incompleteDetails = "incomplete_details"
    }

    var outputText: String {
        let messages = (output ?? []).filter { $0.type == "message" }
        let finalMessages = messages.filter { $0.phase == "final_answer" }
        let nonCommentaryMessages = messages.filter { $0.phase != "commentary" }
        let selectedMessages: [OutputItem]

        if !finalMessages.isEmpty {
            selectedMessages = finalMessages
        } else if !nonCommentaryMessages.isEmpty {
            selectedMessages = nonCommentaryMessages
        } else {
            selectedMessages = messages
        }

        return selectedMessages
            .flatMap { $0.content ?? [] }
            .filter { $0.type == "output_text" }
            .compactMap(\.text)
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var refusalText: String? {
        (output ?? [])
            .flatMap { $0.content ?? [] }
            .first(where: { $0.type == "refusal" })?
            .refusal?
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct OutputItem: Decodable, Equatable {
    let type: String
    let phase: String?
    let content: [ContentItem]?
}

struct ContentItem: Decodable, Equatable {
    let type: String
    let text: String?
    let refusal: String?
}

struct ResponseFailure: Decodable, Equatable {
    let code: String?
    let message: String
}

struct IncompleteDetails: Decodable, Equatable {
    let reason: String?
}

struct APIErrorEnvelope: Decodable, Equatable {
    let error: APIErrorPayload
}

struct APIErrorPayload: Decodable, Equatable {
    let message: String
    let type: String?
    let code: String?
    let param: String?
}
