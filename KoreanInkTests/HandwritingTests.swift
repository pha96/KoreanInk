#if SWIFT_PACKAGE
@testable import KoreanInkCore
#else
@testable import KoreanInk
#endif

import CoreGraphics
import Foundation
import PencilKit
import Testing

@Suite struct KoreanOCRServiceTests {
    @Test(arguments: ["한국어", "안녕하세요", "사랑"])
    func recognizesPrintedKorean(_ text: String) async throws {
        let image = try #require(Fixtures.textImage(text))
        #expect(try await KoreanOCRService().recognize(image) == text)
    }

    @Test func returnsEmptyStringForBlankImage() async throws {
        let image = try #require(Fixtures.textImage(" "))
        #expect(try await KoreanOCRService().recognize(image) == "")
    }

    @Test func stopsWhenTaskIsCancelled() async throws {
        let image = try #require(Fixtures.textImage("한국어"))
        let task = Task {
            try await Task.sleep(nanoseconds: 5_000_000_000)
            return try await KoreanOCRService().recognize(image)
        }
        task.cancel()
        await #expect(throws: CancellationError.self) {
            try await task.value
        }
    }
}

@Suite struct RepeatCollapsingTests {
    @Test func collapsesIdenticalRepeats() {
        #expect(KoreanOCRService.collapseRepeats(in: "사랑 사랑 사랑", count: 3) == "사랑")
        #expect(KoreanOCRService.collapseRepeats(in: "가가 가", count: 3) == "가")
        #expect(KoreanOCRService.collapseRepeats(in: "오늘 날씨 오늘 날씨오늘 날씨", count: 3) == "오늘 날씨")
    }

    @Test func usesMajorityWhenOneRepeatIsMisread() {
        #expect(KoreanOCRService.collapseRepeats(in: "물 물 둘", count: 3) == "물")
    }

    @Test func rejectsInconsistentRepeats() {
        #expect(KoreanOCRService.collapseRepeats(in: "물 둘 몰", count: 3) == nil)
        #expect(KoreanOCRService.collapseRepeats(in: "밥 1", count: 3) == nil)
        #expect(KoreanOCRService.collapseRepeats(in: "", count: 3) == nil)
    }
}

@MainActor
@Suite struct HandwritingRecognitionTests {
    /// Chữ viết to (250 pt mỗi âm tiết) là trường hợp bản cũ sai nhiều nhất: 13/30 từ.
    @Test(arguments: [60, 120, 250] as [CGFloat])
    func recognizesMostStickHandwriting(_ syllableSize: CGFloat) async throws {
        let service = KoreanOCRService()
        var misses: [String] = []
        for word in StickHangul.corpus {
            let drawing = StickHangul.drawing(word, syllableSize: syllableSize)
            let text = try await service.recognize(variants: DrawingRasterizer.makeOCRVariants(from: drawing))
            if text != word { misses.append("\(word)→\(text)") }
        }
        #expect(misses.count <= 7, "Nhận sai: \(misses.joined(separator: ", "))")
    }

    /// Mỗi âm tiết viết trong một ô riêng, như lưới ô của app.
    @Test func recognizesMostWordsWrittenInCells() async throws {
        let service = KoreanOCRService()
        var misses: [String] = []
        for word in StickHangul.corpus {
            let cells = StickHangul.cells(word)
            let text = try await service.recognize(
                line: DrawingRasterizer.makeOCRVariants(from: DrawingRasterizer.composeLine(from: cells)),
                cells: cells.map { DrawingRasterizer.makeOCRVariants(from: $0) }
            )
            if text != word { misses.append("\(word)→\(text)") }
        }
        #expect(misses.count <= 7, "Nhận sai: \(misses.joined(separator: ", "))")
    }

    @Test func composedLineSkipsEmptyCellsAndPacksSyllables() {
        let cells = StickHangul.cells("나무", syllableSize: 100)
        let line = DrawingRasterizer.composeLine(from: [PKDrawing(), cells[0], PKDrawing(), PKDrawing(), cells[1]])

        #expect(line.strokes.count == cells[0].strokes.count + cells[1].strokes.count)
        #expect(abs(line.bounds.minX) < 1)
        // Hai âm tiết nằm sát nhau dù cách nhau mấy ô trống, và không chồng lên nhau.
        let gap = line.bounds.width - cells[0].bounds.width - cells[1].bounds.width
        #expect(gap > 0)
        #expect(gap < 40)
        #expect(DrawingRasterizer.lineBands(of: line).count == 1)
        #expect(DrawingRasterizer.composeLine(from: [PKDrawing(), PKDrawing()]).strokes.isEmpty)
    }

    @Test func variantsNormalizeLineHeightAndRepeatShortWords() throws {
        let variants = DrawingRasterizer.makeOCRVariants(
            from: StickHangul.drawing("물", syllableSize: 300)
        )
        #expect(variants.map(\.repeatCount) == [1, 1, 1, 3, 3])
        // Âm tiết cao 300 pt được thu về khoảng 64 px cộng lề, thay vì 750 px như trước.
        let first = try #require(variants.first)
        #expect((120 ... 200).contains(first.image.height))
        let tiled = try #require(variants.last)
        #expect(tiled.image.width > tiled.image.height * 2)
    }

    @Test func longTextIsNotRepeated() {
        let variants = DrawingRasterizer.makeOCRVariants(
            from: StickHangul.drawing("한국어 사랑 나무", syllableSize: 80)
        )
        #expect(variants.map(\.repeatCount) == [1, 1, 1])
        #expect(DrawingRasterizer.makeOCRVariants(from: PKDrawing()).isEmpty)
    }

    @Test func groupsStrokesIntoLines() {
        let twoLines = PKDrawing(
            strokes: StickHangul.drawing("나무", syllableSize: 100).strokes
                + StickHangul.drawing("바다", syllableSize: 100, origin: CGPoint(x: 40, y: 220)).strokes
        )
        #expect(DrawingRasterizer.lineBands(of: twoLines).count == 2)
        // Patchim nằm tách dưới thân chữ vẫn thuộc cùng một dòng.
        #expect(DrawingRasterizer.lineBands(of: StickHangul.drawing("한국", syllableSize: 100)).count == 1)
        #expect(DrawingRasterizer.lineBands(of: StickHangul.drawing("물", syllableSize: 100)).count == 1)
    }
}

@MainActor
@Suite struct DrawingRasterizerTests {
    @Test func returnsNilForEmptyDrawing() {
        #expect(DrawingRasterizer.makeCGImage(from: PKDrawing()) == nil)
    }

    @Test func rendersDarkInkOnWhiteBackgroundCroppedToStrokes() throws {
        let drawing = Fixtures.handwrittenGaNaDa
        let image = try #require(DrawingRasterizer.makeCGImage(from: drawing, requestedScale: 2, padding: 24))

        let expected = drawing.bounds.insetBy(dx: -24, dy: -24).integral
        #expect(abs(CGFloat(image.width) - expected.width * 2) <= 2)
        #expect(abs(CGFloat(image.height) - expected.height * 2) <= 2)

        let pixels = try #require(PixelGrid(image))
        for (x, y) in [(2, 2), (pixels.width - 3, 2), (2, pixels.height - 3), (pixels.width - 3, pixels.height - 3)] {
            #expect(pixels.brightness(x: x, y: y) > 240, "Góc (\(x), \(y)) phải là nền trắng")
        }
        #expect(pixels.darkPixelCount > 500)
    }

    @Test func capsLongestSideAt2400Pixels() throws {
        let drawing = PKDrawing(strokes: [
            Fixtures.stroke(through: [CGPoint(x: 0, y: 100), CGPoint(x: 3_000, y: 100)])
        ])
        let image = try #require(DrawingRasterizer.makeCGImage(from: drawing))

        #expect(max(image.width, image.height) <= 2_400)
        #expect(max(image.width, image.height) >= 2_300)
    }
}
