import Foundation

enum MediaCategory: String, CaseIterable, Identifiable {
    case video
    case audio
    case image
    case gif
    case document
    case spreadsheet
    case presentation

    var id: String { rawValue }
}

struct ConversionSettings: Equatable {
    // Video
    var videoCRF: Int = 23          // 0-51, lower = better quality
    var videoPreset: String = "medium"

    // Audio
    var audioBitrate: String = "192k"
    static let audioBitrateOptions = ["128k", "192k", "256k", "320k"]

    // Image
    var imageQuality: Int = 100     // 1-100

    // GIF
    var gifFPS: Int = 10
    var gifWidth: Int = 480
    var gifDitherMethod: String = "bayer"
    static let ditherMethods = ["bayer", "floyd_steinberg", "sierra2", "none"]
}
