import XCTest
@testable import FileConverter

final class FormatRegistryTests: XCTestCase {

    func testVideoOutputFormats() {
        let formats = FormatRegistry.outputFormats(for: "mp4")
        XCTAssertTrue(formats.contains("mov"))
        XCTAssertTrue(formats.contains("mkv"))
        XCTAssertTrue(formats.contains("mp3"))
        XCTAssertTrue(formats.contains("wav"))
        XCTAssertTrue(formats.contains("gif"))
        XCTAssertFalse(formats.contains("mp4"))
    }

    func testAudioOutputFormats() {
        let formats = FormatRegistry.outputFormats(for: "mp3")
        XCTAssertTrue(formats.contains("wav"))
        XCTAssertTrue(formats.contains("flac"))
        XCTAssertTrue(formats.contains("aac"))
        XCTAssertFalse(formats.contains("mp3"))
        XCTAssertFalse(formats.contains("mp4"))
    }

    func testImageOutputFormats() {
        let formats = FormatRegistry.outputFormats(for: "png")
        XCTAssertTrue(formats.contains("jpg"))
        XCTAssertTrue(formats.contains("webp"))
        XCTAssertTrue(formats.contains("pdf"))
        XCTAssertFalse(formats.contains("png"))
        XCTAssertFalse(formats.contains("mp4"))
    }

    func testGifOutputFormats() {
        let formats = FormatRegistry.outputFormats(for: "gif")
        XCTAssertTrue(formats.contains("mp4"))
        XCTAssertTrue(formats.contains("webm"))
        XCTAssertTrue(formats.contains("png"))
        XCTAssertTrue(formats.contains("pdf"))
    }

    func testPdfOutputFormats() {
        let formats = FormatRegistry.outputFormats(for: "pdf")
        XCTAssertTrue(formats.contains("png"))
        XCTAssertTrue(formats.contains("jpg"))
        XCTAssertEqual(formats.count, 2)
    }

    func testValidConversions() {
        XCTAssertTrue(FormatRegistry.isValidConversion(from: "mp4", to: "mp3"))
        XCTAssertTrue(FormatRegistry.isValidConversion(from: "png", to: "jpg"))
        XCTAssertTrue(FormatRegistry.isValidConversion(from: "mp4", to: "gif"))
    }

    func testInvalidConversions() {
        XCTAssertFalse(FormatRegistry.isValidConversion(from: "mp3", to: "mp4"))
        XCTAssertFalse(FormatRegistry.isValidConversion(from: "png", to: "mp3"))
        XCTAssertFalse(FormatRegistry.isValidConversion(from: "xyz", to: "mp4"))
    }

    func testCategoryDetection() {
        XCTAssertEqual(FormatRegistry.category(for: "mp4"), .video)
        XCTAssertEqual(FormatRegistry.category(for: "mp3"), .audio)
        XCTAssertEqual(FormatRegistry.category(for: "png"), .image)
        XCTAssertEqual(FormatRegistry.category(for: "gif"), .gif)
        XCTAssertNil(FormatRegistry.category(for: "xyz"))
    }
}

final class FileTypeDetectorTests: XCTestCase {

    func testSupportedFiles() {
        XCTAssertTrue(FileTypeDetector.isSupported(URL(fileURLWithPath: "/tmp/test.mp4")))
        XCTAssertTrue(FileTypeDetector.isSupported(URL(fileURLWithPath: "/tmp/test.png")))
        XCTAssertTrue(FileTypeDetector.isSupported(URL(fileURLWithPath: "/tmp/test.mp3")))
        XCTAssertFalse(FileTypeDetector.isSupported(URL(fileURLWithPath: "/tmp/test.xyz")))
    }

    func testPdfDetection() {
        XCTAssertTrue(FileTypeDetector.isPDF(URL(fileURLWithPath: "/tmp/test.pdf")))
        XCTAssertFalse(FileTypeDetector.isPDF(URL(fileURLWithPath: "/tmp/test.png")))
    }

    func testCategoryDetection() {
        XCTAssertEqual(FileTypeDetector.detectCategory(for: URL(fileURLWithPath: "/tmp/test.mp4")), .video)
        XCTAssertEqual(FileTypeDetector.detectCategory(for: URL(fileURLWithPath: "/tmp/test.wav")), .audio)
        XCTAssertEqual(FileTypeDetector.detectCategory(for: URL(fileURLWithPath: "/tmp/test.jpg")), .image)
        XCTAssertEqual(FileTypeDetector.detectCategory(for: URL(fileURLWithPath: "/tmp/test.gif")), .gif)
    }
}

final class ConversionSettingsTests: XCTestCase {

    func testDefaultsAreValid() {
        let s = ConversionSettings()
        XCTAssertTrue(s.videoCRF >= 0 && s.videoCRF <= 51)
        XCTAssertTrue(ConversionSettings.audioBitrateOptions.contains(s.audioBitrate))
        XCTAssertTrue(s.imageQuality >= 1 && s.imageQuality <= 100)
        XCTAssertTrue(s.gifFPS >= 1 && s.gifFPS <= 30)
        XCTAssertTrue(s.gifWidth > 0)
        XCTAssertTrue(ConversionSettings.ditherMethods.contains(s.gifDitherMethod))
    }
}
