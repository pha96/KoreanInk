#if os(macOS)
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Tiến trình phụ chạy Vision thay cho app.
///
/// Khi ổ đĩa gần đầy, macOS dọn `~/Library/Caches` và xóa luôn model nhận dạng chữ mà Vision
/// đã biên dịch cho app. Tiến trình đang chạy không tự biên dịch lại: từ đó mọi yêu cầu đều
/// lỗi (`E5RT … Code 13`, hiện ra là "The operation couldn't be completed") cho đến khi thoát
/// app. Một tiến trình mới thì biên dịch lại bình thường, nên khi Vision trong app hỏng,
/// `KoreanOCRService` chuyển sang gọi chính file thực thi của app với cờ `--ocr-worker` và
/// khởi động lại tiến trình phụ đó mỗi khi nó cũng bị lỗi.
///
/// Giao thức qua stdin/stdout: yêu cầu là `UInt32` độ dài + ảnh PNG; trả lời là 1 byte trạng
/// thái (0 = thành công) + `UInt32` độ dài + chuỗi UTF-8 (chữ đọc được hoặc mô tả lỗi).
enum OCRWorker {
    static let flag = "--ocr-worker"

    /// Vòng lặp của tiến trình phụ; kết thúc khi app đóng đường ống.
    static func run() -> Never {
        let input = FileHandle.standardInput
        let output = FileHandle.standardOutput
        while let png = try? readFrame(from: input) {
            var status: UInt8 = 0
            var text: String
            do {
                text = try KoreanOCRService.performRecognition(try decodePNG(png))
            } catch {
                status = 1
                text = String(describing: error)
            }
            do {
                try output.write(contentsOf: Data([status]))
                try writeFrame(Data(text.utf8), to: output)
            } catch {
                break
            }
        }
        exit(0)
    }

    static func readFrame(from handle: FileHandle) throws -> Data {
        let header = try readExactly(4, from: handle)
        let length = header.reduce(0) { ($0 << 8) | Int($1) }
        return try readExactly(length, from: handle)
    }

    static func writeFrame(_ data: Data, to handle: FileHandle) throws {
        let length = UInt32(data.count)
        let header = Data((0 ..< 4).map { UInt8((length >> (24 - 8 * UInt32($0))) & 0xFF) })
        try handle.write(contentsOf: header + data)
    }

    static func readExactly(_ count: Int, from handle: FileHandle) throws -> Data {
        var data = Data()
        while data.count < count {
            guard let chunk = try handle.read(upToCount: count - data.count), !chunk.isEmpty else {
                throw OCRWorkerError.connectionClosed
            }
            data.append(chunk)
        }
        return data
    }

    static func encodePNG(_ image: CGImage) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw OCRWorkerError.invalidImage
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw OCRWorkerError.invalidImage }
        return data as Data
    }

    static func decodePNG(_ data: Data) throws -> CGImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw OCRWorkerError.invalidImage
        }
        return image
    }
}

enum OCRWorkerError: Error {
    case connectionClosed
    case invalidImage
    case recognitionFailed(String)
}

/// Phía app của tiến trình phụ. Chỉ được dùng trên hàng đợi Vision của `KoreanOCRService`.
final class OCRWorkerClient {
    private let executable: URL
    private var process: Process?
    private var requests: FileHandle?
    private var responses: FileHandle?

    init(executable: URL) {
        self.executable = executable
        // Ghi vào đường ống của tiến trình phụ đã chết phải trả lỗi chứ không được giết app.
        signal(SIGPIPE, SIG_IGN)
    }

    deinit {
        stop()
    }

    /// Thử lại một lần với tiến trình phụ mới nếu tiến trình hiện tại chết hoặc báo lỗi
    /// (chẳng hạn cache model lại vừa bị dọn).
    func recognize(_ image: CGImage) throws -> String {
        let png = try OCRWorker.encodePNG(image)
        do {
            return try roundTrip(png)
        } catch {
            stop()
            do {
                return try roundTrip(png)
            } catch {
                stop()
                throw error
            }
        }
    }

    private func roundTrip(_ png: Data) throws -> String {
        try startIfNeeded()
        guard let requests, let responses else { throw OCRWorkerError.connectionClosed }
        try OCRWorker.writeFrame(png, to: requests)
        let status = try OCRWorker.readExactly(1, from: responses)
        let text = String(decoding: try OCRWorker.readFrame(from: responses), as: UTF8.self)
        guard status.first == 0 else { throw OCRWorkerError.recognitionFailed(text) }
        return text
    }

    private func startIfNeeded() throws {
        if let process, process.isRunning { return }
        stop()

        let toWorker = Pipe()
        let fromWorker = Pipe()
        let worker = Process()
        worker.executableURL = executable
        worker.arguments = [OCRWorker.flag]
        worker.standardInput = toWorker
        worker.standardOutput = fromWorker
        worker.standardError = FileHandle.nullDevice
        try worker.run()

        process = worker
        requests = toWorker.fileHandleForWriting
        responses = fromWorker.fileHandleForReading
    }

    private func stop() {
        try? requests?.close()
        try? responses?.close()
        if let process, process.isRunning {
            process.terminate()
        }
        process = nil
        requests = nil
        responses = nil
    }
}
#endif
