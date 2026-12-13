import Foundation
import SeuratEngine
@preconcurrency import Vision

/// Reads the words in a picture (a sign, a document, a screenshot) with the
/// system's own text recognition, the one behind Live Text. It runs on the Mac or
/// iPad itself: nothing is sent anywhere.
enum TextFinder {
    /// Set once the careful reader has stalled, so later reads go straight to the
    /// quick one. (On some systems the careful reader waits forever.)
    @MainActor private static var carefulReaderStalls = false

    /// The picture's text, line by line from top to bottom, or "" if it has none.
    @MainActor
    static func text(in bitmap: Bitmap) async throws -> String {
        // Laid over white, as see-through parts would otherwise read as black.
        let image = bitmap.flattened(onto: Color32(red: 255, green: 255, blue: 255)).makeCGImage()
        if !carefulReaderStalls {
            if let text = try await read(image, level: .accurate, within: 6) { return text }
            carefulReaderStalls = true
        }
        return try await read(image, level: .fast, within: 30) ?? ""
    }

    /// Reads `image`, or gives nil if it takes longer than `seconds`.
    private static func read(_ image: CGImage, level: VNRequestTextRecognitionLevel,
                             within seconds: Double) async throws -> String? {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = level
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        let race = Race()
        return try await withCheckedThrowingContinuation { continuation in
            race.continuation = continuation
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try VNImageRequestHandler(cgImage: image).perform([request])
                    race.finish(.success(lines(of: request.results ?? [])))
                } catch {
                    race.finish(.failure(error))
                }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + seconds) {
                request.cancel()
                race.finish(.success(nil))
            }
        }
    }

    /// Whichever finishes first, reading or running out of time, gives the answer.
    private final class Race: @unchecked Sendable {
        private let lock = NSLock()
        var continuation: CheckedContinuation<String?, Error>?

        func finish(_ result: Result<String?, Error>) {
            lock.lock()
            let waiting = continuation
            continuation = nil
            lock.unlock()
            waiting?.resume(with: result)
        }
    }

    private static func lines(of observations: [VNRecognizedTextObservation]) -> String {
        var lines: [(box: CGRect, text: String)] = []
        for observation in observations {
            if let best = observation.topCandidates(1).first {
                lines.append((observation.boundingBox, best.string))
            }
        }
        // Vision measures from the bottom left: higher lines come first, and
        // pieces on the same line go left to right.
        lines.sort { a, b in
            let sameLine = abs(a.box.midY - b.box.midY) < min(a.box.height, b.box.height) / 2
            return sameLine ? a.box.minX < b.box.minX : a.box.midY > b.box.midY
        }
        return lines.map(\.text).joined(separator: "\n")
    }
}
