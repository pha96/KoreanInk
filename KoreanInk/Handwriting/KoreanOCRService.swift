import Foundation
import CoreGraphics
import Vision

actor KoreanOCRService {
    /// File thực thi dùng làm tiến trình phụ nhận dạng khi Vision trong app hỏng (xem
    /// `OCRWorker`). nil thì chỉ nhận dạng trong tiến trình hiện tại.
    private let workerExecutable: URL?

    init(workerExecutable: URL? = KoreanOCRService.defaultWorkerExecutable) {
        self.workerExecutable = workerExecutable
    }

    /// Chỉ app macOS đã đóng gói mới tự gọi lại chính nó; iPad và `swift test` thì không.
    static var defaultWorkerExecutable: URL? {
        #if os(macOS)
        guard Bundle.main.bundleURL.pathExtension == "app" else { return nil }
        return Bundle.main.executableURL
        #else
        return nil
        #endif
    }

    /// Nhận dạng các ô viết, mỗi ô một âm tiết. `line` là ảnh của các ô đã ghép thành một
    /// dòng, `cells` là ảnh từng ô có nét. Kết quả cả dòng được dùng khi số âm tiết khớp số ô
    /// (Vision có ngữ cảnh của cả từ); nếu không thì đọc lại từng ô rồi nối lại.
    func recognize(line: [OCRVariant], cells: [[OCRVariant]]) async throws -> String {
        let expected = cells.count
        let whole = try await recognize(variants: line, expectedCount: expected)
        guard expected > 1, whole.count != expected else { return whole }

        var perCell = ""
        for variants in cells {
            perCell += try await recognize(variants: variants, expectedCount: 1)
        }
        return abs(perCell.count - expected) < abs(whole.count - expected) ? perCell : whole
    }

    /// Nhận dạng trên nhiều phiên bản ảnh của cùng một nét viết và chọn kết quả được
    /// nhiều phiên bản đồng thuận nhất. Hòa phiếu thì ưu tiên phiên bản đứng trước.
    /// Khi biết trước số âm tiết (`expectedCount`), khoảng trắng bị bỏ và kết quả đúng
    /// số âm tiết được nhân đôi phiếu.
    func recognize(variants: [OCRVariant], expectedCount: Int? = nil) async throws -> String {
        var votes: [String: Double] = [:]
        var order: [String] = []

        for variant in variants {
            try Task.checkCancellation()
            guard var text = try await reading(of: variant), !text.isEmpty else { continue }
            var weight = variant.repeatCount > 1 ? 1.5 : 1
            if let expectedCount {
                text.removeAll(where: \.isWhitespace)
                if text.count == expectedCount { weight *= 2 }
            }
            if votes[text] == nil { order.append(text) }
            // Phiên bản lặp cho Vision nhiều ngữ cảnh hơn nên đáng tin hơn ảnh đơn.
            votes[text, default: 0] += weight
        }

        var best = ""
        var bestScore = 0.0
        for text in order where votes[text, default: 0] > bestScore {
            best = text
            bestScore = votes[text, default: 0]
        }
        return best
    }

    func reading(of variant: OCRVariant) async throws -> String? {
        let text = try await recognize(variant.image)
        guard variant.repeatCount > 1 else { return text }
        return Self.collapseRepeats(in: text, count: variant.repeatCount)
    }

    /// "사랑 사랑 사랑" → "사랑". Trả về nil khi các lần lặp không đủ thống nhất.
    static func collapseRepeats(in text: String, count: Int) -> String? {
        let tokens = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard count > 1, !tokens.isEmpty else { return nil }

        let compact = tokens.joined()
        if compact.count % count == 0 {
            let unitLength = compact.count / count
            let unit = String(compact.prefix(unitLength))
            if String(repeating: unit, count: count) == compact {
                // Lấy lại đoạn đầu của chuỗi gốc để giữ khoảng trắng giữa các từ.
                var taken = 0
                var prefix = ""
                for character in tokens.joined(separator: " ") {
                    if taken == unitLength { break }
                    prefix.append(character)
                    if !character.isWhitespace { taken += 1 }
                }
                return prefix.trimmingCharacters(in: .whitespaces)
            }
        }

        // Một lần lặp bị đọc sai: lấy theo đa số.
        if tokens.count == count {
            let counts = Dictionary(tokens.map { ($0, 1) }, uniquingKeysWith: +)
            if let (token, occurrences) = counts.max(by: { $0.value < $1.value }),
               occurrences * 2 > count {
                return token
            }
        }
        return nil
    }

    /// Vision chạy đồng bộ và tự chờ các hàng đợi nội bộ của nó. Gọi thẳng từ luồng của
    /// Swift Concurrency có thể làm cạn luồng và treo khi nhiều yêu cầu chạy cùng lúc, nên
    /// mọi yêu cầu được xếp tuần tự trên một hàng đợi riêng.
    private static let visionQueue = DispatchQueue(label: "com.koreanink.vision-ocr", qos: .userInitiated)

    func recognize(_ image: CGImage) async throws -> String {
        try Task.checkCancellation()
        let text: String = try await withCheckedThrowingContinuation { continuation in
            Self.visionQueue.async { [workerExecutable] in
                continuation.resume(with: Result { try Self.recognizeOnVisionQueue(image, worker: workerExecutable) })
            }
        }
        try Task.checkCancellation()
        return text
    }

    /// Trạng thái dùng chung, chỉ đọc/ghi trên `visionQueue`.
    private final class VisionState: @unchecked Sendable {
        var inProcessFailed = false
        #if os(macOS)
        var workers: [URL: OCRWorkerClient] = [:]
        #endif
    }

    private static let state = VisionState()

    private static func recognizeOnVisionQueue(_ image: CGImage, worker: URL?) throws -> String {
        #if os(macOS)
        if let worker {
            if !state.inProcessFailed {
                do {
                    return try performRecognition(image)
                } catch let error as KoreanOCRError {
                    throw error
                } catch {
                    // Vision trong tiến trình này không tự hồi phục sau khi cache model bị
                    // hệ thống dọn; từ giờ nhận dạng qua tiến trình phụ.
                    state.inProcessFailed = true
                }
            }
            let client = state.workers[worker] ?? OCRWorkerClient(executable: worker)
            state.workers[worker] = client
            do {
                return try client.recognize(image)
            } catch {
                throw KoreanOCRError.recognitionFailed(String(describing: error))
            }
        }
        #endif
        do {
            return try performRecognition(image)
        } catch let error as KoreanOCRError {
            throw error
        } catch {
            throw KoreanOCRError.recognitionFailed(String(describing: error))
        }
    }

    static func performRecognition(_ image: CGImage) throws -> String {
        let request = VNRecognizeTextRequest()
        request.revision = VNRecognizeTextRequestRevision3
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["ko-KR"]
        request.automaticallyDetectsLanguage = false
        request.usesLanguageCorrection = true

        let supportedLanguages = try request.supportedRecognitionLanguages()
        guard supportedLanguages.contains("ko-KR") else {
            throw KoreanOCRError.unsupportedLanguage
        }

        let handler = VNImageRequestHandler(
            cgImage: image,
            orientation: .up,
            options: [:]
        )
        try handler.perform([request])

        let observations = (request.results ?? []).sorted { left, right in
            let verticalDistance = left.boundingBox.midY - right.boundingBox.midY
            if abs(verticalDistance) > 0.03 {
                return verticalDistance > 0
            }
            return left.boundingBox.minX < right.boundingBox.minX
        }

        return observations
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
    }
}

enum KoreanOCRError: LocalizedError {
    case unsupportedLanguage
    case recognitionFailed(String)

    var errorDescription: String? {
        switch self {
        case let .recognitionFailed(reason):
            return "Vision không nhận dạng được. Hãy thoát hẳn app rồi mở lại. (\(reason))"
        case .unsupportedLanguage:
            return "Thiết bị này chưa hỗ trợ nhận dạng tiếng Hàn bằng Vision."
        }
    }
}
