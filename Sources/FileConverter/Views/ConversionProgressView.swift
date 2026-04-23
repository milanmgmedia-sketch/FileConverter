import SwiftUI
import AppKit

struct ConversionProgressView: View {
    @ObservedObject var task: ConversionTask

    var body: some View {
        HStack(spacing: 10) {
            statusIcon
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(task.inputURL.lastPathComponent)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .font(.callout)
                    if case .completed = task.status {
                        Image(systemName: "arrow.right")
                            .font(.system(size: 8))
                            .foregroundColor(.secondary)
                        Text("\(task.fileName).\(task.outputFormat)")
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .font(.callout)
                            .foregroundColor(.secondary)
                    }
                }

                switch task.status {
                case .pending:
                    Text("Waiting...")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                case .inProgress(let pct):
                    ProgressView(value: pct)
                        .progressViewStyle(.linear)
                        .scaleEffect(y: 0.6)
                case .completed:
                    Text("Done")
                        .font(.caption2)
                        .foregroundColor(.green)
                case .failed(let error):
                    Text(cleanError(error))
                        .font(.caption2)
                        .foregroundColor(.red)
                        .lineLimit(1)
                        .help(error)
                }
            }

            Spacer()

            if case .completed(let url) = task.status {
                Button(action: { revealInFinder(url) }) {
                    Image(systemName: "folder")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("Show in Finder")
            }
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 4)
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch task.status {
        case .pending:
            Image(systemName: "clock")
                .font(.system(size: 13))
                .foregroundColor(.secondary.opacity(0.5))
        case .inProgress:
            ProgressView()
                .controlSize(.small)
        case .completed:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 14))
                .foregroundColor(.green)
        case .failed:
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 14))
                .foregroundColor(.red)
        }
    }

    private func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    private func cleanError(_ error: String) -> String {
        let lines = error.components(separatedBy: "\n").filter { !$0.isEmpty }
        if let last = lines.last, last.count < 120 {
            return last
        }
        return lines.first ?? error
    }
}
