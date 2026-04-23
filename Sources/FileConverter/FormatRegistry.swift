import Foundation

struct FormatRegistry {
    static let videoFormats: Set<String> = [
        "mp4", "mov", "avi", "mkv", "webm", "flv", "wmv", "m4v", "3gp", "ts", "mts", "vob", "ogv"
    ]

    static let audioFormats: Set<String> = [
        "mp3", "aac", "wav", "flac", "ogg", "m4a", "wma", "opus", "aiff", "alac", "wv", "ape"
    ]

    static let imageFormats: Set<String> = [
        "png", "jpg", "jpeg", "webp", "gif", "bmp", "tiff", "heic", "heif", "avif", "svg", "ico"
    ]

    // Formats textutil can handle (built-in macOS, no dependencies)
    static let textutilFormats: Set<String> = [
        "txt", "html", "rtf", "doc", "docx", "odt", "webarchive"
    ]

    static let documentFormats: Set<String> = [
        "docx", "doc", "odt", "rtf", "txt", "html", "epub", "pages"
    ]

    static let spreadsheetFormats: Set<String> = [
        "xlsx", "xls", "ods", "csv"
    ]

    static let presentationFormats: Set<String> = [
        "pptx", "ppt", "odp"
    ]

    static let allInputFormats: Set<String> = videoFormats
        .union(audioFormats)
        .union(imageFormats)
        .union(documentFormats)
        .union(spreadsheetFormats)
        .union(presentationFormats)
        .union(["pdf"])

    static func category(for ext: String) -> MediaCategory? {
        let e = ext.lowercased()
        if e == "gif" { return .gif }
        if videoFormats.contains(e) { return .video }
        if audioFormats.contains(e) { return .audio }
        if imageFormats.contains(e) { return .image }
        if documentFormats.contains(e) { return .document }
        if spreadsheetFormats.contains(e) { return .spreadsheet }
        if presentationFormats.contains(e) { return .presentation }
        return nil
    }

    static func outputFormats(for inputExtension: String) -> [String] {
        let ext = inputExtension.lowercased()

        if ext == "pdf" {
            return ["png", "jpg", "jpeg", "webp", "tiff", "heic", "heif", "avif", "bmp", "docx", "txt"]
        }

        guard let cat = category(for: ext) else { return [] }

        switch cat {
        case .video:
            var formats = Array(videoFormats.subtracting([ext])).sorted()
            formats += Array(audioFormats).sorted()
            formats.append("gif")
            return formats
        case .audio:
            return Array(audioFormats.subtracting([ext])).sorted()
        case .image:
            var formats = Array(imageFormats.subtracting([ext])).sorted()
            formats.append("pdf")
            return formats
        case .gif:
            var formats = ["mp4", "webm"]
            formats += Array(imageFormats.subtracting(["gif"])).sorted()
            formats.append("pdf")
            return formats
        case .document:
            // textutil conversions first (built-in, no deps needed)
            var formats: [String] = ["docx", "doc", "odt", "rtf", "txt", "html"].filter { $0 != ext }
            // LibreOffice-only outputs
            if ext != "epub" { formats.append("epub") }
            formats.append("pdf")
            return formats
        case .spreadsheet:
            var formats: [String] = ["xlsx", "xls", "ods", "csv"].filter { $0 != ext }
            formats.append("pdf")
            return formats
        case .presentation:
            var formats: [String] = ["pptx", "ppt", "odp"].filter { $0 != ext }
            formats.append("pdf")
            return formats
        }
    }

    static func isValidConversion(from input: String, to output: String) -> Bool {
        return outputFormats(for: input).contains(output.lowercased())
    }
}
