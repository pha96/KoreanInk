#if SWIFT_PACKAGE
@testable import KoreanInkCore
#else
@testable import KoreanInk
#endif

import CoreGraphics
import CoreText
import Foundation
import PencilKit

#if canImport(UIKit)
import UIKit
private typealias PlatformColor = UIColor
#else
import AppKit
private typealias PlatformColor = NSColor
#endif

// MARK: - Mạng giả lập

/// Chặn mọi request của `URLSession` tạo từ `StubURLProtocol.makeSession()`.
/// Mỗi test đăng ký phản hồi theo API key riêng nên các test chạy song song không giẫm lên nhau.
final class StubURLProtocol: URLProtocol {
    struct Stub {
        var statusCode = 200
        var headers: [String: String] = [:]
        var body = Data()
        var delay: TimeInterval = 0
        var error: URLError?

        static func json(
            _ text: String,
            statusCode: Int = 200,
            headers: [String: String] = [:],
            delay: TimeInterval = 0
        ) -> Stub {
            Stub(statusCode: statusCode, headers: headers, body: Data(text.utf8), delay: delay)
        }

        static func answer(_ text: String, delay: TimeInterval = 0) -> Stub {
            .json(
                """
                {"status":"completed","output":[{"type":"message","content":[{"type":"output_text","text":"\(text)"}]}]}
                """,
                delay: delay
            )
        }
    }

    struct RecordedRequest {
        let request: URLRequest
        let body: Data
    }

    private static let lock = NSLock()
    private static var stubs: [String: Stub] = [:]
    private static var recorded: [String: [RecordedRequest]] = [:]

    private var isStopped = false

    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    /// Tạo API key ngẫu nhiên dùng làm khóa đăng ký phản hồi giả.
    static func register(_ stub: Stub) -> String {
        let apiKey = "sk-test-\(UUID().uuidString)"
        lock.withLock { stubs["Bearer \(apiKey)"] = stub }
        return apiKey
    }

    static func requests(for apiKey: String) -> [RecordedRequest] {
        lock.withLock { recorded["Bearer \(apiKey)"] ?? [] }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let authorization = request.value(forHTTPHeaderField: "Authorization") ?? ""
        let body = request.httpBody ?? request.httpBodyStream.map(Self.readAll) ?? Data()

        let stub: Stub? = Self.lock.withLock {
            Self.recorded[authorization, default: []].append(RecordedRequest(request: request, body: body))
            return Self.stubs[authorization]
        }

        guard let stub else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }

        DispatchQueue.global().asyncAfter(deadline: .now() + stub.delay) { [self] in
            guard !Self.lock.withLock({ isStopped }) else { return }

            if let error = stub.error {
                client?.urlProtocol(self, didFailWithError: error)
                return
            }
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: stub.statusCode,
                httpVersion: "HTTP/1.1",
                headerFields: stub.headers
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: stub.body)
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {
        Self.lock.withLock { isStopped = true }
    }

    private static func readAll(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4_096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(buffer, count: count)
        }
        return data
    }
}

// MARK: - Chờ trạng thái bất đồng bộ

@MainActor
func waitUntil(timeout: TimeInterval = 30, _ condition: @MainActor () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
        if Date() > deadline { return false }
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
    return true
}

// MARK: - Ảnh và nét vẽ mẫu

enum Fixtures {
    /// Vẽ chữ đen trên nền trắng bằng font hệ thống, dùng làm đầu vào cho OCR.
    static func textImage(_ text: String, fontSize: CGFloat = 96) -> CGImage? {
        let font = CTFontCreateWithName("AppleSDGothicNeo-Regular" as CFString, fontSize, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1)
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
        let bounds = CTLineGetBoundsWithOptions(line, .useOpticalBounds)
        let margin: CGFloat = 40
        let width = Int(bounds.width + margin * 2)
        let height = Int(bounds.height + margin * 2)

        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
            return nil
        }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.textPosition = CGPoint(x: margin - bounds.minX, y: margin - bounds.minY)
        CTLineDraw(line, context)
        return context.makeImage()
    }

    /// Một nét bút đen đi qua các điểm cho trước (tọa độ canvas, gốc trên-trái).
    static func stroke(through points: [CGPoint]) -> PKStroke {
        var controlPoints: [PKStrokePoint] = []
        var time: TimeInterval = 0
        for (start, end) in zip(points, points.dropFirst()) {
            let steps = max(Int(hypot(end.x - start.x, end.y - start.y) / 4), 1)
            for step in 0 ... steps {
                let fraction = CGFloat(step) / CGFloat(steps)
                controlPoints.append(
                    PKStrokePoint(
                        location: CGPoint(
                            x: start.x + (end.x - start.x) * fraction,
                            y: start.y + (end.y - start.y) * fraction
                        ),
                        timeOffset: time,
                        size: CGSize(width: 7, height: 7),
                        opacity: 1,
                        force: 1,
                        azimuth: 0,
                        altitude: .pi / 2
                    )
                )
                time += 0.01
            }
        }
        return PKStroke(
            ink: PKInk(.pen, color: PlatformColor.black),
            path: PKStrokePath(controlPoints: controlPoints, creationDate: Date())
        )
    }

    /// Từ "가나다" viết tay giả lập bằng các nét thẳng. Vision nhận dạng một âm tiết
    /// đơn lẻ kém ổn định hơn nhiều so với một từ, nên fixture dùng ba âm tiết.
    static var handwrittenGaNaDa: PKDrawing {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        func vowelA(_ dx: CGFloat) -> [PKStroke] {
            [
                stroke(through: [point(dx + 130, 20), point(dx + 130, 180)]),
                stroke(through: [point(dx + 130, 100), point(dx + 170, 100)])
            ]
        }
        let ga = [stroke(through: [point(30, 45), point(100, 45), point(60, 150)])] + vowelA(0)
        let na = [stroke(through: [point(235, 40), point(235, 140), point(305, 140)])] + vowelA(200)
        let da = [stroke(through: [point(505, 45), point(435, 45), point(435, 140), point(505, 140)])] + vowelA(400)
        return PKDrawing(strokes: ga + na + da)
    }
}

// MARK: - Chữ viết tay giả lập

/// Bộ "phông nét" tối giản: dựng âm tiết Hangul từ các nét thẳng có rung tay ngẫu nhiên
/// (seed cố định), đủ giống chữ viết tay để đo chất lượng nhận dạng qua đúng đường
/// PencilKit → ảnh → Vision mà app dùng.
enum StickHangul {
    typealias Polyline = [CGPoint]

    /// Các từ chỉ dùng phụ âm/nguyên âm mà bộ phông nét hỗ trợ.
    static let corpus = [
        "가", "나", "다", "물", "한", "눈", "손", "발", "집", "밥",
        "사랑", "나무", "바다", "고기", "모자", "우유", "아기", "한국", "사람", "학교",
        "안녕", "김치", "감사", "친구", "오늘", "서울", "하늘", "어머니", "아버지", "한국어"
    ]

    static func drawing(
        _ text: String,
        syllableSize: CGFloat = 120,
        origin: CGPoint = CGPoint(x: 40, y: 40),
        seed: UInt64 = 7
    ) -> PKDrawing {
        var generator = SeededGenerator(state: seed)
        var strokes: [PKStroke] = []
        var x = origin.x
        for character in text {
            guard character != " " else {
                x += syllableSize * 0.6
                continue
            }
            for polyline in polylines(for: character) {
                let slant: CGFloat = 0.08
                let points = polyline.map { point -> CGPoint in
                    let jitterX = CGFloat.random(in: -0.025 ... 0.025, using: &generator)
                    let jitterY = CGFloat.random(in: -0.025 ... 0.025, using: &generator)
                    return CGPoint(
                        x: x + (point.x + jitterX + (1 - point.y) * slant) * syllableSize,
                        y: origin.y + (point.y + jitterY) * syllableSize
                    )
                }
                strokes.append(Fixtures.stroke(through: points))
            }
            x += syllableSize * 1.22
        }
        return PKDrawing(strokes: strokes)
    }

    /// Mỗi âm tiết viết trong một ô riêng (tọa độ tính từ góc ô), như lưới ô của app.
    static func cells(_ text: String, syllableSize: CGFloat = 120, seed: UInt64 = 7) -> [PKDrawing] {
        text.filter { !$0.isWhitespace }.enumerated().map { index, character in
            drawing(
                String(character),
                syllableSize: syllableSize,
                origin: CGPoint(x: 20, y: 20),
                seed: seed &+ UInt64(index)
            )
        }
    }

    private static func polylines(for character: Character) -> [Polyline] {
        guard let scalar = character.unicodeScalars.first,
              character.unicodeScalars.count == 1,
              (0xAC00 ... 0xD7A3).contains(scalar.value) else {
            preconditionFailure("StickHangul chỉ hỗ trợ âm tiết Hangul dựng sẵn: \(character)")
        }
        let index = Int(scalar.value - 0xAC00)
        let initial = index / 588
        let medial = (index % 588) / 28
        let final = index % 28

        guard let initialShape = initials[initial], let vowel = vowels[medial] else {
            preconditionFailure("StickHangul chưa hỗ trợ âm tiết \(character)")
        }
        let bodyHeight: CGFloat = final == 0 ? 1 : 0.58
        let consonantFrame = vowel.isVertical
            ? CGRect(x: 0.04, y: 0.08, width: 0.46, height: 0.8)
            : CGRect(x: 0.18, y: 0, width: 0.64, height: 0.42)

        var result = place(initialShape, in: consonantFrame) + vowel.lines
        result = place(result, in: CGRect(x: 0, y: 0, width: 1, height: bodyHeight))

        if final != 0 {
            guard let finalShape = finals[final] else {
                preconditionFailure("StickHangul chưa hỗ trợ patchim của \(character)")
            }
            result += place(finalShape, in: CGRect(x: 0.18, y: 0.68, width: 0.64, height: 0.32))
        }
        return result
    }

    private static func place(_ lines: [Polyline], in frame: CGRect) -> [Polyline] {
        lines.map { line in
            line.map { CGPoint(x: frame.minX + $0.x * frame.width, y: frame.minY + $0.y * frame.height) }
        }
    }

    private static func line(_ coordinates: (CGFloat, CGFloat)...) -> Polyline {
        coordinates.map { CGPoint(x: $0.0, y: $0.1) }
    }

    private static let circle: Polyline = (0 ... 14).map { step in
        let angle = CGFloat(step) / 14 * 2 * .pi - .pi / 2
        return CGPoint(x: 0.5 + 0.5 * cos(angle), y: 0.5 + 0.5 * sin(angle))
    }

    private static let giyeok = [line((0, 0), (1, 0), (0.85, 1))]
    private static let nieun = [line((0, 0), (0, 1), (1, 1))]
    private static let digeut = [line((1, 0), (0, 0), (0, 1), (1, 1))]
    private static let rieul = [line((0, 0), (1, 0), (1, 0.5), (0, 0.5), (0, 1), (1, 1))]
    private static let mieum = [line((0, 0), (0, 1)), line((0, 0), (1, 0), (1, 1)), line((0, 1), (1, 1))]
    private static let bieup = [line((0, 0), (0, 1)), line((1, 0), (1, 1)), line((0, 0.5), (1, 0.5)), line((0, 1), (1, 1))]
    private static let siot = [line((0.5, 0), (0, 1)), line((0.5, 0.3), (1, 1))]
    private static let ieung = [circle]
    private static let jieut = [line((0, 0), (1, 0)), line((0.5, 0), (0, 1)), line((0.5, 0.35), (1, 1))]
    private static let chieut = [line((0.5, 0), (0.5, 0.18)), line((0, 0.22), (1, 0.22)), line((0.5, 0.22), (0, 1)), line((0.5, 0.5), (1, 1))]
    private static let hieut = [line((0.3, 0), (0.7, 0)), line((0, 0.25), (1, 0.25))]
        + place([circle], in: CGRect(x: 0.15, y: 0.42, width: 0.7, height: 0.58))

    private static let initials: [Int: [Polyline]] = [
        0: giyeok, 2: nieun, 3: digeut, 5: rieul, 6: mieum, 7: bieup,
        9: siot, 11: ieung, 12: jieut, 14: chieut, 18: hieut
    ]

    private static let finals: [Int: [Polyline]] = [
        1: giyeok, 4: nieun, 7: digeut, 8: rieul, 16: mieum, 17: bieup,
        19: siot, 21: ieung, 22: jieut, 23: chieut, 27: hieut
    ]

    private static let vowels: [Int: (isVertical: Bool, lines: [Polyline])] = [
        0: (true, [line((0.72, 0), (0.72, 1)), line((0.72, 0.5), (0.98, 0.5))]),
        4: (true, [line((0.5, 0.5), (0.8, 0.5)), line((0.8, 0), (0.8, 1))]),
        6: (true, [line((0.5, 0.36), (0.8, 0.36)), line((0.5, 0.62), (0.8, 0.62)), line((0.8, 0), (0.8, 1))]),
        20: (true, [line((0.78, 0), (0.78, 1))]),
        8: (false, [line((0.5, 0.52), (0.5, 0.82)), line((0, 0.82), (1, 0.82))]),
        12: (false, [line((0.36, 0.52), (0.36, 0.82)), line((0.64, 0.52), (0.64, 0.82)), line((0, 0.82), (1, 0.82))]),
        13: (false, [line((0, 0.6), (1, 0.6)), line((0.5, 0.6), (0.5, 1))]),
        17: (false, [line((0, 0.6), (1, 0.6)), line((0.36, 0.6), (0.36, 1)), line((0.64, 0.6), (0.64, 1))]),
        18: (false, [line((0, 0.75), (1, 0.75))])
    ]
}

/// SplitMix64: bộ sinh số giả ngẫu nhiên có seed để fixture lặp lại được.
struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Đọc điểm ảnh RGBA 8-bit của một `CGImage` để kiểm tra nền và mực.
struct PixelGrid {
    let width: Int
    let height: Int
    private let bytes: [UInt8]

    init?(_ image: CGImage) {
        width = image.width
        height = image.height
        var storage = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = storage.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: image.width,
                height: image.height,
                bitsPerComponent: 8,
                bytesPerRow: image.width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else {
                return false
            }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        guard drawn else { return nil }
        bytes = storage
    }

    /// Độ sáng 0...255 của điểm ảnh.
    func brightness(x: Int, y: Int) -> Int {
        let offset = (y * width + x) * 4
        return (Int(bytes[offset]) + Int(bytes[offset + 1]) + Int(bytes[offset + 2])) / 3
    }

    var darkPixelCount: Int {
        var count = 0
        for y in 0 ..< height {
            for x in 0 ..< width where brightness(x: x, y: y) < 80 {
                count += 1
            }
        }
        return count
    }
}
