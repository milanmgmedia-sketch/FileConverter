import Foundation
import AppKit

actor ConversionEngine {

    // MARK: - Public API

    func convert(input: URL, outputURL: URL, settings: ConversionSettings, progress: @escaping @Sendable (Double) -> Void) async throws {
        let inputExt = input.pathExtension.lowercased()
        let outputExt = outputURL.pathExtension.lowercased()

        guard FormatRegistry.isValidConversion(from: inputExt, to: outputExt) else {
            throw ConversionError.unsupportedConversion(from: inputExt, to: outputExt)
        }

        guard FileManager.default.fileExists(atPath: input.path) else {
            throw ConversionError.fileNotFound(input.path)
        }

        // Auto-increment filename if output already exists
        let finalOutput = uniqueURL(for: outputURL)

        let inputCat = FormatRegistry.category(for: inputExt)
        let outputCat = FormatRegistry.category(for: outputExt)

        // PDF input -> images
        if inputExt == "pdf" {
            try await convertPDFToImages(input: input, output: finalOutput, settings: settings, progress: progress)
            return
        }

        // Images -> PDF output
        if outputExt == "pdf" && (inputCat == .image || inputCat == .gif) {
            try await convertImageToPDF(input: input, output: finalOutput, settings: settings, progress: progress)
            return
        }

        // Image -> Image
        if (inputCat == .image || inputCat == .gif) && (outputCat == .image || outputCat == .gif) {
            try await convertImage(input: input, output: finalOutput, settings: settings, progress: progress)
            return
        }

        // Video/Audio/GIF conversions via ffmpeg
        if inputCat == .video || inputCat == .audio || inputCat == .gif ||
           outputCat == .video || outputCat == .audio || outputCat == .gif {
            let duration = await probeDuration(for: input)
            try await convertWithFFmpeg(input: input, output: finalOutput, inputExt: inputExt, outputExt: outputExt, settings: settings, duration: duration, progress: progress)
            return
        }

        // Document/Spreadsheet/Presentation conversions
        if inputCat == .document || inputCat == .spreadsheet || inputCat == .presentation ||
           outputCat == .document || outputCat == .spreadsheet || outputCat == .presentation ||
           (inputExt == "pdf" && (outputExt == "docx" || outputExt == "txt")) {
            try await convertDocument(input: input, output: finalOutput, inputExt: inputExt, outputExt: outputExt, progress: progress)
            return
        }

        throw ConversionError.unsupportedConversion(from: inputExt, to: outputExt)
    }

    func convertImagesToPDF(inputs: [URL], output: URL, settings: ConversionSettings, progress: @escaping @Sendable (Double) -> Void) async throws {
        guard let magick = DependencyChecker.magickPath else {
            throw ConversionError.dependencyMissing("imagemagick")
        }

        let finalOutput = uniqueURL(for: output)
        var args = inputs.map { $0.path }
        args += ["-quality", "\(settings.imageQuality)", finalOutput.path]
        try await runProcess(executablePath: magick, arguments: args, progress: progress)

        guard FileManager.default.fileExists(atPath: finalOutput.path) else {
            throw ConversionError.conversionFailed("PDF output was not created")
        }
    }

    // MARK: - Filename deconfliction

    private func uniqueURL(for url: URL) -> URL {
        guard FileManager.default.fileExists(atPath: url.path) else { return url }

        let dir = url.deletingLastPathComponent()
        let name = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension

        var counter = 1
        var candidate: URL
        repeat {
            counter += 1
            candidate = dir.appendingPathComponent("\(name) \(counter).\(ext)")
        } while FileManager.default.fileExists(atPath: candidate.path)

        return candidate
    }

    // MARK: - Probe duration for real progress

    private func probeDuration(for url: URL) async -> Double? {
        guard let ffmpeg = DependencyChecker.findExecutable("ffprobe") ?? DependencyChecker.findExecutable("ffmpeg") else { return nil }

        let isFFprobe = ffmpeg.contains("ffprobe")
        let args: [String]
        if isFFprobe {
            args = ["-v", "quiet", "-show_entries", "format=duration", "-of", "default=noprint_wrappers=1:nokey=1", url.path]
        } else {
            // Use ffmpeg -i and parse duration from stderr
            args = ["-i", url.path]
        }

        let process = Process()
        let pipe = Pipe()
        let errPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: ffmpeg)
        process.arguments = args
        process.standardOutput = pipe
        process.standardError = errPipe
        process.environment = buildEnv()

        do {
            try process.run()
            process.waitUntilExit()

            if isFFprobe {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                if let str = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   let dur = Double(str), dur > 0 {
                    return dur
                }
            } else {
                let data = errPipe.fileHandleForReading.readDataToEndOfFile()
                if let str = String(data: data, encoding: .utf8) {
                    return parseDuration(from: str)
                }
            }
        } catch {}
        return nil
    }

    private func parseDuration(from stderr: String) -> Double? {
        // Match "Duration: HH:MM:SS.xx"
        guard let range = stderr.range(of: #"Duration:\s*(\d{2}):(\d{2}):(\d{2})\.(\d{2})"#, options: .regularExpression) else {
            return nil
        }
        let match = String(stderr[range])
        let nums = match.components(separatedBy: CharacterSet(charactersIn: ": .")).compactMap { Double($0) }
        guard nums.count >= 4 else { return nil }
        return nums[0] * 3600 + nums[1] * 60 + nums[2] + nums[3] / 100.0
    }

    // MARK: - FFmpeg conversions

    private func convertWithFFmpeg(input: URL, output: URL, inputExt: String, outputExt: String, settings: ConversionSettings, duration: Double?, progress: @escaping @Sendable (Double) -> Void) async throws {
        guard let ffmpeg = DependencyChecker.ffmpegPath else {
            throw ConversionError.dependencyMissing("ffmpeg")
        }

        var args = ["-i", input.path, "-y"]

        let inputCat = FormatRegistry.category(for: inputExt)
        let outputCat = FormatRegistry.category(for: outputExt)

        if outputExt == "gif" {
            let fps = settings.gifFPS
            let width = settings.gifWidth
            let dither = settings.gifDitherMethod
            let filterComplex = "[0:v] fps=\(fps),scale=\(width):-1:flags=lanczos,split [a][b];[a] palettegen [p];[b][p] paletteuse=dither=\(dither)"
            args += ["-filter_complex", filterComplex]
        } else if inputExt == "gif" && outputCat == .video {
            args += ["-movflags", "+faststart", "-pix_fmt", "yuv420p"]
        } else if inputCat == .video && outputCat == .video {
            args += ["-crf", "\(settings.videoCRF)", "-preset", settings.videoPreset]
            if outputExt == "mp4" || outputExt == "m4v" {
                args += ["-c:v", "libx264", "-c:a", "aac"]
            } else if outputExt == "webm" {
                args += ["-c:v", "libvpx-vp9", "-c:a", "libopus"]
            } else if outputExt == "mkv" {
                args += ["-c:v", "libx264", "-c:a", "aac"]
            } else if outputExt == "ogv" {
                args += ["-c:v", "libtheora", "-c:a", "libvorbis"]
            }
        } else if inputCat == .video && outputCat == .audio {
            args += ["-vn", "-b:a", settings.audioBitrate]
            args += audioCodecArgs(for: outputExt)
        } else if inputCat == .audio && outputCat == .audio {
            args += ["-b:a", settings.audioBitrate]
            args += audioCodecArgs(for: outputExt)
        }

        // Add progress flag for real-time progress
        args += ["-progress", "pipe:1"]
        args.append(output.path)

        try await runFFmpegWithProgress(executablePath: ffmpeg, arguments: args, duration: duration, progress: progress)

        guard FileManager.default.fileExists(atPath: output.path) else {
            throw ConversionError.conversionFailed("Output file was not created")
        }
    }

    private func audioCodecArgs(for ext: String) -> [String] {
        switch ext {
        case "mp3": return ["-c:a", "libmp3lame"]
        case "aac", "m4a": return ["-c:a", "aac"]
        case "wav": return ["-c:a", "pcm_s16le"]
        case "flac": return ["-c:a", "flac"]
        case "ogg": return ["-c:a", "libvorbis"]
        case "opus": return ["-c:a", "libopus"]
        case "aiff": return ["-c:a", "pcm_s16be"]
        default: return []
        }
    }

    // MARK: - Image conversions

    private func convertImage(input: URL, output: URL, settings: ConversionSettings, progress: @escaping @Sendable (Double) -> Void) async throws {
        let inputExt = input.pathExtension.lowercased()
        let outputExt = output.pathExtension.lowercased()

        if let magick = DependencyChecker.magickPath {
            let args = [input.path, "-quality", "\(settings.imageQuality)", output.path]
            try await runProcess(executablePath: magick, arguments: args, progress: progress)
        } else if let sips = DependencyChecker.sipsPath,
                (inputExt == "heic" || inputExt == "heif"),
                (outputExt == "jpg" || outputExt == "jpeg" || outputExt == "png") {
            let sipsFormat = (outputExt == "png") ? "png" : "jpeg"
            let args = ["-s", "format", sipsFormat, input.path, "--out", output.path]
            try await runProcess(executablePath: sips, arguments: args, progress: progress)
        } else {
            throw ConversionError.dependencyMissing("imagemagick (install with: brew install imagemagick)")
        }

        guard FileManager.default.fileExists(atPath: output.path) else {
            throw ConversionError.conversionFailed("Output file was not created")
        }
    }

    // MARK: - PDF conversions

    private func convertPDFToImages(input: URL, output: URL, settings: ConversionSettings, progress: @escaping @Sendable (Double) -> Void) async throws {
        guard let magick = DependencyChecker.magickPath else {
            throw ConversionError.dependencyMissing("imagemagick")
        }

        let outputExt = output.pathExtension.lowercased()
        let dir = output.deletingLastPathComponent()
        let baseName = output.deletingPathExtension().lastPathComponent
        let outputPattern = dir.appendingPathComponent("\(baseName)-%d.\(outputExt)").path
        let args = ["-density", "200", input.path, "-quality", "\(settings.imageQuality)", outputPattern]
        try await runProcess(executablePath: magick, arguments: args, progress: progress)

        // Verify at least one output page was created
        let contents = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        let produced = contents.filter { $0.lastPathComponent.hasPrefix(baseName + "-") && $0.pathExtension.lowercased() == outputExt }
        guard !produced.isEmpty else {
            throw ConversionError.conversionFailed("No pages were extracted from the PDF")
        }
    }

    private func convertImageToPDF(input: URL, output: URL, settings: ConversionSettings, progress: @escaping @Sendable (Double) -> Void) async throws {
        guard let magick = DependencyChecker.magickPath else {
            throw ConversionError.dependencyMissing("imagemagick")
        }

        let args = [input.path, "-quality", "\(settings.imageQuality)", output.path]
        try await runProcess(executablePath: magick, arguments: args, progress: progress)

        guard FileManager.default.fileExists(atPath: output.path) else {
            throw ConversionError.conversionFailed("PDF output was not created")
        }
    }

    // MARK: - Document conversions

    private func convertDocument(input: URL, output: URL, inputExt: String, outputExt: String, progress: @escaping @Sendable (Double) -> Void) async throws {
        // Try textutil first (built-in macOS, no dependencies needed)
        // textutil supports: txt, html, rtf, rtfd, doc, docx, wordml, odt, webarchive
        let textutilInputs: Set<String> = ["txt", "html", "rtf", "doc", "docx", "odt", "webarchive"]
        let textutilOutputs: Set<String> = ["txt", "html", "rtf", "doc", "docx", "odt"]

        if textutilInputs.contains(inputExt) && textutilOutputs.contains(outputExt),
           let textutil = DependencyChecker.textutilPath {
            let args = ["-convert", textutilFormat(for: outputExt), "-output", output.path, input.path]
            try await runProcess(executablePath: textutil, arguments: args, progress: progress)

            guard FileManager.default.fileExists(atPath: output.path) else {
                throw ConversionError.conversionFailed("Output file was not created")
            }
            return
        }

        // Document -> PDF: prefer LibreOffice for accurate rendering, fall back to native
        if outputExt == "pdf" && textutilInputs.contains(inputExt) {
            if let soffice = DependencyChecker.sofficePath {
                try await convertWithLibreOffice(soffice: soffice, input: input, output: output, outputExt: outputExt, progress: progress)
                return
            }
            try await convertDocumentToPDFNative(input: input, output: output, progress: progress)
            return
        }

        // For everything else (spreadsheets, presentations, epub), use LibreOffice
        guard let soffice = DependencyChecker.sofficePath else {
            // If converting between textutil-compatible formats but textutil is somehow missing, that's unexpected
            if textutilInputs.contains(inputExt) && textutilOutputs.contains(outputExt) {
                throw ConversionError.dependencyMissing("textutil (should be built into macOS)")
            }
            throw ConversionError.dependencyMissing("libreoffice (install with: brew install --cask libreoffice)")
        }

        try await convertWithLibreOffice(soffice: soffice, input: input, output: output, outputExt: outputExt, progress: progress)
    }

    /// Convert document to PDF using textutil -> HTML -> NSTextView print-to-PDF pipeline
    /// No external dependencies — uses only macOS built-in tools
    private func convertDocumentToPDFNative(input: URL, output: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        // Step 1: Convert document to HTML using textutil (preserves formatting)
        guard let textutil = DependencyChecker.textutilPath else {
            throw ConversionError.dependencyMissing("textutil (should be built into macOS)")
        }

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("FileConverter-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let htmlFile = tempDir.appendingPathComponent("converted.html")
        let args = ["-convert", "html", "-output", htmlFile.path, input.path]
        try await runProcess(executablePath: textutil, arguments: args, progress: { _ in })
        progress(0.3)

        guard FileManager.default.fileExists(atPath: htmlFile.path) else {
            throw ConversionError.conversionFailed("textutil failed to produce HTML")
        }

        // Step 2: Load the HTML as NSAttributedString and render to PDF via NSTextView
        try await MainActor.run {
            let htmlData = try Data(contentsOf: htmlFile)
            let attrString = try NSAttributedString(
                data: htmlData,
                options: [
                    .documentType: NSAttributedString.DocumentType.html,
                    .characterEncoding: String.Encoding.utf8.rawValue
                ],
                documentAttributes: nil
            )

            progress(0.5)

            // US Letter page dimensions
            let pageWidth: CGFloat = 612
            let pageHeight: CGFloat = 792
            let margin: CGFloat = 54 // ~0.75 inch margins
            let printableWidth = pageWidth - margin * 2
            let printableHeight = pageHeight - margin * 2

            // Create an NSTextView sized for the printable area
            let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: printableWidth, height: printableHeight))
            textView.isRichText = true
            textView.textStorage?.setAttributedString(attrString)
            textView.textContainer?.containerSize = NSSize(width: printableWidth, height: CGFloat.greatestFiniteMagnitude)
            textView.textContainer?.widthTracksTextView = true
            textView.layoutManager?.ensureLayout(for: textView.textContainer!)

            // Use NSPrintOperation to generate PDF
            let printInfo = NSPrintInfo()
            printInfo.paperSize = NSSize(width: pageWidth, height: pageHeight)
            printInfo.topMargin = margin
            printInfo.bottomMargin = margin
            printInfo.leftMargin = margin
            printInfo.rightMargin = margin
            printInfo.horizontalPagination = .fit
            printInfo.verticalPagination = .automatic
            printInfo.isHorizontallyCentered = false
            printInfo.isVerticallyCentered = false
            printInfo.jobDisposition = .save
            printInfo.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = output

            let printOp = NSPrintOperation(view: textView, printInfo: printInfo)
            printOp.showsPrintPanel = false
            printOp.showsProgressPanel = false

            progress(0.7)

            let success = printOp.run()

            if !success || !FileManager.default.fileExists(atPath: output.path) {
                throw ConversionError.conversionFailed("PDF rendering failed")
            }

            progress(1.0)
        }
    }

    private func textutilFormat(for ext: String) -> String {
        switch ext {
        case "docx": return "docx"
        case "doc": return "doc"
        case "odt": return "odt"
        case "rtf": return "rtf"
        case "txt": return "txt"
        case "html": return "html"
        default: return ext
        }
    }

    private func convertWithLibreOffice(soffice: String, input: URL, output: URL, outputExt: String, progress: @escaping @Sendable (Double) -> Void) async throws {
        // LibreOffice converts to a directory, so we use a temp dir and move the result
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("FileConverter-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        defer {
            try? FileManager.default.removeItem(at: tempDir)
        }

        let filterArg = libreOfficeFilter(for: outputExt)
        let args = [
            "--headless",
            "--norestore",
            "--convert-to", filterArg,
            "--outdir", tempDir.path,
            input.path
        ]

        try await runProcess(executablePath: soffice, arguments: args, progress: progress)

        // LibreOffice outputs to tempDir with the same base name but new extension
        let baseName = input.deletingPathExtension().lastPathComponent
        let convertedFile = tempDir.appendingPathComponent("\(baseName).\(outputExt)")

        guard FileManager.default.fileExists(atPath: convertedFile.path) else {
            // Sometimes LibreOffice uses a slightly different name, search for any file with the right extension
            let contents = try FileManager.default.contentsOfDirectory(at: tempDir, includingPropertiesForKeys: nil)
            if let match = contents.first(where: { $0.pathExtension.lowercased() == outputExt }) {
                try FileManager.default.moveItem(at: match, to: output)
                return
            }
            throw ConversionError.conversionFailed("LibreOffice did not produce output file")
        }

        try FileManager.default.moveItem(at: convertedFile, to: output)
    }

    private func libreOfficeFilter(for ext: String) -> String {
        switch ext {
        case "pdf": return "pdf"
        case "docx": return "docx:\"MS Word 2007 XML\""
        case "doc": return "doc"
        case "odt": return "odt"
        case "rtf": return "rtf"
        case "txt": return "txt"
        case "html": return "html"
        case "epub": return "epub"
        case "xlsx": return "xlsx"
        case "xls": return "xls"
        case "ods": return "ods"
        case "csv": return "csv"
        case "pptx": return "pptx"
        case "ppt": return "ppt"
        case "odp": return "odp"
        default: return ext
        }
    }

    // MARK: - Process runners

    private func buildEnv() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        let brewPaths = "/opt/homebrew/bin:/usr/local/bin"
        if let existingPath = env["PATH"] {
            env["PATH"] = "\(brewPaths):\(existingPath)"
        } else {
            env["PATH"] = brewPaths
        }
        return env
    }

    /// Run ffmpeg with real-time progress parsing from stdout (-progress pipe:1)
    private func runFFmpegWithProgress(executablePath: String, arguments: [String], duration: Double?, progress: @escaping @Sendable (Double) -> Void) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let process = Process()
            let stdoutPipe = Pipe()
            let stderrPipe = Pipe()

            process.executableURL = URL(fileURLWithPath: executablePath)
            process.arguments = arguments
            process.standardOutput = stdoutPipe
            process.standardError = stderrPipe
            process.environment = buildEnv()

            progress(0.02)

            // Parse progress from stdout in real-time
            if let duration = duration, duration > 0 {
                stdoutPipe.fileHandleForReading.readabilityHandler = { handle in
                    let data = handle.availableData
                    guard !data.isEmpty, let str = String(data: data, encoding: .utf8) else { return }

                    // Parse "out_time_us=12345678" lines
                    for line in str.components(separatedBy: "\n") {
                        if line.hasPrefix("out_time_us=") {
                            let value = line.replacingOccurrences(of: "out_time_us=", with: "")
                            if let us = Double(value), us > 0 {
                                let pct = min(0.95, us / 1_000_000.0 / duration)
                                progress(pct)
                            }
                        }
                    }
                }
            }

            process.terminationHandler = { proc in
                stdoutPipe.fileHandleForReading.readabilityHandler = nil

                if proc.terminationStatus == 0 {
                    progress(1.0)
                    continuation.resume()
                } else {
                    let errorData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                    let errorString = String(data: errorData, encoding: .utf8) ?? "Unknown error"
                    self.log(error: errorString, command: executablePath, arguments: arguments)
                    continuation.resume(throwing: ConversionError.conversionFailed(errorString))
                }
            }

            do {
                try process.run()
            } catch {
                continuation.resume(throwing: ConversionError.conversionFailed(error.localizedDescription))
            }
        }
    }

    /// Simple process runner (for magick/sips — no streaming progress)
    private func runProcess(executablePath: String, arguments: [String], progress: @escaping @Sendable (Double) -> Void) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let process = Process()
            let errorPipe = Pipe()

            process.executableURL = URL(fileURLWithPath: executablePath)
            process.arguments = arguments
            process.standardError = errorPipe
            process.standardOutput = FileHandle.nullDevice
            process.environment = buildEnv()

            progress(0.1)

            process.terminationHandler = { proc in
                if proc.terminationStatus == 0 {
                    progress(1.0)
                    continuation.resume()
                } else {
                    let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
                    let errorString = String(data: errorData, encoding: .utf8) ?? "Unknown error"
                    self.log(error: errorString, command: executablePath, arguments: arguments)
                    continuation.resume(throwing: ConversionError.conversionFailed(errorString))
                }
            }

            do {
                try process.run()
                progress(0.3)
            } catch {
                continuation.resume(throwing: ConversionError.conversionFailed(error.localizedDescription))
            }
        }
    }

    private nonisolated func log(error: String, command: String, arguments: [String]) {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/FileConverter")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let logFile = dir.appendingPathComponent("errors.log")
        let timestamp = ISO8601DateFormatter().string(from: Date())
        let entry = "[\(timestamp)] \(command) \(arguments.joined(separator: " "))\n\(error)\n\n"
        if let data = entry.data(using: .utf8) {
            if FileManager.default.fileExists(atPath: logFile.path) {
                if let handle = try? FileHandle(forWritingTo: logFile) {
                    handle.seekToEndOfFile()
                    handle.write(data)
                    handle.closeFile()
                }
            } else {
                try? data.write(to: logFile)
            }
        }
    }
}

enum ConversionError: LocalizedError {
    case fileNotFound(String)
    case unsupportedConversion(from: String, to: String)
    case dependencyMissing(String)
    case conversionFailed(String)
    case diskFull
    case permissionDenied(String)

    var errorDescription: String? {
        switch self {
        case .fileNotFound(let path):
            return "File not found: \(path)"
        case .unsupportedConversion(let from, let to):
            return "Unsupported conversion: \(from) -> \(to)"
        case .dependencyMissing(let dep):
            return "Missing dependency: \(dep). Install with: brew install \(dep)"
        case .conversionFailed(let msg):
            return "Conversion failed: \(msg)"
        case .diskFull:
            return "Disk is full. Free up space and try again."
        case .permissionDenied(let path):
            return "Permission denied: \(path)"
        }
    }
}
