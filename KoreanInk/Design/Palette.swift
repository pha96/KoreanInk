import SwiftUI

enum Palette {
    static let background = Color(red: 0.96, green: 0.95, blue: 0.99)
    static let surface = Color.white
    static let ink = Color(red: 0.12, green: 0.13, blue: 0.18)
    static let secondaryInk = Color(red: 0.39, green: 0.40, blue: 0.47)
    static let lavender = Color(red: 0.84, green: 0.80, blue: 0.98)
    static let lavenderStrong = Color(red: 0.43, green: 0.34, blue: 0.76)
    static let mint = Color(red: 0.79, green: 0.94, blue: 0.87)
    static let mintStrong = Color(red: 0.12, green: 0.46, blue: 0.32)
    static let butter = Color(red: 0.99, green: 0.91, blue: 0.67)
    static let coral = Color(red: 0.98, green: 0.80, blue: 0.76)
    static let danger = Color(red: 0.67, green: 0.20, blue: 0.23)
    static let line = Color(red: 0.89, green: 0.88, blue: 0.93)
}

struct SoftCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 28

    func body(content: Content) -> some View {
        content
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Palette.line, lineWidth: 1)
            }
            .shadow(color: Palette.ink.opacity(0.06), radius: 18, y: 8)
    }
}

extension View {
    func softCard(cornerRadius: CGFloat = 28) -> some View {
        modifier(SoftCardModifier(cornerRadius: cornerRadius))
    }

    /// Ô nhập mã/chữ Hàn: không tự viết hoa, không tự sửa, không viền hệ thống.
    func plainTextInput() -> some View {
        #if os(iOS)
        return textFieldStyle(.plain)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
        #else
        return textFieldStyle(.plain)
            .autocorrectionDisabled()
        #endif
    }
}

enum Platform {
    #if os(macOS)
    static let deviceName = "Mac"
    static let startHint = "Viết bằng Apple Pencil (Sidecar) hoặc chuột để bắt đầu"
    #else
    static let deviceName = "iPad"
    static let startHint = "Viết bằng Apple Pencil để bắt đầu"
    #endif

    static func copyToPasteboard(_ text: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
    }
}

