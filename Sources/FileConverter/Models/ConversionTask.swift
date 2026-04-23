import Foundation

enum ConversionStatus: Equatable {
    case pending
    case inProgress(Double)   // progress 0.0-1.0
    case completed(URL)       // output URL
    case failed(String)       // error message
}

@MainActor
class ConversionTask: ObservableObject, Identifiable {
    let id = UUID()
    let inputURL: URL
    var outputFormat: String
    var outputDirectory: URL

    @Published var status: ConversionStatus = .pending

    var inputExtension: String {
        inputURL.pathExtension.lowercased()
    }

    var fileName: String {
        inputURL.deletingPathExtension().lastPathComponent
    }

    var outputURL: URL {
        outputDirectory.appendingPathComponent("\(fileName).\(outputFormat)")
    }

    init(inputURL: URL, outputFormat: String, outputDirectory: URL? = nil) {
        self.inputURL = inputURL
        self.outputFormat = outputFormat
        self.outputDirectory = outputDirectory ?? inputURL.deletingLastPathComponent()
    }
}
