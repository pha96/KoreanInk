import Foundation

enum PromptBuilder {
    static let responseInstructions = """
    Trả lời trực tiếp bằng tiếng Việt. Với từ hoặc cụm từ tiếng Hàn, hãy nêu nghĩa, cách đọc Latin dễ hiểu và một ví dụ ngắn khi hữu ích. Không lặp lại câu hỏi.
    """

    static func normalizedRecognition(_ rawText: String) -> String {
        rawText
            .precomposedStringWithCanonicalMapping
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func lookupPrompt(for rawText: String) -> String? {
        let text = normalizedRecognition(rawText)
        guard !text.isEmpty else { return nil }
        return "\(text) trong tiếng Hàn là gì?"
    }
}

