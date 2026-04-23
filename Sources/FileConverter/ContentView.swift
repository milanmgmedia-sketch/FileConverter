import SwiftUI
import UserNotifications
import AppKit

struct ContentView: View {
    @State private var droppedFiles: [URL] = []
    @State private var selectedFormat: String = ""
    @State private var outputDirectory: URL? = UserDefaults.standard.url(forKey: "lastOutputDirectory")
    @State private var settings = ConversionSettings()
    @State private var tasks: [ConversionTask] = []
    @State private var isConverting = false
    @State private var showDependencyAlert = false
    @State private var dependencyMessage = ""
    @State private var conversionDone = false

    private let engine = ConversionEngine()

    var inputCategory: MediaCategory? {
        guard let first = droppedFiles.first else { return nil }
        return FileTypeDetector.detectCategory(for: first)
    }

    var effectiveOutputDir: URL {
        outputDirectory ?? droppedFiles.first?.deletingLastPathComponent() ?? FileManager.default.homeDirectoryForCurrentUser
    }

    var settingsCategory: MediaCategory? {
        if selectedFormat == "gif" { return .gif }
        if FormatRegistry.videoFormats.contains(selectedFormat) { return .video }
        if FormatRegistry.audioFormats.contains(selectedFormat) { return .audio }
        if FormatRegistry.imageFormats.contains(selectedFormat) { return .image }
        // PDF output: use the input category to determine settings (doc->pdf shows no settings, image->pdf shows image settings)
        if selectedFormat == "pdf" { return inputCategory }
        if FormatRegistry.documentFormats.contains(selectedFormat) { return .document }
        if FormatRegistry.spreadsheetFormats.contains(selectedFormat) { return .spreadsheet }
        if FormatRegistry.presentationFormats.contains(selectedFormat) { return .presentation }
        return inputCategory
    }

    private var completedCount: Int {
        tasks.filter { if case .completed = $0.status { return true }; return false }.count
    }
    private var failedCount: Int {
        tasks.filter { if case .failed = $0.status { return true }; return false }.count
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 12)

            Divider()

            ScrollView {
                VStack(spacing: 14) {
                    DropZoneView(droppedFiles: $droppedFiles)

                    if !droppedFiles.isEmpty && !conversionDone {
                        FormatPickerView(inputFiles: droppedFiles, selectedFormat: $selectedFormat)

                        outputDirectoryRow

                        SettingsView(settings: $settings, category: settingsCategory)

                        convertButton
                    }

                    if !tasks.isEmpty {
                        resultsSection
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
            }
        }
        .frame(minWidth: 520, minHeight: 400)
        .background(Color(nsColor: .windowBackgroundColor))
        .alert("Missing Dependencies", isPresented: $showDependencyAlert) {
            Button("Install with Homebrew") { installDependencies() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(dependencyMessage)
        }
        .onAppear {
            requestNotificationPermission()
        }
        .onChange(of: droppedFiles) { newFiles in
            // Auto-select first available format when files change
            if let first = newFiles.first {
                let formats = FormatRegistry.outputFormats(for: first.pathExtension.lowercased())
                if selectedFormat.isEmpty || !formats.contains(selectedFormat) {
                    selectedFormat = formats.first ?? ""
                    dropLog("Auto-selected format: \(selectedFormat) from \(formats)")
                }
            } else {
                selectedFormat = ""
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text("File Converter")
                    .font(.title2.bold())
                if isConverting {
                    Text("Converting...")
                        .font(.caption)
                        .foregroundColor(.orange)
                } else if conversionDone {
                    Text("\(completedCount) converted\(failedCount > 0 ? ", \(failedCount) failed" : "")")
                        .font(.caption)
                        .foregroundColor(failedCount > 0 ? .orange : .green)
                }
            }
            Spacer()
            Button(action: openFilePicker) {
                Image(systemName: "folder.badge.plus")
                    .font(.system(size: 16))
            }
            .buttonStyle(.plain)
            .foregroundColor(.secondary)
            .keyboardShortcut("o", modifiers: .command)
            .help("Open files (⌘O)")
        }
    }

    // MARK: - Output directory

    private var outputDirectoryRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "folder")
                .font(.system(size: 11))
                .foregroundColor(.secondary.opacity(0.6))
            Text(abbreviatePath(effectiveOutputDir.path))
                .font(.caption)
                .lineLimit(1)
                .truncationMode(.head)
                .foregroundColor(.secondary)
            Spacer()
            Button("Change") {
                pickOutputDirectory()
            }
            .font(.caption)
            .buttonStyle(.plain)
            .foregroundColor(.accentColor)
        }
        .padding(.horizontal, 4)
    }

    private func abbreviatePath(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }

    // MARK: - Convert button

    private var convertButton: some View {
        Button(action: startConversion) {
            HStack(spacing: 8) {
                if isConverting {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 12, weight: .semibold))
                }
                Text(isConverting ? "Converting \(droppedFiles.count) file\(droppedFiles.count == 1 ? "" : "s")..." : "Convert")
                    .fontWeight(.medium)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 2)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(isConverting || selectedFormat.isEmpty || droppedFiles.isEmpty)
        .keyboardShortcut(.return, modifiers: .command)
    }

    // MARK: - Results

    private var resultsSection: some View {
        VStack(spacing: 0) {
            HStack {
                Text(conversionDone ? "Results" : "Progress")
                    .font(.subheadline.weight(.medium))
                Spacer()
                if conversionDone {
                    HStack(spacing: 12) {
                        if completedCount > 0 {
                            Button(action: revealAllInFinder) {
                                HStack(spacing: 3) {
                                    Image(systemName: "folder")
                                        .font(.system(size: 10))
                                    Text("Show in Finder")
                                        .font(.caption)
                                }
                            }
                            .buttonStyle(.plain)
                            .foregroundColor(.accentColor)
                        }
                        Button(action: resetForNewConversion) {
                            HStack(spacing: 3) {
                                Image(systemName: "plus")
                                    .font(.system(size: 10))
                                Text("Convert More")
                                    .font(.caption)
                            }
                        }
                        .buttonStyle(.plain)
                        .foregroundColor(.accentColor)
                    }
                }
            }
            .padding(.bottom, 6)

            VStack(spacing: 1) {
                ForEach(tasks) { task in
                    ConversionProgressView(task: task)
                }
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.5))
            )
        }
    }

    // MARK: - Actions

    private func openFilePicker() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.message = "Select files to convert"
        if panel.runModal() == .OK {
            var added = false
            for url in panel.urls {
                if (FileTypeDetector.isSupported(url) || FileTypeDetector.isPDF(url)),
                   !droppedFiles.contains(url) {
                    droppedFiles.append(url)
                    added = true
                }
            }
            if added {
                conversionDone = false
                tasks.removeAll()
            }
        }
    }

    private func pickOutputDirectory() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = "Choose output folder"
        panel.directoryURL = effectiveOutputDir
        if panel.runModal() == .OK, let url = panel.url {
            outputDirectory = url
            UserDefaults.standard.set(url, forKey: "lastOutputDirectory")
        }
    }

    private func startConversion() {
        let inputExt = droppedFiles.first?.pathExtension.lowercased() ?? ""
        dropLog("startConversion: inputExt=\(inputExt) selectedFormat=\(selectedFormat) inputCategory=\(String(describing: inputCategory))")
        let isDocInput = (inputCategory == .document || inputCategory == .spreadsheet || inputCategory == .presentation)
        let isDocOutput = (FormatRegistry.documentFormats.contains(selectedFormat) ||
                          FormatRegistry.spreadsheetFormats.contains(selectedFormat) ||
                          FormatRegistry.presentationFormats.contains(selectedFormat))
        let isDocConversion = isDocInput || isDocOutput

        // Document conversions use textutil or LibreOffice, not ffmpeg/magick
        let needsFFmpeg = !isDocConversion && (inputCategory == .video || inputCategory == .audio || inputCategory == .gif ||
                          FormatRegistry.videoFormats.contains(selectedFormat) ||
                          FormatRegistry.audioFormats.contains(selectedFormat) ||
                          selectedFormat == "gif")
        let needsMagick = !isDocConversion && (inputCategory == .image ||
                          FormatRegistry.imageFormats.contains(selectedFormat) ||
                          (selectedFormat == "pdf" && !isDocInput))

        if needsFFmpeg && !DependencyChecker.isFFmpegAvailable {
            dependencyMessage = "ffmpeg is required for this conversion.\nInstall it with Homebrew?"
            showDependencyAlert = true
            return
        }
        if needsMagick && !DependencyChecker.isMagickAvailable {
            if !((inputExt == "heic" || inputExt == "heif") && (selectedFormat == "jpg" || selectedFormat == "png")) {
                dependencyMessage = "ImageMagick is required for this conversion.\nInstall it with Homebrew?"
                showDependencyAlert = true
                return
            }
        }
        // Document conversions: textutil handles doc<->doc, native rendering handles doc->PDF
        // LibreOffice only needed for spreadsheets, presentations, and epub
        if isDocConversion {
            let textutilCanHandle = FormatRegistry.textutilFormats.contains(inputExt) &&
                                   (FormatRegistry.textutilFormats.contains(selectedFormat) || selectedFormat == "pdf")
            if !textutilCanHandle && !DependencyChecker.isLibreOfficeAvailable {
                dependencyMessage = "LibreOffice is required for this conversion.\nInstall it with Homebrew?"
                showDependencyAlert = true
                return
            }
        }

        isConverting = true
        conversionDone = false
        tasks = droppedFiles.map { ConversionTask(inputURL: $0, outputFormat: selectedFormat, outputDirectory: effectiveOutputDir) }

        Task {
            for task in tasks {
                await MainActor.run { task.status = .inProgress(0) }
                do {
                    try await engine.convert(
                        input: task.inputURL,
                        outputURL: task.outputURL,
                        settings: settings,
                        progress: { pct in
                            Task { @MainActor in
                                task.status = .inProgress(pct)
                            }
                        }
                    )
                    await MainActor.run { task.status = .completed(task.outputURL) }
                } catch {
                    await MainActor.run { task.status = .failed(error.localizedDescription) }
                }
            }
            await MainActor.run {
                isConverting = false
                conversionDone = true
                sendNotification()
            }
        }
    }

    private func resetForNewConversion() {
        withAnimation(.easeInOut(duration: 0.2)) {
            droppedFiles.removeAll()
            tasks.removeAll()
            selectedFormat = ""
            conversionDone = false
        }
    }

    private func revealAllInFinder() {
        let urls = tasks.compactMap { task -> URL? in
            if case .completed(let url) = task.status { return url }
            return nil
        }
        if !urls.isEmpty {
            NSWorkspace.shared.activateFileViewerSelecting(urls)
        }
    }

    private func installDependencies() {
        let script = "tell application \"Terminal\" to do script \"\(DependencyChecker.brewInstallCommand())\""
        if let appleScript = NSAppleScript(source: script) {
            var error: NSDictionary?
            appleScript.executeAndReturnError(&error)
        }
    }

    private func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func sendNotification() {
        let content = UNMutableNotificationContent()
        content.title = "File Converter"
        if failedCount > 0 {
            content.body = "\(completedCount) converted, \(failedCount) failed"
        } else {
            content.body = "\(completedCount) file\(completedCount == 1 ? "" : "s") converted successfully"
        }
        content.sound = .default

        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
