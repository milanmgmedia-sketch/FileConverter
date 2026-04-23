import Foundation

struct DependencyChecker {
    static func findExecutable(_ name: String) -> String? {
        let paths = [
            "/opt/homebrew/bin/\(name)",
            "/usr/local/bin/\(name)",
            "/usr/bin/\(name)"
        ]
        for path in paths {
            if FileManager.default.isExecutableFile(atPath: path) {
                return path
            }
        }
        // Try `which`
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/which")
        process.arguments = [name]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let result = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let result = result, !result.isEmpty {
                return result
            }
        } catch {}
        return nil
    }

    static var ffmpegPath: String? { findExecutable("ffmpeg") }
    static var magickPath: String? { findExecutable("magick") }
    static var sipsPath: String? { findExecutable("sips") }
    static var textutilPath: String? { findExecutable("textutil") }

    static var isFFmpegAvailable: Bool { ffmpegPath != nil }
    static var isMagickAvailable: Bool { magickPath != nil }
    static var isTextutilAvailable: Bool { textutilPath != nil }

    // LibreOffice soffice binary
    static var sofficePath: String? {
        let paths = [
            "/Applications/LibreOffice.app/Contents/MacOS/soffice",
            "/opt/homebrew/bin/soffice",
            "/usr/local/bin/soffice"
        ]
        for path in paths {
            if FileManager.default.isExecutableFile(atPath: path) {
                return path
            }
        }
        return findExecutable("soffice")
    }

    static var isLibreOfficeAvailable: Bool { sofficePath != nil }

    static func brewInstallCommand() -> String {
        return "brew install ffmpeg imagemagick && brew install --cask libreoffice"
    }
}
