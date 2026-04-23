import Foundation

struct FileTypeDetector {
    static func detectCategory(for url: URL) -> MediaCategory? {
        let ext = url.pathExtension.lowercased()
        return FormatRegistry.category(for: ext)
    }

    static func isSupported(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return FormatRegistry.allInputFormats.contains(ext)
    }

    static func isPDF(_ url: URL) -> Bool {
        return url.pathExtension.lowercased() == "pdf"
    }
}
