#if SWIFT_PACKAGE
@testable import KoreanInkCore
#else
@testable import KoreanInk
#endif

import CoreGraphics
import Foundation
import PencilKit
import Testing

@Suite struct InkStrokeBuilderTests {
    @Test func widthFollowsPressure() {
        let base = InkStrokeBuilder.baseWidth
        #expect(InkStrokeBuilder.width(forPressure: nil) == base)
        #expect(InkStrokeBuilder.width(forPressure: 0.1) < base)
        #expect(InkStrokeBuilder.width(forPressure: 1) > base)
        #expect(InkStrokeBuilder.width(forPressure: 5) == InkStrokeBuilder.width(forPressure: 1))
    }

    @Test func buildsStrokeAlongSamples() throws {
        let samples = (0 ... 40).map { step in
            InkSample(location: CGPoint(x: 20 + CGFloat(step) * 3, y: 50), pressure: nil, time: Double(step) * 0.01)
        }
        let stroke = try #require(InkStrokeBuilder.makeStroke(from: samples))
        let bounds = stroke.renderBounds
        #expect(abs(bounds.minX - 20) < 8)
        #expect(abs(bounds.maxX - 140) < 8)
        #expect(abs(bounds.midY - 50) < 2)
    }

    @Test func singleTapBecomesDot() throws {
        let tap = InkSample(location: CGPoint(x: 60, y: 60), pressure: 0.5, time: 1)
        let stroke = try #require(InkStrokeBuilder.makeStroke(from: [tap]))
        #expect(stroke.renderBounds.contains(CGPoint(x: 60, y: 60)))
        #expect(stroke.renderBounds.width < 20)
        #expect(InkStrokeBuilder.makeStroke(from: []) == nil)
    }
}

@Suite struct InkEraserTests {
    @Test func removesOnlyTouchedStroke() throws {
        let top = Fixtures.stroke(through: [CGPoint(x: 10, y: 20), CGPoint(x: 150, y: 20)])
        let bottom = Fixtures.stroke(through: [CGPoint(x: 10, y: 120), CGPoint(x: 150, y: 120)])
        let drawing = PKDrawing(strokes: [top, bottom])

        #expect(InkEraser.erase(drawing, at: CGPoint(x: 80, y: 70), radius: 10) == nil)

        let erased = try #require(InkEraser.erase(drawing, at: CGPoint(x: 80, y: 24), radius: 10))
        #expect(erased.strokes.count == 1)
        #expect(abs(erased.bounds.midY - 120) < 2)
    }
}

@MainActor
private final class FakeCanvas: InkCanvas {
    var inkDrawing = PKDrawing()
    var tool: CanvasTool?

    func apply(_ tool: CanvasTool) {
        self.tool = tool
    }
}

@MainActor
@Suite struct PencilCanvasControllerTests {
    private func oneStroke(_ y: CGFloat = 40) -> PKDrawing {
        PKDrawing(strokes: [Fixtures.stroke(through: [CGPoint(x: 10, y: y), CGPoint(x: 90, y: y)])])
    }

    @Test func tracksEditsUndoAndClear() {
        let controller = PencilCanvasController()
        let canvas = FakeCanvas()
        let cellID = controller.cellIDs[0]
        controller.connect(canvas, cellID: cellID)
        #expect(canvas.tool == .pen)

        controller.select(.eraser)
        #expect(canvas.tool == .eraser)

        let written = oneStroke()
        canvas.inkDrawing = written
        #expect(controller.userChangedDrawing(written, cellID: cellID))
        #expect(!controller.userChangedDrawing(written, cellID: cellID))
        #expect(controller.cellDrawings.map(\.strokes.count) == [1, 0, 0, 0])

        #expect(controller.undo())
        #expect(canvas.inkDrawing.strokes.isEmpty)
        #expect(!controller.undo())

        controller.addCell()
        #expect(controller.canRemoveCell)
        canvas.inkDrawing = written
        _ = controller.userChangedDrawing(written, cellID: cellID)
        controller.clear()
        #expect(controller.cellIDs.count == PencilCanvasController.minimumCellCount)
        #expect(canvas.inkDrawing.strokes.isEmpty)
    }

    @Test func scalesInkWhenCellResizes() {
        let controller = PencilCanvasController()
        let canvas = FakeCanvas()
        let cellID = controller.cellIDs[0]
        controller.connect(canvas, cellID: cellID)
        controller.cellDidLayout(cellID: cellID, side: 100)

        let written = oneStroke(50)
        canvas.inkDrawing = written
        _ = controller.userChangedDrawing(written, cellID: cellID)

        controller.cellDidLayout(cellID: cellID, side: 200)
        #expect(abs(canvas.inkDrawing.bounds.midY - 100) < 2)
        let scaledWidth = canvas.inkDrawing.bounds.width
        #expect(abs(scaledWidth - written.bounds.width * 2) < 10, "bounds \(written.bounds) -> \(canvas.inkDrawing.bounds)")
    }
}

#if os(macOS)
import AppKit

/// Điều khiển khung viết macOS bằng sự kiện chuột/bút giả lập, đúng đường mà Apple Pencil
/// qua Sidecar đi vào app.
@MainActor
@Suite struct MacInkCanvasViewTests {
    private static let side: CGFloat = 200

    private func makeCanvas(width: CGFloat = 200) -> MacInkCanvasView {
        MacInkCanvasView(frame: CGRect(x: 0, y: 0, width: width, height: Self.side))
    }

    /// `point` theo tọa độ khung viết (gốc trên-trái).
    private func event(_ type: NSEvent.EventType, at point: CGPoint, time: TimeInterval, pressure: Float = 1) -> NSEvent {
        NSEvent.mouseEvent(
            with: type,
            location: CGPoint(x: point.x, y: Self.side - point.y),
            modifierFlags: [],
            timestamp: time,
            windowNumber: 0,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: pressure
        )!
    }

    private func write(_ points: [CGPoint], on canvas: MacInkCanvasView) {
        guard let first = points.first, let last = points.last else { return }
        var time: TimeInterval = 0
        canvas.mouseDown(with: event(.leftMouseDown, at: first, time: time))
        for (start, end) in zip(points, points.dropFirst()) {
            let steps = max(Int(hypot(end.x - start.x, end.y - start.y) / 3), 1)
            for step in 1 ... steps {
                let fraction = CGFloat(step) / CGFloat(steps)
                time += 0.008
                canvas.mouseDragged(
                    with: event(
                        .leftMouseDragged,
                        at: CGPoint(x: start.x + (end.x - start.x) * fraction, y: start.y + (end.y - start.y) * fraction),
                        time: time
                    )
                )
            }
        }
        canvas.mouseUp(with: event(.leftMouseUp, at: last, time: time + 0.008))
    }

    @Test func dragBecomesStrokeInTopLeftCoordinates() {
        let canvas = makeCanvas()
        var reported: [PKDrawing] = []
        canvas.onUserChange = { reported.append($0) }

        write([CGPoint(x: 30, y: 40), CGPoint(x: 150, y: 40)], on: canvas)

        #expect(reported.count == 1)
        #expect(canvas.inkDrawing.strokes.count == 1)
        let bounds = canvas.inkDrawing.bounds
        #expect(abs(bounds.midY - 40) < 3, "Nét phải nằm gần mép trên, không bị lật dọc")
        #expect(abs(bounds.minX - 30) < 8)
        #expect(abs(bounds.maxX - 150) < 8)
    }

    @Test func eraserToolRemovesTouchedStroke() {
        let canvas = makeCanvas()
        write([CGPoint(x: 30, y: 40), CGPoint(x: 150, y: 40)], on: canvas)
        write([CGPoint(x: 30, y: 150), CGPoint(x: 150, y: 150)], on: canvas)
        var reported = 0
        canvas.onUserChange = { _ in reported += 1 }

        canvas.apply(.eraser)
        write([CGPoint(x: 90, y: 20), CGPoint(x: 90, y: 60)], on: canvas)

        #expect(reported == 1)
        #expect(canvas.inkDrawing.strokes.count == 1)
        #expect(abs(canvas.inkDrawing.bounds.midY - 150) < 3)
    }

    @Test func assigningDrawingDoesNotReportUserChange() {
        let canvas = makeCanvas()
        var reported = 0
        canvas.onUserChange = { _ in reported += 1 }
        canvas.inkDrawing = PKDrawing(strokes: [Fixtures.stroke(through: [CGPoint(x: 10, y: 10), CGPoint(x: 90, y: 90)])])
        #expect(reported == 0)
    }

    @Test func rendersInkDarkOnWhite() throws {
        let canvas = makeCanvas()
        write([CGPoint(x: 30, y: 40), CGPoint(x: 150, y: 40)], on: canvas)

        let bitmap = try #require(canvas.bitmapImageRepForCachingDisplay(in: canvas.bounds))
        canvas.cacheDisplay(in: canvas.bounds, to: bitmap)
        let cgImage = try #require(bitmap.cgImage)
        let pixels = try #require(PixelGrid(cgImage))
        let scale = pixels.width / Int(Self.side)

        #expect(pixels.brightness(x: 90 * scale, y: 40 * scale) < 60, "Giữa nét phải là mực đen")
        #expect(pixels.brightness(x: 90 * scale, y: 150 * scale) > 240, "Ngoài nét phải là nền trắng")
    }

    /// Viết "가나다" bằng sự kiện giả lập rồi cho đi qua đúng đường nhận dạng của app.
    @Test func handwritingThroughCanvasIsRecognized() async throws {
        let canvas = makeCanvas(width: 560)
        let polylines: [[CGPoint]] = [
            [CGPoint(x: 30, y: 45), CGPoint(x: 100, y: 45), CGPoint(x: 60, y: 150)],
            [CGPoint(x: 235, y: 40), CGPoint(x: 235, y: 140), CGPoint(x: 305, y: 140)],
            [CGPoint(x: 505, y: 45), CGPoint(x: 435, y: 45), CGPoint(x: 435, y: 140), CGPoint(x: 505, y: 140)]
        ]
        for (index, consonant) in polylines.enumerated() {
            let dx = CGFloat(index) * 200
            write(consonant, on: canvas)
            write([CGPoint(x: dx + 130, y: 20), CGPoint(x: dx + 130, y: 180)], on: canvas)
            write([CGPoint(x: dx + 130, y: 100), CGPoint(x: dx + 170, y: 100)], on: canvas)
        }
        #expect(canvas.inkDrawing.strokes.count == 9)

        let variants = DrawingRasterizer.makeOCRVariants(from: canvas.inkDrawing)
        #expect(try await KoreanOCRService().recognize(variants: variants) == "가나다")
    }
}
#endif
