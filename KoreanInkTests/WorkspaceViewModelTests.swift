#if SWIFT_PACKAGE
@testable import KoreanInkCore
#else
@testable import KoreanInk
#endif

import Foundation
import PencilKit
import Testing

@MainActor
@Suite struct WorkspaceViewModelTests {
    private let viewModel = WorkspaceViewModel(
        openAIClient: OpenAIClient(session: StubURLProtocol.makeSession())
    )

    private func configuration(apiKey: String, autoSubmit: Bool = true) -> QueryConfiguration {
        QueryConfiguration(apiKey: apiKey, model: "gpt-5.6-sol", safetyIdentifier: "id", autoSubmit: autoSubmit)
    }

    @Test func submittingEditedTextShowsAnswer() async {
        let apiKey = StubURLProtocol.register(.answer("Nước"))

        viewModel.userEditedRecognizedText(" 물 ")
        viewModel.submitCurrentText(configuration: configuration(apiKey: apiKey))
        #expect(viewModel.isQuerying)
        #expect(viewModel.submittedPrompt == "물 trong tiếng Hàn là gì?")
        #expect(viewModel.submittedText == "물")

        #expect(await waitUntil { !viewModel.isQuerying })
        #expect(viewModel.answer == "Nước")
        #expect(viewModel.errorMessage == nil)
    }

    @Test func submittingWithoutTextReportsError() {
        viewModel.submitCurrentText(configuration: configuration(apiKey: "sk-unused"))

        #expect(viewModel.errorMessage == "Chưa có chữ để gửi.")
        #expect(!viewModel.isQuerying)

        viewModel.dismissError()
        #expect(viewModel.errorMessage == nil)
    }

    @Test func serverErrorIsShownAndQueryStops() async {
        let apiKey = StubURLProtocol.register(
            .json(#"{"error":{"message":"Incorrect API key provided"}}"#, statusCode: 401)
        )

        viewModel.userEditedRecognizedText("물")
        viewModel.submitCurrentText(configuration: configuration(apiKey: apiKey))

        #expect(await waitUntil { !viewModel.isQuerying })
        #expect(viewModel.answer.isEmpty)
        #expect(viewModel.errorMessage?.contains("OpenAI trả về lỗi 401") == true)
    }

    @Test func missingKeyIsReportedWithoutNetwork() async {
        viewModel.userEditedRecognizedText("물")
        viewModel.submitCurrentText(configuration: configuration(apiKey: ""))

        #expect(await waitUntil { !viewModel.isQuerying })
        #expect(viewModel.errorMessage == "Chưa có API key. Hãy mở Cài đặt để thêm khóa OpenAI.")
    }

    @Test func clearDiscardsAnswerOfRunningQuery() async throws {
        let apiKey = StubURLProtocol.register(.answer("Nước", delay: 0.3))

        viewModel.userEditedRecognizedText("물")
        viewModel.submitCurrentText(configuration: configuration(apiKey: apiKey))
        viewModel.clear()

        #expect(!viewModel.isQuerying)
        #expect(viewModel.recognizedText.isEmpty)
        #expect(viewModel.submittedPrompt.isEmpty)

        try await Task.sleep(nanoseconds: 600_000_000)
        #expect(viewModel.answer.isEmpty)
        #expect(viewModel.errorMessage == nil)
    }

    @Test func editingTextDiscardsPreviousAnswer() async {
        let apiKey = StubURLProtocol.register(.answer("Nước"))

        viewModel.userEditedRecognizedText("물")
        viewModel.submitCurrentText(configuration: configuration(apiKey: apiKey))
        #expect(await waitUntil { !viewModel.answer.isEmpty })

        viewModel.userEditedRecognizedText("불")
        #expect(viewModel.answer.isEmpty)
        #expect(viewModel.submittedPrompt.isEmpty)
        #expect(viewModel.submittedText.isEmpty)
        #expect(viewModel.recognizedText == "불")
    }

    @Test func newerSubmissionWinsOverSlowerOlderOne() async throws {
        let slowKey = StubURLProtocol.register(.answer("cũ", delay: 0.4))
        let fastKey = StubURLProtocol.register(.answer("mới"))

        viewModel.userEditedRecognizedText("물")
        viewModel.submitCurrentText(configuration: configuration(apiKey: slowKey))
        viewModel.submitCurrentText(configuration: configuration(apiKey: fastKey))

        #expect(await waitUntil { viewModel.answer == "mới" })
        try await Task.sleep(nanoseconds: 700_000_000)
        #expect(viewModel.answer == "mới")
        #expect(!viewModel.isQuerying)
    }

    @Test func recognizingEmptyCanvasReportsError() {
        viewModel.recognizeNow([PKDrawing(), PKDrawing()], configuration: configuration(apiKey: "sk-unused"))

        #expect(viewModel.errorMessage == "Khung viết đang trống.")
        #expect(!viewModel.isRecognizing)
    }

    @Test func emptyCanvasChangeClearsTextSilently() {
        viewModel.userEditedRecognizedText("물")
        viewModel.drawingChanged([PKDrawing()], configuration: configuration(apiKey: "sk-unused"))

        #expect(viewModel.recognizedText.isEmpty)
        #expect(viewModel.errorMessage == nil)
    }

    @Test func handwritingIsRecognizedAndSubmittedAutomatically() async {
        let apiKey = StubURLProtocol.register(.answer("Ba âm tiết đầu bảng chữ cái"))

        viewModel.recognizeNow(StickHangul.cells("한국어"), configuration: configuration(apiKey: apiKey))

        #expect(await waitUntil { !viewModel.answer.isEmpty || viewModel.errorMessage != nil })
        #expect(viewModel.recognizedText == "한국어")
        #expect(viewModel.submittedPrompt == "한국어 trong tiếng Hàn là gì?")
        #expect(viewModel.submittedText == "한국어")
        #expect(viewModel.answer == "Ba âm tiết đầu bảng chữ cái")
        #expect(viewModel.errorMessage == nil)
        #expect(StubURLProtocol.requests(for: apiKey).count == 1)
    }

    @Test func handwritingIsNotSubmittedWhenAutoSubmitIsOff() async throws {
        let apiKey = StubURLProtocol.register(.answer("không được gọi"))

        viewModel.recognizeNow(
            StickHangul.cells("한국어"),
            configuration: configuration(apiKey: apiKey, autoSubmit: false)
        )

        #expect(await waitUntil { !viewModel.recognizedText.isEmpty || viewModel.errorMessage != nil })
        try await Task.sleep(nanoseconds: 700_000_000)
        #expect(viewModel.recognizedText == "한국어")
        #expect(viewModel.answer.isEmpty)
        #expect(StubURLProtocol.requests(for: apiKey).isEmpty)
    }

    @Test func emptyCellsAreSkipped() async {
        let cells = StickHangul.cells("나무")
        viewModel.recognizeNow(
            [PKDrawing(), cells[0], PKDrawing(), cells[1], PKDrawing()],
            configuration: configuration(apiKey: "sk-unused", autoSubmit: false)
        )

        #expect(await waitUntil { !viewModel.recognizedText.isEmpty || viewModel.errorMessage != nil })
        #expect(viewModel.recognizedText == "나무")
        #expect(viewModel.errorMessage == nil)
    }
}
