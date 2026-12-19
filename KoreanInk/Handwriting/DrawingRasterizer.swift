#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif
import PencilKit

/// Một ảnh đầu vào cho Vision. `repeatCount > 1` nghĩa là nội dung được lặp lại
/// theo hàng ngang từng ấy lần và kết quả OCR phải được gộp lại.
struct OCRVariant: @unchecked Sendable {
    let image: CGImage
    let repeatCount: Int
}

private extension ClosedRange where Bound == CGFloat {
    var height: CGFloat { upperBound - lowerBound }
}

enum DrawingRasterizer {
    @MainActor
    static func makeCGImage(
        from drawing: PKDrawing,
        requestedScale: CGFloat = 2.5,
        padding: CGFloat = 24
    ) -> CGImage? {
        guard !drawing.strokes.isEmpty else { return nil }

        let cropRect = drawing.bounds
            .insetBy(dx: -padding, dy: -padding)
            .standardized
            .integral

        guard cropRect.width.isFinite,
              cropRect.height.isFinite,
              cropRect.width > 0,
              cropRect.height > 0 else {
            return nil
        }

        let maxPixelDimension: CGFloat = 2_400
        let dimensionScale = maxPixelDimension / max(cropRect.width, cropRect.height)
        let scale = min(max(requestedScale, 1), dimensionScale)
        guard scale > 0 else { return nil }

        return flattenedImage(of: drawing, in: cropRect, scale: scale)
    }

    // MARK: - Ảnh cho Vision

    /// Vision nhận chữ viết tay tốt nhất khi một dòng chữ cao khoảng 50–100 px, nét đủ đậm
    /// và có lề rộng; chữ quá to (vài trăm px) hoặc một âm tiết đứng riêng thường bị bỏ sót.
    /// Hàm này dựng vài phiên bản ảnh đã chuẩn hóa cỡ chữ, kèm phiên bản lặp lại chữ ba lần
    /// theo hàng ngang cho các từ ngắn, để `KoreanOCRService` bỏ phiếu giữa các kết quả.
    @MainActor
    static func makeOCRVariants(
        from drawing: PKDrawing,
        lineHeights: [CGFloat] = [64, 48, 96],
        tiledLineHeights: [CGFloat] = [64, 80],
        minimumRelativeStrokeWidth: CGFloat = 0.06
    ) -> [OCRVariant] {
        guard !drawing.strokes.isEmpty else { return [] }
        let bounds = drawing.bounds.standardized
        guard bounds.width.isFinite, bounds.height.isFinite,
              bounds.width > 0, bounds.height > 0 else {
            return []
        }

        let lines = lineBands(of: drawing)
        let lineHeight = max(lines.map(\.height).max() ?? bounds.height, 1)
        let ink = thickened(drawing, minimumStrokeWidth: lineHeight * minimumRelativeStrokeWidth)
        let inkBounds = ink.bounds.standardized

        func render(lineHeight target: CGFloat, marginFactor: CGFloat) -> CGImage? {
            let cropRect = inkBounds
                .insetBy(dx: -lineHeight * marginFactor, dy: -lineHeight * marginFactor)
                .integral
            let scale = min(
                target / lineHeight,
                4,
                2_400 / max(cropRect.width, cropRect.height)
            )
            guard scale > 0 else { return nil }
            return flattenedImage(of: ink, in: cropRect, scale: scale)
        }

        var variants = lineHeights.compactMap { target in
            render(lineHeight: target, marginFactor: 0.75).map { OCRVariant(image: $0, repeatCount: 1) }
        }

        // Từ ngắn trên một dòng: lặp lại ba lần để Vision thấy một "câu" thay vì ký tự lẻ.
        let isShortSingleLine = lines.count == 1 && inkBounds.width <= lineHeight * 4.5
        if isShortSingleLine {
            let repeatCount = 3
            for target in tiledLineHeights {
                guard let tile = render(lineHeight: target, marginFactor: 0.2),
                      let tiled = tiledImage(tile, repeatCount: repeatCount, margin: Int(target * 0.6)) else {
                    continue
                }
                variants.append(OCRVariant(image: tiled, repeatCount: repeatCount))
            }
        }
        return variants
    }

    /// Ghép các ô viết (mỗi ô một âm tiết) thành một dòng chữ liền nhau, bỏ qua ô trống.
    /// Vision đọc cả từ tốt hơn hẳn từng âm tiết lẻ, nên các ô được xếp sát lại như khi
    /// viết liền, giữ nguyên vị trí dọc của nét trong ô để các âm tiết thẳng hàng.
    static func composeLine(from cells: [PKDrawing]) -> PKDrawing {
        let filled = cells.filter { !$0.strokes.isEmpty }
        let tallest = filled.map { $0.bounds.height }.max() ?? 0
        let gap = max(tallest * 0.2, 4)

        var strokes: [PKStroke] = []
        var cursor: CGFloat = 0
        for cell in filled {
            let bounds = cell.bounds.standardized
            guard bounds.width.isFinite, bounds.minX.isFinite else { continue }
            let moved = cell.transformed(using: CGAffineTransform(translationX: cursor - bounds.minX, y: 0))
            strokes.append(contentsOf: moved.strokes)
            cursor += bounds.width + gap
        }
        return PKDrawing(strokes: strokes)
    }

    /// Gom các nét thành từng dòng theo khoảng chiếm dọc; nét nhỏ lẻ (dấu, patchim tách rời)
    /// được nhập vào dòng gần nhất.
    static func lineBands(of drawing: PKDrawing) -> [ClosedRange<CGFloat>] {
        let intervals = drawing.strokes
            .map { $0.renderBounds.standardized }
            .filter { $0.height.isFinite && $0.minY.isFinite }
            .map { $0.minY ... max($0.maxY, $0.minY) }
            .sorted { $0.lowerBound < $1.lowerBound }
        guard var current = intervals.first else { return [] }

        var bands: [ClosedRange<CGFloat>] = []
        for interval in intervals.dropFirst() {
            if interval.lowerBound <= current.upperBound {
                current = current.lowerBound ... max(current.upperBound, interval.upperBound)
            } else {
                bands.append(current)
                current = interval
            }
        }
        bands.append(current)

        // Hai dải cách nhau một khe hẹp (patchim hay nguyên âm ㅡ/ㅜ viết rời thân chữ),
        // hoặc một dải thấp hơn hẳn dòng cao nhất, là các mảnh của cùng một dòng.
        while bands.count > 1 {
            let tallest = bands.map(\.height).max() ?? 0
            let closePair = bands.indices.dropLast().first { index in
                let gap = bands[index + 1].lowerBound - bands[index].upperBound
                return gap < 0.25 * max(bands[index].height, bands[index + 1].height)
            }
            let low: Int
            if let closePair {
                low = closePair
            } else if let index = bands.indices.min(by: { bands[$0].height < bands[$1].height }),
                      bands[index].height < tallest * 0.5 {
                let gapAbove = index > 0 ? bands[index].lowerBound - bands[index - 1].upperBound : .infinity
                let gapBelow = index < bands.count - 1 ? bands[index + 1].lowerBound - bands[index].upperBound : .infinity
                low = gapAbove <= gapBelow ? index - 1 : index
            } else {
                break
            }
            bands.replaceSubrange(
                low ... low + 1,
                with: [bands[low].lowerBound ... max(bands[low].upperBound, bands[low + 1].upperBound)]
            )
        }
        return bands
    }

    /// Làm đậm các nét mảnh so với cỡ chữ: chữ viết to bằng bút 7 pt khi thu nhỏ về cỡ
    /// Vision ưa thích sẽ chỉ còn nét 1–2 px và bị nhận sai.
    private static func thickened(_ drawing: PKDrawing, minimumStrokeWidth: CGFloat) -> PKDrawing {
        guard minimumStrokeWidth > 0 else { return drawing }
        let strokes = drawing.strokes.map { stroke -> PKStroke in
            let widths = stroke.path.map { min($0.size.width, $0.size.height) }
            guard !widths.isEmpty else { return stroke }
            let averageWidth = widths.reduce(0, +) / CGFloat(widths.count)
            guard averageWidth > 0, averageWidth < minimumStrokeWidth else { return stroke }

            let factor = min(minimumStrokeWidth / averageWidth, 6)
            let points = stroke.path.map { point in
                PKStrokePoint(
                    location: point.location,
                    timeOffset: point.timeOffset,
                    size: CGSize(width: point.size.width * factor, height: point.size.height * factor),
                    opacity: point.opacity,
                    force: point.force,
                    azimuth: point.azimuth,
                    altitude: point.altitude
                )
            }
            var thick = stroke
            thick.path = PKStrokePath(controlPoints: points, creationDate: stroke.path.creationDate)
            return thick
        }
        return PKDrawing(strokes: strokes)
    }

    private static func tiledImage(_ tile: CGImage, repeatCount: Int, margin: Int) -> CGImage? {
        let width = tile.width * repeatCount + margin * 2
        let height = tile.height + margin * 2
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
        for index in 0 ..< repeatCount {
            context.draw(
                tile,
                in: CGRect(x: margin + tile.width * index, y: margin, width: tile.width, height: tile.height)
            )
        }
        return context.makeImage()
    }

    #if canImport(UIKit)
    @MainActor
    private static func flattenedImage(
        of drawing: PKDrawing,
        in cropRect: CGRect,
        scale: CGFloat
    ) -> CGImage? {
        // PencilKit adapts ink colors to the current trait collection. In Dark Mode
        // black ink would be rendered white, producing white-on-white input for OCR.
        var renderedInk: UIImage?
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            renderedInk = drawing.image(from: cropRect, scale: scale)
        }
        guard let inkImage = renderedInk else { return nil }
        let rendererFormat = UIGraphicsImageRendererFormat()
        rendererFormat.scale = scale
        rendererFormat.opaque = true

        let outputBounds = CGRect(origin: .zero, size: cropRect.size)
        let flattenedImage = UIGraphicsImageRenderer(
            size: cropRect.size,
            format: rendererFormat
        ).image { context in
            context.cgContext.setFillColor(UIColor.white.cgColor)
            context.cgContext.fill(outputBounds)
            inkImage.draw(in: outputBounds)
        }

        return flattenedImage.cgImage
    }
    #else
    // Nhánh macOS chỉ phục vụ `swift test`; app iPad luôn dùng nhánh UIKit ở trên.
    @MainActor
    private static func flattenedImage(
        of drawing: PKDrawing,
        in cropRect: CGRect,
        scale: CGFloat
    ) -> CGImage? {
        var renderedInk: NSImage?
        NSAppearance(named: .aqua)?.performAsCurrentDrawingAppearance {
            renderedInk = drawing.image(from: cropRect, scale: scale)
        }
        guard let inkImage = renderedInk?.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let context = CGContext(
                  data: nil,
                  width: Int((cropRect.width * scale).rounded()),
                  height: Int((cropRect.height * scale).rounded()),
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              ) else {
            return nil
        }

        let outputBounds = CGRect(x: 0, y: 0, width: context.width, height: context.height)
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(outputBounds)
        context.draw(inkImage, in: outputBounds)
        return context.makeImage()
    }
    #endif
}
