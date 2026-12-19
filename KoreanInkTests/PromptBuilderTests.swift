#if SWIFT_PACKAGE
@testable import KoreanInkCore
#else
@testable import KoreanInk
#endif

#if canImport(XCTest)
import XCTest

final class PromptBuilderTests: XCTestCase {
    func testBuildsRequiredVietnamesePrompt() {
        XCTAssertEqual(
            PromptBuilder.lookupPrompt(for: "안녕하세요"),
            "안녕하세요 trong tiếng Hàn là gì?"
        )
    }

    func testNormalizesWhitespaceAndHangulComposition() {
        let decomposedGa = "\u{1100}\u{1161}"

        XCTAssertEqual(
            PromptBuilder.normalizedRecognition("  \(decomposedGa)\n  나  "),
            "가 나"
        )
    }

    func testDoesNotBuildPromptForWhitespace() {
        XCTAssertNil(PromptBuilder.lookupPrompt(for: " \n\t "))
    }
}

#elseif canImport(Testing)
import Testing

@Test
func buildsRequiredVietnamesePrompt() {
    #expect(
        PromptBuilder.lookupPrompt(for: "안녕하세요")
            == "안녕하세요 trong tiếng Hàn là gì?"
    )
}

@Test
func normalizesWhitespaceAndHangulComposition() {
    let decomposedGa = "\u{1100}\u{1161}"
    #expect(PromptBuilder.normalizedRecognition("  \(decomposedGa)\n  나  ") == "가 나")
}

@Test
func doesNotBuildPromptForWhitespace() {
    #expect(PromptBuilder.lookupPrompt(for: " \n\t ") == nil)
}
#endif
