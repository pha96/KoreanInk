#if canImport(UIKit)
import UIKit
private typealias InkColor = UIColor
#else
import AppKit
private typealias InkColor = NSColor
#endif
import PencilKit

/// Một mẫu vị trí bút do khung viết macOS thu được từ sự kiện chuột/bút.
/// `pressure` là nil với chuột và trackpad, 0…1 với bút (Apple Pencil qua Sidecar, bảng vẽ).
struct InkSample: Equatable {
    var location: CGPoint
    var pressure: CGFloat?
    var time: TimeInterval
}

/// Dựng `PKStroke` từ các mẫu bút. macOS không có `PKCanvasView`, nên app Mac tự thu nét
/// rồi lưu ở cùng định dạng PencilKit để dùng chung phần dựng ảnh và nhận dạng với iPad.
enum InkStrokeBuilder {
    /// Trùng với `PKInkingTool(.pen, width: 7)` của bản iPad.
    static let baseWidth: CGFloat = 7

    /// Bề rộng nét theo lực nhấn: nhấn nhẹ nét mảnh hơn, nhấn mạnh nét đậm hơn.
    static func width(forPressure pressure: CGFloat?) -> CGFloat {
        guard let pressure else { return baseWidth }
        let clamped = min(max(pressure, 0), 1)
        return baseWidth * (0.55 + 0.9 * clamped)
    }

    static func makeStroke(from samples: [InkSample], creationDate: Date = Date()) -> PKStroke? {
        guard let first = samples.first else { return nil }

        var samples = samples
        if samples.count < 4 {
            // Một cú chấm: kéo thành đoạn rất ngắn để đường cong của PencilKit có đủ điểm.
            let last = samples[samples.count - 1]
            while samples.count < 4 {
                let offset = CGFloat(samples.count) * 0.15
                samples.append(
                    InkSample(
                        location: CGPoint(x: last.location.x + offset, y: last.location.y + offset),
                        pressure: last.pressure,
                        time: last.time + Double(samples.count) * 0.001
                    )
                )
            }
        }

        var smoothedWidth = width(forPressure: first.pressure)
        let points = samples.map { sample -> PKStrokePoint in
            // Lọc nhẹ để bề rộng nét không giật theo nhiễu lực nhấn.
            smoothedWidth = smoothedWidth * 0.6 + width(forPressure: sample.pressure) * 0.4
            return PKStrokePoint(
                location: sample.location,
                timeOffset: max(sample.time - first.time, 0),
                size: CGSize(width: smoothedWidth, height: smoothedWidth),
                opacity: 1,
                force: sample.pressure ?? 1,
                azimuth: 0,
                altitude: .pi / 2
            )
        }
        return PKStroke(
            ink: PKInk(.pen, color: InkColor.black),
            path: PKStrokePath(controlPoints: points, creationDate: creationDate)
        )
    }
}

/// Các điểm đã nội suy của một nét, ở tọa độ khung viết.
private func renderedPoints(of stroke: PKStroke) -> [(location: CGPoint, width: CGFloat)] {
    let transform = stroke.transform
    let widthScale = sqrt(abs(transform.a * transform.d - transform.b * transform.c))
    return stroke.path.interpolatedPoints(by: .distance(1.5)).map { point in
        (point.location.applying(transform), min(point.size.width, point.size.height) * widthScale)
    }
}

enum InkEraser {
    /// Tẩy theo nét: bỏ mọi nét chạm vào vòng tròn bán kính `radius` quanh `point`.
    /// Trả về nil khi không nét nào bị chạm.
    static func erase(_ drawing: PKDrawing, at point: CGPoint, radius: CGFloat) -> PKDrawing? {
        let kept = drawing.strokes.filter { stroke in
            guard stroke.renderBounds.insetBy(dx: -radius, dy: -radius).contains(point) else {
                return true
            }
            return !renderedPoints(of: stroke).contains { sample in
                hypot(sample.location.x - point.x, sample.location.y - point.y) <= radius + sample.width / 2
            }
        }
        return kept.count == drawing.strokes.count ? nil : PKDrawing(strokes: kept)
    }
}

enum InkRenderer {
    /// Vẽ các nét đã lưu lên khung viết macOS (hệ tọa độ gốc trên-trái).
    static func draw(_ drawing: PKDrawing, in context: CGContext, color: CGColor) {
        for stroke in drawing.strokes {
            draw(renderedPoints(of: stroke), in: context, color: color)
        }
    }

    /// Vẽ nét đang viết dở trực tiếp từ các mẫu bút.
    static func draw(_ samples: [InkSample], in context: CGContext, color: CGColor) {
        guard let first = samples.first else { return }
        var smoothedWidth = InkStrokeBuilder.width(forPressure: first.pressure)
        let points = samples.map { sample -> (location: CGPoint, width: CGFloat) in
            smoothedWidth = smoothedWidth * 0.6 + InkStrokeBuilder.width(forPressure: sample.pressure) * 0.4
            return (sample.location, smoothedWidth)
        }
        draw(points, in: context, color: color)
    }

    private static func draw(
        _ points: [(location: CGPoint, width: CGFloat)],
        in context: CGContext,
        color: CGColor
    ) {
        guard let first = points.first else { return }
        context.saveGState()
        defer { context.restoreGState() }
        context.setStrokeColor(color)
        context.setFillColor(color)
        context.setLineCap(.round)
        context.setLineJoin(.round)

        guard points.count > 1 else {
            let radius = first.width / 2
            context.fillEllipse(
                in: CGRect(x: first.location.x - radius, y: first.location.y - radius, width: first.width, height: first.width)
            )
            return
        }
        for (start, end) in zip(points, points.dropFirst()) {
            context.setLineWidth((start.width + end.width) / 2)
            context.move(to: start.location)
            context.addLine(to: end.location)
            context.strokePath()
        }
    }
}
