import Foundation
import Combine

/// Một từ đã tra và được người dùng lưu lại cùng câu trả lời của GPT.
struct DictionaryEntry: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    let word: String
    let answer: String
    let savedAt: Date

    /// Dòng đầu tiên có chữ của câu trả lời, dùng làm tóm tắt trong danh sách.
    var summary: String {
        answer
            .split(whereSeparator: \.isNewline)
            .lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? ""
    }
}

/// Từ điển cá nhân: lưu thành một file JSON trên máy, từ mới lưu nằm trên cùng.
@MainActor
final class DictionaryStore: ObservableObject {
    @Published private(set) var entries: [DictionaryEntry] = []
    @Published private(set) var errorMessage: String?

    private let fileURL: URL

    nonisolated static var defaultFileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "com.koreanink.handwriting", isDirectory: true)
            .appendingPathComponent("dictionary.json")
    }

    init(fileURL: URL = DictionaryStore.defaultFileURL) {
        self.fileURL = fileURL
        load()
    }

    func entry(for word: String) -> DictionaryEntry? {
        let key = PromptBuilder.normalizedRecognition(word)
        guard !key.isEmpty else { return nil }
        return entries.first { $0.word == key }
    }

    func contains(_ word: String) -> Bool {
        entry(for: word) != nil
    }

    /// Lưu một từ lên đầu danh sách. Từ đã có thì được thay bằng câu trả lời mới.
    @discardableResult
    func save(word: String, answer: String, date: Date = Date()) -> DictionaryEntry? {
        let key = PromptBuilder.normalizedRecognition(word)
        let cleanAnswer = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, !cleanAnswer.isEmpty else { return nil }

        let entry = DictionaryEntry(id: UUID(), word: key, answer: cleanAnswer, savedAt: date)
        entries.removeAll { $0.word == key }
        entries.insert(entry, at: 0)
        persist()
        return entry
    }

    func remove(id: DictionaryEntry.ID) {
        guard entries.contains(where: { $0.id == id }) else { return }
        entries.removeAll { $0.id == id }
        persist()
    }

    func remove(word: String) {
        if let entry = entry(for: word) {
            remove(id: entry.id)
        }
    }

    /// Lọc theo từ tiếng Hàn hoặc nội dung câu trả lời; chuỗi tìm trống trả về toàn bộ.
    func entries(matching query: String) -> [DictionaryEntry] {
        let needle = PromptBuilder.normalizedRecognition(query)
        guard !needle.isEmpty else { return entries }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        return entries.filter {
            $0.word.range(of: needle, options: options) != nil
                || $0.answer.range(of: needle, options: options) != nil
        }
    }

    func dismissError() {
        errorMessage = nil
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            entries = try JSONDecoder().decode([DictionaryEntry].self, from: Data(contentsOf: fileURL))
        } catch {
            // Giữ lại file hỏng để lần lưu kế tiếp không ghi đè mất dữ liệu cũ.
            let backupURL = fileURL.deletingPathExtension().appendingPathExtension("corrupt.json")
            try? FileManager.default.removeItem(at: backupURL)
            try? FileManager.default.moveItem(at: fileURL, to: backupURL)
            errorMessage = "Không đọc được từ điển đã lưu. File cũ được giữ lại ở \(backupURL.lastPathComponent)."
        }
    }

    private func persist() {
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(entries).write(to: fileURL, options: .atomic)
            errorMessage = nil
        } catch {
            errorMessage = "Không lưu được từ điển: \(error.localizedDescription)"
        }
    }
}
