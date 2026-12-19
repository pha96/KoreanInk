#if canImport(UIKit)
import SwiftUI
import PencilKit

/// Một ô viết vuông dành cho một âm tiết.
struct PencilCanvasView: UIViewRepresentable {
    let controller: PencilCanvasController
    let cellID: UUID
    let onDrawingChanged: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller, cellID: cellID, onDrawingChanged: onDrawingChanged)
    }

    func makeUIView(context: Context) -> CellCanvasView {
        let canvasView = CellCanvasView(frame: .zero)
        canvasView.overrideUserInterfaceStyle = .light
        canvasView.backgroundColor = .white
        canvasView.isOpaque = true
        canvasView.isScrollEnabled = false
        canvasView.bounces = false
        canvasView.alwaysBounceVertical = false
        canvasView.alwaysBounceHorizontal = false

        #if targetEnvironment(simulator)
        canvasView.drawingPolicy = .anyInput
        #else
        canvasView.drawingPolicy = .pencilOnly
        #endif

        canvasView.drawing = controller.drawing(for: cellID)
        canvasView.delegate = context.coordinator
        canvasView.onLayout = { [controller, cellID] side in
            controller.cellDidLayout(cellID: cellID, side: side)
        }
        controller.connect(canvasView, cellID: cellID)
        return canvasView
    }

    func updateUIView(_ canvasView: CellCanvasView, context: Context) {
        context.coordinator.onDrawingChanged = onDrawingChanged
        controller.connect(canvasView, cellID: cellID)
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        private let controller: PencilCanvasController
        private let cellID: UUID
        var onDrawingChanged: () -> Void

        init(controller: PencilCanvasController, cellID: UUID, onDrawingChanged: @escaping () -> Void) {
            self.controller = controller
            self.cellID = cellID
            self.onDrawingChanged = onDrawingChanged
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            if controller.userChangedDrawing(canvasView.drawing, cellID: cellID) {
                onDrawingChanged()
            }
        }
    }
}

/// `PKCanvasView` báo lại cạnh ô mỗi khi bố cục đổi để controller co giãn nét viết.
final class CellCanvasView: PKCanvasView {
    var onLayout: ((CGFloat) -> Void)?
    private var reportedSide: CGFloat = 0

    override func layoutSubviews() {
        super.layoutSubviews()
        let side = bounds.width
        guard side > 0, abs(side - reportedSide) > 0.5 else { return }
        reportedSide = side
        onLayout?(side)
    }
}

extension CellCanvasView: InkCanvas {
    var inkDrawing: PKDrawing {
        get { drawing }
        set { drawing = newValue }
    }

    func apply(_ tool: CanvasTool) {
        switch tool {
        case .pen:
            self.tool = PKInkingTool(.pen, color: .black, width: InkStrokeBuilder.baseWidth)
        case .eraser:
            self.tool = PKEraserTool(.vector)
        }
    }
}
#endif
