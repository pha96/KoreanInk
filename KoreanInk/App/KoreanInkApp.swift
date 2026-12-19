import SwiftUI

@main
enum KoreanInkMain {
    static func main() {
        #if os(macOS)
        // App tự gọi lại chính nó với cờ này để nhận dạng trong tiến trình phụ (xem `OCRWorker`).
        if CommandLine.arguments.contains(OCRWorker.flag) {
            OCRWorker.run()
        }
        #endif
        KoreanInkApp.main()
    }
}

struct KoreanInkApp: App {
    @StateObject private var settings = AppSettings()
    @StateObject private var dictionary = DictionaryStore()
    #if os(macOS)
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var appDelegate
    #endif

    var body: some Scene {
        WindowGroup {
            WorkspaceView()
                .environmentObject(settings)
                .environmentObject(dictionary)
                .tint(Palette.lavenderStrong)
                .preferredColorScheme(.light)
                #if os(macOS)
                .frame(minWidth: 460, minHeight: 520)
                #endif
        }
        #if os(macOS)
        .defaultSize(width: 1240, height: 820)
        #endif
    }
}

#if os(macOS)
final class MacAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Nhận đủ mọi mẫu vị trí của Pencil/chuột thay vì để hệ thống gộp bớt, cho nét mượt hơn.
        NSEvent.isMouseCoalescingEnabled = false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
#endif
