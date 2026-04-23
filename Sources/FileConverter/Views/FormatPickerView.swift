import SwiftUI

struct FormatPickerView: View {
    let inputFiles: [URL]
    @Binding var selectedFormat: String

    var availableFormats: [String] {
        guard let firstFile = inputFiles.first else { return [] }
        let ext = firstFile.pathExtension.lowercased()
        let formats = FormatRegistry.outputFormats(for: ext)

        if inputFiles.count > 1 {
            let commonFormats = inputFiles.dropFirst().reduce(Set(formats)) { result, url in
                let f = FormatRegistry.outputFormats(for: url.pathExtension.lowercased())
                return result.intersection(f)
            }
            return Array(commonFormats).sorted()
        }
        return formats
    }

    private var groupedFormats: [(String, [String])] {
        let formats = availableFormats
        var groups: [(String, [String])] = []

        let video = formats.filter { FormatRegistry.videoFormats.contains($0) }
        let audio = formats.filter { FormatRegistry.audioFormats.contains($0) }
        let image = formats.filter { FormatRegistry.imageFormats.contains($0) && $0 != "gif" }
        let document = formats.filter { FormatRegistry.documentFormats.contains($0) }
        let spreadsheet = formats.filter { FormatRegistry.spreadsheetFormats.contains($0) }
        let presentation = formats.filter { FormatRegistry.presentationFormats.contains($0) }
        let categorized = Set(video + audio + image + document + spreadsheet + presentation)
        let other = formats.filter { !categorized.contains($0) }

        if !document.isEmpty { groups.append(("Doc", document)) }
        if !spreadsheet.isEmpty { groups.append(("Sheet", spreadsheet)) }
        if !presentation.isEmpty { groups.append(("Slides", presentation)) }
        if !video.isEmpty { groups.append(("Video", video)) }
        if !audio.isEmpty { groups.append(("Audio", audio)) }
        if !image.isEmpty { groups.append(("Image", image)) }
        if !other.isEmpty { groups.append(("Other", other)) }

        return groups
    }

    private var conversionLabel: String {
        guard let first = inputFiles.first else { return "" }
        let inputCat = FormatRegistry.category(for: first.pathExtension.lowercased())
        let outputCat = FormatRegistry.category(for: selectedFormat)

        if inputCat == .video && outputCat == .audio {
            return "Extract audio"
        } else if inputCat == .video && selectedFormat == "gif" {
            return "Create GIF"
        } else if inputCat == .gif && outputCat == .video {
            return "GIF to video"
        } else if selectedFormat == "pdf" {
            return "Export to PDF"
        } else if first.pathExtension.lowercased() == "pdf" {
            return "PDF to images"
        }
        return ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Convert to")
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(.primary)
                if !conversionLabel.isEmpty {
                    Text(conversionLabel)
                        .font(.caption)
                        .foregroundColor(.secondary.opacity(0.7))
                }
                Spacer()
            }

            if !availableFormats.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(groupedFormats, id: \.0) { group in
                        HStack(alignment: .top, spacing: 6) {
                            Text(group.0)
                                .font(.system(size: 9, weight: .medium))
                                .foregroundColor(.secondary.opacity(0.5))
                                .frame(width: 36, alignment: .trailing)
                                .padding(.top, 5)

                            FlowLayout(spacing: 4) {
                                ForEach(group.1, id: \.self) { format in
                                    FormatChip(
                                        format: format,
                                        isSelected: format == selectedFormat,
                                        action: { selectedFormat = format }
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
        .onChange(of: inputFiles) { _ in
            if !availableFormats.contains(selectedFormat), let first = availableFormats.first {
                selectedFormat = first
            }
        }
        .onAppear {
            if selectedFormat.isEmpty, let first = availableFormats.first {
                selectedFormat = first
            }
        }
    }
}

// MARK: - Format Chip

private struct FormatChip: View {
    let format: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(format.uppercased())
                .font(.system(size: 11, weight: isSelected ? .semibold : .regular, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(isSelected ? Color.accentColor : Color(nsColor: .controlBackgroundColor))
                )
                .foregroundColor(isSelected ? .white : .primary)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Flow Layout

struct FlowLayout: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = layout(proposal: proposal, subviews: subviews)
        return result.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = layout(proposal: proposal, subviews: subviews)
        for (index, position) in result.positions.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + position.x, y: bounds.minY + position.y), proposal: .unspecified)
        }
    }

    private func layout(proposal: ProposedViewSize, subviews: Subviews) -> (size: CGSize, positions: [CGPoint]) {
        let maxWidth = proposal.width ?? .infinity
        var positions: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxX: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth && x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            positions.append(CGPoint(x: x, y: y))
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
            maxX = max(maxX, x)
        }

        return (CGSize(width: maxX, height: y + rowHeight), positions)
    }
}
