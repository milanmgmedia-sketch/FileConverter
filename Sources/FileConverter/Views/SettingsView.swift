import SwiftUI

struct SettingsView: View {
    @Binding var settings: ConversionSettings
    let category: MediaCategory?
    @State private var isExpanded = false

    var body: some View {
        if category != nil {
            DisclosureGroup(isExpanded: $isExpanded) {
                settingsContent
                    .padding(.top, 4)
            } label: {
                HStack(spacing: 6) {
                    Text("Settings")
                        .font(.subheadline.weight(.medium))
                    Text(settingsSummary)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.5))
            )
        }
    }

    private var settingsSummary: String {
        switch category {
        case .video: return "CRF \(settings.videoCRF)"
        case .audio: return settings.audioBitrate
        case .image: return "\(settings.imageQuality)%"
        case .gif: return "\(settings.gifFPS) fps, \(settings.gifWidth)px"
        case .document, .spreadsheet, .presentation: return "Default"
        case .none: return ""
        }
    }

    @ViewBuilder
    private var settingsContent: some View {
        switch category {
        case .video:
            videoSettings
        case .audio:
            audioSettings
        case .image:
            imageSettings
        case .gif:
            gifSettings
        case .document, .spreadsheet, .presentation, .none:
            EmptyView()
        }
    }

    private var videoSettings: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsRow(label: "Quality (CRF)") {
                Slider(value: Binding(
                    get: { Double(settings.videoCRF) },
                    set: { settings.videoCRF = Int($0) }
                ), in: 0...51, step: 1)
                Text("\(settings.videoCRF)")
                    .font(.system(size: 11, design: .monospaced))
                    .frame(width: 24)
            }
            // Human-readable quality hint
            HStack(spacing: 0) {
                Text(qualityHint(for: settings.videoCRF))
                    .font(.caption2)
                    .foregroundColor(.secondary.opacity(0.7))
            }
        }
    }

    private func qualityHint(for crf: Int) -> String {
        switch crf {
        case 0...17: return "Near lossless - very large file"
        case 18...22: return "High quality"
        case 23...27: return "Good quality (recommended)"
        case 28...35: return "Lower quality - smaller file"
        default: return "Low quality - very small file"
        }
    }

    private var audioSettings: some View {
        SettingsRow(label: "Bitrate") {
            Picker("", selection: $settings.audioBitrate) {
                ForEach(ConversionSettings.audioBitrateOptions, id: \.self) { rate in
                    Text(rate).tag(rate)
                }
            }
            .labelsHidden()
            .frame(width: 90)
        }
    }

    private var imageSettings: some View {
        SettingsRow(label: "Quality") {
            Slider(value: Binding(
                get: { Double(settings.imageQuality) },
                set: { settings.imageQuality = Int($0) }
            ), in: 1...100, step: 1)
            Text("\(settings.imageQuality)%")
                .font(.system(size: 11, design: .monospaced))
                .frame(width: 32)
        }
    }

    private var gifSettings: some View {
        VStack(spacing: 8) {
            SettingsRow(label: "FPS") {
                Slider(value: Binding(
                    get: { Double(settings.gifFPS) },
                    set: { settings.gifFPS = Int($0) }
                ), in: 1...30, step: 1)
                Text("\(settings.gifFPS)")
                    .font(.system(size: 11, design: .monospaced))
                    .frame(width: 24)
            }
            SettingsRow(label: "Width") {
                Slider(value: Binding(
                    get: { Double(settings.gifWidth) },
                    set: { settings.gifWidth = Int($0) }
                ), in: 120...1920, step: 10)
                Text("\(settings.gifWidth)px")
                    .font(.system(size: 11, design: .monospaced))
                    .frame(width: 42)
            }
            SettingsRow(label: "Dither") {
                Picker("", selection: $settings.gifDitherMethod) {
                    ForEach(ConversionSettings.ditherMethods, id: \.self) { m in
                        Text(m.replacingOccurrences(of: "_", with: " ")).tag(m)
                    }
                }
                .labelsHidden()
                .frame(width: 130)
            }
        }
    }
}

// MARK: - Settings Row

private struct SettingsRow<Content: View>: View {
    let label: String
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
                .frame(width: 60, alignment: .trailing)
            content
        }
    }
}
