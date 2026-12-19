#if os(macOS)
import AppKit
import PencilKit
import SwiftUI

/// Một ô viết vuông dành cho một âm tiết (bản macOS).
///
/// macOS không có `PKCanvasView`, nên ô viết là một `NSView` tự thu nét. Apple Pencil trên
/// iPad nối qua Sidecar gửi về Mac các sự kiện chuột kèm dữ liệu bảng vẽ (lực nhấn), vì vậy
/// chỉ cần kéo cửa sổ sang màn hình iPad là viết được bằng Pencil; chuột và trackpad cũng vẽ được.
struct PencilCanvasView: NSViewRepresentable {
    let controller: PencilCanvasController
    let cellID: UUID
    let onDrawingChanged: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onDrawingChanged: onDrawingChanged)
    }

    func makeNSView(context: Context) -> MacInkCanvasView {
        let canvasView = MacInkCanvasView(frame: .zero)
        canvasView.inkDrawing = controller.drawing(for: cellID)
        canvasView.onUserChange = { [controller, cellID, coordinator = context.coordinator] drawing in
            if controller.userChangedDrawing(drawing, cellID: cellID) {
                coordinator.onDrawingChanged()
            }
        }
        canvasView.onLayout = { [controller, cellID] side in
            controller.cellDidLayout(cellID: cellID, side: side)
        }
        controller.connect(canvasView, cellID: cellID)
        return canvasView
    }

    func updateNSView(_ canvasView: MacInkCanvasView, context: Context) {
        context.coordinator.onDrawingChanged = onDrawingChanged
        controller.connect(canvasView, cellID: cellID)
    }

    final class Coordinator {
        var onDrawingChanged: () -> Void

        init(onDrawingChanged: @escaping () -> Void) {
            self.onDrawingChanged = onDrawingChanged
        }
    }
}

final class MacInkCanvasView: NSView, InkCanvas {
    /// Nét đã viết xong. Gán từ bên ngoài (hoàn tác, xóa, co giãn) không gọi `onUserChange`.
    var inkDrawing = PKDrawing() {
        didSet { needsDisplay = true }
    }

    var onUserChange: ((PKDrawing) -> Void)?
    var onLayout: ((CGFloat) -> Void)?

    private var tool: CanvasTool = .pen
    private var liveSamples: [InkSample] = []
    private var isErasing = false
    private var reportedSide: CGFloat = 0

    private static let eraserRadius: CGFloat = 10
    private static let inkColor = CGColor(gray: 0, alpha: 1)

    // Gốc tọa độ trên-trái như UIKit, để nét viết dùng chung hệ tọa độ với bản iPad.
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    /// Nét đầu tiên được vẽ ngay cả khi cửa sổ chưa ở trạng thái active (thường gặp khi
    /// chạm Pencil vào màn hình iPad trong lúc đang dùng bàn phím ở màn hình Mac).
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func apply(_ tool: CanvasTool) {
        guard tool != self.tool else { return }
        self.tool = tool
        window?.invalidateCursorRects(for: self)
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: tool == .eraser ? .openHand : .crosshair)
    }

    override func layout() {
        super.layout()
        let side = bounds.width
        guard side > 0, abs(side - reportedSide) > 0.5 else { return }
        reportedSide = side
        onLayout?(side)
    }

    // MARK: - Vẽ

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(bounds)
        InkRenderer.draw(inkDrawing, in: context, color: Self.inkColor)
        InkRenderer.draw(liveSamples, in: context, color: Self.inkColor)
    }

    // MARK: - Bút và chuột

    override func mouseDown(with event: NSEvent) {
        let usesEraserTip = event.subtype == .tabletPoint && event.pointingDeviceType == .eraser
        isErasing = tool == .eraser || usesEraserTip
        if isErasing {
            erase(at: location(of: event))
        } else {
            liveSamples = [sample(from: event)]
            needsDisplay = true
        }
    }

    override func mouseDragged(with event: NSEvent) {
        if isErasing {
            erase(at: location(of: event))
            return
        }
        guard let last = liveSamples.last else { return }
        let next = sample(from: event)
        guard hypot(next.location.x - last.location.x, next.location.y - last.location.y) >= 0.5 else {
            return
        }
        liveSamples.append(next)

        let margin = InkStrokeBuilder.baseWidth * 2
        setNeedsDisplay(
            CGRect(origin: last.location, size: .zero)
                .union(CGRect(origin: next.location, size: .zero))
                .insetBy(dx: -margin, dy: -margin)
        )
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            liveSamples = []
            isErasing = false
        }
        guard !isErasing, let stroke = InkStrokeBuilder.makeStroke(from: liveSamples) else { return }
        liveSamples = []
        inkDrawing.strokes.append(stroke)
        onUserChange?(inkDrawing)
    }

    private func erase(at point: CGPoint) {
        guard let erased = InkEraser.erase(inkDrawing, at: point, radius: Self.eraserRadius) else { return }
        inkDrawing = erased
        onUserChange?(erased)
    }

    private func location(of event: NSEvent) -> CGPoint {
        convert(event.locationInWindow, from: nil)
    }

    private func sample(from event: NSEvent) -> InkSample {
        // Chỉ sự kiện bảng vẽ (Pencil qua Sidecar, Wacom…) mang lực nhấn thật; chuột luôn
        // báo 1 và trackpad Force Touch báo lực bấm, nên chúng dùng bề rộng nét cố định.
        let pressure: CGFloat? = event.subtype == .tabletPoint ? CGFloat(event.pressure) : nil
        return InkSample(location: location(of: event), pressure: pressure, time: event.timestamp)
    }
}
#endif
