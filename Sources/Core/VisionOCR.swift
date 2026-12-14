import Foundation
import UIKit
import Vision

enum VisionOCR {
    enum OCRError: LocalizedError {
        case invalidImage
        var errorDescription: String? { "无法读取图片像素数据" }
    }

    static func recognizeText(from image: UIImage) async throws -> String {
        guard let cgImage = normalizedCGImage(from: image) else {
            throw OCRError.invalidImage
        }
        return try await Task.detached(priority: .userInitiated) {
            try performRecognition(cgImage: cgImage)
        }.value
    }

    private static func performRecognition(cgImage: CGImage) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        request.usesLanguageCorrection = true

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try handler.perform([request])

        let observations = request.results ?? []
        let lines = observations.compactMap { $0.topCandidates(1).first?.string.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return lines.joined(separator: "\n")
    }

    private static func normalizedCGImage(from image: UIImage) -> CGImage? {
        if image.imageOrientation == .up, let cg = image.cgImage {
            return cg
        }
        let renderer = UIGraphicsImageRenderer(size: image.size)
        let normalized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
        return normalized.cgImage
    }
}
