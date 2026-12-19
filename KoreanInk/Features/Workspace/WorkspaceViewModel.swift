import Foundation
import Combine
import PencilKit

struct QueryConfiguration: Sendable, Equatable {
    let apiKey: String
    let model: String
    let safetyIdentifier: String
    let autoSubmit: Bool
}

@MainActor
final class WorkspaceViewModel: ObservableObject {
    @Published var recognizedText = ""
    @Published private(set) var submittedPrompt = ""
    /// Từ (đã chuẩn hóa) của câu hỏi đang hiển thị; dùng làm khóa khi lưu vào từ điển.
    @Published private(set) var submittedText = ""
    @Published private(set) var answer = ""
    @Published private(set) var errorMessage: String?
    @Published private(set) var isRecognizing = false
    @Published private(set) var isQuerying = false

    private let ocrService: KoreanOCRService
    private let openAIClient: OpenAIClient

    private var recognitionTask: Task<Void, Never>?
    private var queryTask: Task<Void, Never>?
    private var recognitionGeneration = 0
    private var queryGeneration = 0
    private var lastAutomaticallySubmittedText = ""

    init(
        ocrService: KoreanOCRService = KoreanOCRService(),
        openAIClient: OpenAIClient = OpenAIClient()
    ) {
        self.ocrService = ocrService
        self.openAIClient = openAIClient
    }

    /// `cells` là nét viết của từng ô theo thứ tự, mỗi ô một âm tiết; ô trống được bỏ qua.
    func drawingChanged(_ cells: [PKDrawing], configuration: QueryConfiguration) {
        scheduleRecognition(
            cells,
            configuration: configuration,
            delayNanoseconds: 850_000_000,
            reportEmptyResult: false
        )
    }

    func recognizeNow(_ cells: [PKDrawing], configuration: QueryConfiguration) {
        scheduleRecognition(
            cells,
            configuration: configuration,
            delayNanoseconds: 0,
            reportEmptyResult: true
        )
    }

    func submitCurrentText(configuration: QueryConfiguration) {
        invalidateRecognition()
        lastAutomaticallySubmittedText = ""
        guard let prompt = PromptBuilder.lookupPrompt(for: recognizedText) else {
            errorMessage = "Chưa có chữ để gửi."
            return
        }
        startQuery(
            text: PromptBuilder.normalizedRecognition(recognizedText),
            prompt: prompt,
            configuration: configuration
        )
    }

    func userEditedRecognizedText(_ text: String) {
        guard text != recognizedText else { return }
        invalidateRecognition()
        recognizedText = text
        lastAutomaticallySubmittedText = ""
        invalidateQuery(clearOutput: true)
        errorMessage = nil
    }

    func configurationChanged() {
        invalidateRecognition()
        invalidateQuery(clearOutput: true)
        lastAutomaticallySubmittedText = ""
        errorMessage = nil
    }

    func clear() {
        recognitionGeneration &+= 1
        queryGeneration &+= 1
        recognitionTask?.cancel()
        queryTask?.cancel()
        recognitionTask = nil
        queryTask = nil
        isRecognizing = false
        isQuerying = false
        recognizedText = ""
        submittedPrompt = ""
        submittedText = ""
        answer = ""
        errorMessage = nil
        lastAutomaticallySubmittedText = ""
    }

    func dismissError() {
        errorMessage = nil
    }

    private func scheduleRecognition(
        _ cells: [PKDrawing],
        configuration: QueryConfiguration,
        delayNanoseconds: UInt64,
        reportEmptyResult: Bool
    ) {
        recognitionGeneration &+= 1
        let generation = recognitionGeneration
        recognitionTask?.cancel()
        invalidateQuery(clearOutput: true)
        lastAutomaticallySubmittedText = ""
        isRecognizing = false
        errorMessage = nil

        let filledCells = cells.filter { !$0.strokes.isEmpty }
        guard !filledCells.isEmpty else {
            recognizedText = ""
            lastAutomaticallySubmittedText = ""
            if reportEmptyResult {
                errorMessage = "Khung viết đang trống."
            }
            return
        }

        recognitionTask = Task { [weak self] in
            guard let self else { return }

            if delayNanoseconds > 0 {
                do {
                    try await Task.sleep(nanoseconds: delayNanoseconds)
                } catch {
                    return
                }
            }

            guard !Task.isCancelled,
                  generation == self.recognitionGeneration else {
                return
            }

            let lineVariants = DrawingRasterizer.makeOCRVariants(
                from: DrawingRasterizer.composeLine(from: filledCells)
            )
            let cellVariants = filledCells.map { DrawingRasterizer.makeOCRVariants(from: $0) }
            guard !lineVariants.isEmpty else {
                if reportEmptyResult {
                    self.errorMessage = "Không thể tạo ảnh từ nét viết. Hãy xóa và thử lại."
                }
                return
            }

            self.isRecognizing = true
            defer {
                if generation == self.recognitionGeneration {
                    self.isRecognizing = false
                }
            }

            do {
                let result = try await self.ocrService.recognize(line: lineVariants, cells: cellVariants)
                guard !Task.isCancelled,
                      generation == self.recognitionGeneration else {
                    return
                }

                let normalized = PromptBuilder.normalizedRecognition(result)
                if normalized != self.recognizedText {
                    self.invalidateQuery(clearOutput: true)
                }
                self.recognizedText = normalized

                guard !normalized.isEmpty else {
                    if reportEmptyResult {
                        self.errorMessage = "Chưa nhận dạng được chữ. Hãy viết lớn và rõ hơn."
                    }
                    return
                }

                guard configuration.autoSubmit,
                      normalized != self.lastAutomaticallySubmittedText,
                      let prompt = PromptBuilder.lookupPrompt(for: normalized) else {
                    return
                }

                do {
                    try await Task.sleep(nanoseconds: 400_000_000)
                } catch {
                    return
                }

                guard !Task.isCancelled,
                      generation == self.recognitionGeneration else {
                    return
                }

                self.lastAutomaticallySubmittedText = normalized
                self.startQuery(
                    text: normalized,
                    prompt: prompt,
                    configuration: configuration,
                    automaticallySubmittedText: normalized
                )
            } catch is CancellationError {
                return
            } catch {
                guard generation == self.recognitionGeneration else { return }
                self.errorMessage = error.localizedDescription
            }
        }
    }

    private func startQuery(
        text: String,
        prompt: String,
        configuration: QueryConfiguration,
        automaticallySubmittedText: String? = nil
    ) {
        queryGeneration &+= 1
        let generation = queryGeneration
        queryTask?.cancel()
        submittedPrompt = prompt
        submittedText = text
        answer = ""
        errorMessage = nil
        isQuerying = true

        queryTask = Task { [weak self] in
            guard let self else { return }
            do {
                let response = try await self.openAIClient.answer(
                    prompt: prompt,
                    model: configuration.model,
                    apiKey: configuration.apiKey,
                    safetyIdentifier: configuration.safetyIdentifier
                )
                guard !Task.isCancelled,
                      generation == self.queryGeneration else {
                    return
                }
                self.answer = response
            } catch is CancellationError {
                return
            } catch {
                guard generation == self.queryGeneration else { return }
                if let automaticallySubmittedText,
                   self.lastAutomaticallySubmittedText == automaticallySubmittedText {
                    self.lastAutomaticallySubmittedText = ""
                }
                self.errorMessage = error.localizedDescription
            }

            if generation == self.queryGeneration {
                self.isQuerying = false
            }
        }
    }

    private func invalidateQuery(clearOutput: Bool) {
        queryGeneration &+= 1
        queryTask?.cancel()
        queryTask = nil
        isQuerying = false
        if clearOutput {
            submittedPrompt = ""
            submittedText = ""
            answer = ""
        }
    }

    private func invalidateRecognition() {
        recognitionGeneration &+= 1
        recognitionTask?.cancel()
        recognitionTask = nil
        isRecognizing = false
    }
}
