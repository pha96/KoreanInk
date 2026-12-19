#if SWIFT_PACKAGE
@testable import KoreanInkCore
#else
@testable import KoreanInk
#endif

import Foundation
import Testing

@MainActor
@Suite struct DictionaryStoreTests {
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("com.koreanink.tests.\(UUID().uuidString)", isDirectory: true)

    private var fileURL: URL { directory.appendingPathComponent("dictionary.json") }

    private func makeStore() -> DictionaryStore {
        DictionaryStore(fileURL: fileURL)
    }

    private func cleanUp() {
        try? FileManager.default.removeItem(at: directory)
    }

    @Test func savedWordsSurviveReloadNewestFirst() {
        defer { cleanUp() }

        let store = makeStore()
        #expect(store.entries.isEmpty)

        store.save(word: "물", answer: "Nước (mul)")
        store.save(word: " 사랑 \n", answer: "\nTình yêu (sarang)\nVí dụ: 사랑해요\n")
        #expect(store.errorMessage == nil)

        let reloaded = makeStore()
        #expect(reloaded.entries.map(\.word) == ["사랑", "물"])
        #expect(reloaded.entry(for: "사랑 ")?.answer == "Tình yêu (sarang)\nVí dụ: 사랑해요")
        #expect(reloaded.entry(for: "사랑")?.summary == "Tình yêu (sarang)")
        #expect(reloaded.entries == store.entries)
    }

    @Test func savingSameWordAgainReplacesItAndMovesItToTop() {
        defer { cleanUp() }

        let store = makeStore()
        store.save(word: "물", answer: "cũ")
        store.save(word: "불", answer: "Lửa")
        store.save(word: "물", answer: "Nước")

        #expect(store.entries.map(\.word) == ["물", "불"])
        #expect(store.entry(for: "물")?.answer == "Nước")
    }

    @Test func decomposedHangulMatchesSavedWord() {
        defer { cleanUp() }

        let store = makeStore()
        store.save(word: "한", answer: "Hàn")

        #expect(store.contains("한".decomposedStringWithCanonicalMapping))
        #expect(!store.contains("국"))
        #expect(!store.contains(""))
    }

    @Test func emptyWordOrAnswerIsNotSaved() {
        defer { cleanUp() }

        let store = makeStore()
        #expect(store.save(word: "  ", answer: "Nước") == nil)
        #expect(store.save(word: "물", answer: " \n") == nil)
        #expect(store.entries.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: fileURL.path))
    }

    @Test func removingWordPersists() {
        defer { cleanUp() }

        let store = makeStore()
        store.save(word: "물", answer: "Nước")
        let fire = store.save(word: "불", answer: "Lửa")

        store.remove(word: "물")
        #expect(store.entries.map(\.word) == ["불"])
        #expect(makeStore().entries.map(\.word) == ["불"])

        store.remove(id: fire!.id)
        #expect(makeStore().entries.isEmpty)
    }

    @Test func searchMatchesWordOrAnswerIgnoringCaseAndTones() {
        defer { cleanUp() }

        let store = makeStore()
        store.save(word: "물", answer: "Nước (mul)")
        store.save(word: "사랑", answer: "Tình yêu (sarang)")

        #expect(store.entries(matching: "").count == 2)
        #expect(store.entries(matching: "사").map(\.word) == ["사랑"])
        #expect(store.entries(matching: "NUOC").map(\.word) == ["물"])
        #expect(store.entries(matching: "tinh yeu").map(\.word) == ["사랑"])
        #expect(store.entries(matching: "xyz").isEmpty)
    }

    @Test func corruptFileIsKeptAsideInsteadOfBeingOverwritten() throws {
        defer { cleanUp() }

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: fileURL)

        let store = makeStore()
        #expect(store.entries.isEmpty)
        #expect(store.errorMessage != nil)

        store.save(word: "물", answer: "Nước")
        #expect(store.errorMessage == nil)
        let backup = directory.appendingPathComponent("dictionary.corrupt.json")
        #expect(try String(contentsOf: backup, encoding: .utf8) == "not json")
        #expect(makeStore().entries.map(\.word) == ["물"])
    }
}
