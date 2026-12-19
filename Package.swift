// swift-tools-version: 5.9
import PackageDescription

// Gói này cho phép chạy `swift test` trên macOS chỉ với Command Line Tools
// (không cần Xcode hay iOS Simulator). Nó biên dịch mọi thứ không phụ thuộc
// màn hình SwiftUI (kể cả khung viết macOS); các màn hình chỉ build qua KoreanInk.xcodeproj.
let package = Package(
    name: "KoreanInkCore",
    platforms: [
        .macOS(.v13),
        .iOS(.v17)
    ],
    products: [
        .library(name: "KoreanInkCore", targets: ["KoreanInkCore"])
    ],
    targets: [
        .target(
            name: "KoreanInkCore",
            path: "KoreanInk",
            exclude: [
                "App/KoreanInkApp.swift",
                "Design",
                "Features/Dictionary",
                "Features/Settings",
                "Features/Workspace/WorkspaceView.swift",
                "Handwriting/PencilCanvasView.swift",
                "Resources"
            ],
            sources: [
                "App/AppSettings.swift",
                "Core/DictionaryStore.swift",
                "Core/PromptBuilder.swift",
                "Features/Workspace/WorkspaceViewModel.swift",
                "Handwriting/DrawingRasterizer.swift",
                "Handwriting/InkStroke.swift",
                "Handwriting/KoreanOCRService.swift",
                "Handwriting/MacInkCanvasView.swift",
                "Handwriting/OCRWorker.swift",
                "Handwriting/PencilCanvasController.swift",
                "Networking/OpenAIClient.swift",
                "Networking/OpenAIModels.swift",
                "Security/KeychainStore.swift"
            ]
        ),
        .testTarget(
            name: "KoreanInkCoreTests",
            dependencies: ["KoreanInkCore"],
            path: "KoreanInkTests"
        )
    ]
)
