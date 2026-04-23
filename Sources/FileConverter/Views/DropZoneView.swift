import SwiftUI
import UniformTypeIdentifiers
import AppKit

// MARK: - Debug logging

private let dropLogFile = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Desktop/fc_drop_log.txt")

func dropLog(_ msg: String) {
    let entry = "[\(ISO8601DateFormatter().string(from: Date()))] \(msg)\n"
    print("FC_DROP:", entry, terminator: "")
    if let data = entry.data(using: .utf8) {
        if FileManager.default.fileExists(atPath: dropLogFile.path) {
            if let handle = try? FileHandle(forWritingTo: dropLogFile) {
                handle.seekToEndOfFile()
                handle.write(data)
                handle.closeFile()
            }
        } else {
            try? data.write(to: dropLogFile)
        }
    }
}

// MARK: - Drop Zone with integrated drop handling

struct DropZoneView: View {
    @Binding var droppedFiles: [URL]
    @State private var isDropTargeted = false

    var body: some View {
        dropContent
            .frame(maxWidth: .infinity, minHeight: droppedFiles.isEmpty ? 180 : 100)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(
                        isDropTargeted ? Color.accentColor : Color.secondary.opacity(0.2),
                        style: StrokeStyle(lineWidth: isDropTargeted ? 2 : 1, dash: droppedFiles.isEmpty ? [6, 4] : [])
                    )
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(isDropTargeted ? Color.accentColor.opacity(0.04) : Color(nsColor: .controlBackgroundColor).opacity(0.5))
                    )
            )
            .animation(.easeInOut(duration: 0.15), value: isDropTargeted)
            .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                dropLog("onDrop fired with \(providers.count) providers")
                handleDrop(providers: providers)
                return true
            }
    }

    private var dropContent: some View {
        VStack(spacing: 0) {
            if !droppedFiles.isEmpty {
                HStack {
                    Text("\(droppedFiles.count) file\(droppedFiles.count == 1 ? "" : "s")")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                    Button("Clear All") {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            droppedFiles.removeAll()
                        }
                    }
                    .font(.caption)
                    .buttonStyle(.plain)
                    .foregroundColor(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 4)

                ScrollView {
                    VStack(spacing: 1) {
                        ForEach(droppedFiles, id: \.absoluteString) { url in
                            FileRow(url: url, onRemove: { removeFile(url) })
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 4)
                }
                .frame(maxHeight: 160)

                Divider()
                    .padding(.horizontal, 8)

                HStack(spacing: 6) {
                    Image(systemName: "plus.circle")
                        .foregroundColor(isDropTargeted ? .accentColor : .secondary)
                        .font(.system(size: 14))
                    Text("Drop more files or \u{2318}O")
                        .font(.caption)
                        .foregroundColor(isDropTargeted ? .accentColor : .secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(isDropTargeted ? Color.accentColor.opacity(0.08) : Color.clear)
                )
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
            } else {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: "arrow.down.doc.fill")
                        .font(.system(size: 40, weight: .light))
                        .foregroundColor(isDropTargeted ? .accentColor : .secondary.opacity(0.6))
                        .scaleEffect(isDropTargeted ? 1.15 : 1.0)
                        .animation(.easeInOut(duration: 0.2), value: isDropTargeted)
                    Text("Drop files to convert")
                        .font(.headline)
                        .foregroundColor(isDropTargeted ? .accentColor : .secondary)
                    Text("Video, audio, images, documents, and more")
                        .font(.caption)
                        .foregroundColor(.secondary.opacity(0.7))
                    Text("\u{2318}O to browse")
                        .font(.caption2)
                        .foregroundColor(.secondary.opacity(0.5))
                        .padding(.top, 2)
                }
                Spacer()
            }
        }
    }

    private func handleDrop(providers: [NSItemProvider]) {
        for provider in providers {
            dropLog("  provider types: \(provider.registeredTypeIdentifiers)")
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { data, error in
                if let error = error {
                    dropLog("  loadItem error: \(error)")
                    return
                }
                var resolvedURL: URL?

                // Try Data -> URL
                if let data = data as? Data {
                    if let rawURL = URL(dataRepresentation: data, relativeTo: nil) {
                        dropLog("  raw URL from data: \(rawURL)")
                        // CRITICAL: filePathURL converts file reference URLs to real file path URLs
                        resolvedURL = (rawURL as NSURL).filePathURL
                        dropLog("  filePathURL resolved: \(resolvedURL?.path ?? "nil")")
                    }
                }
                // Try URL directly
                if resolvedURL == nil, let url = data as? URL {
                    resolvedURL = (url as NSURL).filePathURL
                    dropLog("  direct URL: \(resolvedURL?.path ?? "nil")")
                }
                // Try String -> URL
                if resolvedURL == nil, let str = data as? String, let url = URL(string: str) {
                    resolvedURL = (url as NSURL).filePathURL
                    dropLog("  string URL: \(resolvedURL?.path ?? "nil")")
                }

                guard let url = resolvedURL else {
                    dropLog("  FAILED to resolve URL from provider")
                    return
                }

                dropLog("  FINAL resolved: \(url.path) ext=\(url.pathExtension)")

                DispatchQueue.main.async {
                    if (FileTypeDetector.isSupported(url) || FileTypeDetector.isPDF(url)),
                       !droppedFiles.contains(url) {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            droppedFiles.append(url)
                        }
                        dropLog("  ACCEPTED: \(url.lastPathComponent)")
                    } else {
                        dropLog("  REJECTED: \(url.lastPathComponent) supported=\(FileTypeDetector.isSupported(url)) pdf=\(FileTypeDetector.isPDF(url)) dup=\(droppedFiles.contains(url))")
                    }
                }
            }
        }
    }

    private func removeFile(_ url: URL) {
        withAnimation(.easeInOut(duration: 0.2)) {
            droppedFiles.removeAll { $0 == url }
        }
    }
}

// MARK: - File Row

private struct FileRow: View {
    let url: URL
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: iconForFile(url))
                .foregroundColor(colorForFile(url))
                .font(.system(size: 13))
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 0) {
                Text(url.lastPathComponent)
                    .font(.callout)
                    .lineLimit(1)
                    .truncationMode(.middle)
                HStack(spacing: 6) {
                    Text(url.pathExtension.uppercased())
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(.secondary)
                    if let size = fileSize(url) {
                        Text(size)
                            .font(.system(size: 9))
                            .foregroundColor(.secondary.opacity(0.7))
                    }
                }
            }
            Spacer()
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(.secondary.opacity(0.6))
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.3))
        )
    }

    private func fileSize(_ url: URL) -> String? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? UInt64 else { return nil }
        return ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }

    private func iconForFile(_ url: URL) -> String {
        guard let cat = FileTypeDetector.detectCategory(for: url) else {
            return FileTypeDetector.isPDF(url) ? "doc.richtext" : "doc"
        }
        switch cat {
        case .video: return "film"
        case .audio: return "waveform"
        case .image: return "photo"
        case .gif: return "photo.on.rectangle"
        case .document: return "doc.text"
        case .spreadsheet: return "tablecells"
        case .presentation: return "rectangle.on.rectangle"
        }
    }

    private func colorForFile(_ url: URL) -> Color {
        guard let cat = FileTypeDetector.detectCategory(for: url) else {
            return FileTypeDetector.isPDF(url) ? .red : .secondary
        }
        switch cat {
        case .video: return .purple
        case .audio: return .orange
        case .image: return .blue
        case .gif: return .green
        case .document: return .indigo
        case .spreadsheet: return .teal
        case .presentation: return .pink
        }
    }
}
