import Combine
import PencilKit

enum CanvasTool: String, CaseIterable {
    case pen
    case eraser
}

/// Khung viết của một ô: `PKCanvasView` trên iPad, `MacInkCanvasView` trên macOS.
@MainActor
protocol InkCanvas: AnyObject {
    var inkDrawing: PKDrawing { get set }
    func apply(_ tool: CanvasTool)
}

/// Quản lý lưới ô viết: mỗi ô là một khung viết riêng dành cho một âm tiết.
/// Nét viết của từng ô được giữ ở đây (không phụ thuộc vòng đời của view) cùng với
/// lịch sử hoàn tác chung cho cả lưới.
@MainActor
final class PencilCanvasController: ObservableObject {
    static let minimumCellCount = 4

    @Published private(set) var selectedTool: CanvasTool = .pen
    @Published private(set) var cellIDs: [UUID] = (0 ..< minimumCellCount).map { _ in UUID() }

    private struct WeakCanvas {
        weak var view: (any InkCanvas)?
    }

    private struct Edit {
        let cellID: UUID
        var previous: PKDrawing
    }

    private var canvases: [UUID: WeakCanvas] = [:]
    private var drawings: [UUID: PKDrawing] = [:]
    private var sides: [UUID: CGFloat] = [:]
    private var history: [Edit] = []

    /// Nét viết của từng ô theo thứ tự hiển thị; ô chưa viết là bản vẽ rỗng.
    var cellDrawings: [PKDrawing] {
        cellIDs.map { drawings[$0] ?? PKDrawing() }
    }

    var canRemoveCell: Bool {
        cellIDs.count > Self.minimumCellCount
    }

    func drawing(for cellID: UUID) -> PKDrawing {
        drawings[cellID] ?? PKDrawing()
    }

    func connect(_ canvasView: any InkCanvas, cellID: UUID) {
        canvases[cellID] = WeakCanvas(view: canvasView)
        canvasView.apply(selectedTool)
    }

    func select(_ tool: CanvasTool) {
        selectedTool = tool
        for canvas in canvases.values {
            canvas.view?.apply(tool)
        }
    }

    /// Ghi nhận thay đổi do người dùng viết/tẩy trong một ô. Trả về false khi bản vẽ
    /// trùng với bản đang lưu, tức thay đổi do chính controller gán (hoàn tác, xóa, co giãn).
    func userChangedDrawing(_ drawing: PKDrawing, cellID: UUID) -> Bool {
        let previous = self.drawing(for: cellID)
        guard cellIDs.contains(cellID), drawing != previous else { return false }
        history.append(Edit(cellID: cellID, previous: previous))
        if history.count > 200 {
            history.removeFirst(history.count - 200)
        }
        drawings[cellID] = drawing
        return true
    }

    /// Ô vuông đổi kích thước (xoay máy, Split View): co giãn nét viết theo ô để chữ
    /// không bị cắt hay lệch khỏi ô.
    func cellDidLayout(cellID: UUID, side: CGFloat) {
        guard side > 0 else { return }
        defer { sides[cellID] = side }
        guard let oldSide = sides[cellID], oldSide > 0, abs(oldSide - side) > 0.5 else { return }

        let scale = CGAffineTransform(scaleX: side / oldSide, y: side / oldSide)
        for index in history.indices where history[index].cellID == cellID {
            history[index].previous = history[index].previous.transformed(using: scale)
        }
        guard let current = drawings[cellID], !current.strokes.isEmpty else { return }
        setDrawing(current.transformed(using: scale), cellID: cellID)
    }

    func addCell() {
        cellIDs.append(UUID())
    }

    /// Bỏ ô cuối cùng. Trả về true nếu ô đó có nét viết (cần nhận dạng lại).
    @discardableResult
    func removeLastCell() -> Bool {
        guard canRemoveCell, let cellID = cellIDs.popLast() else { return false }
        let hadInk = !drawing(for: cellID).strokes.isEmpty
        forget(cellID)
        return hadInk
    }

    /// Hoàn tác thao tác viết/tẩy gần nhất trên toàn lưới. Trả về true nếu có thay đổi.
    @discardableResult
    func undo() -> Bool {
        guard let edit = history.popLast() else { return false }
        setDrawing(edit.previous, cellID: edit.cellID)
        return true
    }

    /// Xóa sạch nét viết và đưa lưới về số ô mặc định.
    func clear() {
        for cellID in cellIDs.dropFirst(Self.minimumCellCount) {
            forget(cellID)
        }
        if cellIDs.count > Self.minimumCellCount {
            cellIDs = Array(cellIDs.prefix(Self.minimumCellCount))
        }
        history.removeAll()
        for cellID in cellIDs {
            setDrawing(PKDrawing(), cellID: cellID)
        }
    }

    private func setDrawing(_ drawing: PKDrawing, cellID: UUID) {
        // Lưu trước rồi mới gán cho canvas: delegate sẽ thấy bản vẽ trùng bản lưu và bỏ qua.
        drawings[cellID] = drawing
        if let view = canvases[cellID]?.view, view.inkDrawing != drawing {
            view.inkDrawing = drawing
        }
    }

    private func forget(_ cellID: UUID) {
        drawings[cellID] = nil
        sides[cellID] = nil
        canvases[cellID] = nil
        history.removeAll { $0.cellID == cellID }
    }
}
