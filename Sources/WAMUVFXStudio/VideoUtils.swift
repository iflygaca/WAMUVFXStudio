import AVFoundation
import Foundation

enum VideoUtils {
    struct PreparedUploadImage: Sendable {
        let data: Data
        let filename: String
        let mimeType: String
    }

    /// Downscales overly large images (e.g. 48MP iPhone shots) and encodes cleanly for Gradio upload.
    static func prepareUploadImage(from image: PlatformImage, baseName: String = "input") -> PreparedUploadImage? {
        let normalized = image.resizedIfNeeded(maxDimension: 1920)
        // Prefer PNG for crisp VFX fidelity, fall back to high-quality JPEG if PNG is very large (> 8 MB)
        if let png = normalized.encodedPNGData(), png.count <= 8_000_000 {
            return PreparedUploadImage(data: png, filename: "\(baseName).png", mimeType: "image/png")
        }
        if let jpeg = normalized.encodedJPEGData(quality: 0.92) {
            return PreparedUploadImage(data: jpeg, filename: "\(baseName).jpg", mimeType: "image/jpeg")
        }
        if let png = normalized.encodedPNGData() {
            return PreparedUploadImage(data: png, filename: "\(baseName).png", mimeType: "image/png")
        }
        return nil
    }

    static func extractFrame(from videoURL: URL, at seconds: Double) async throws -> PlatformImage {
        let asset = AVURLAsset(url: videoURL)
        let duration = try await asset.load(.duration)
        let totalSeconds = CMTimeGetSeconds(duration)
        let clampedSeconds = min(max(0, seconds), max(0, totalSeconds - 0.03))

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.05, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.05, preferredTimescale: 600)

        let targetTime = CMTime(seconds: clampedSeconds, preferredTimescale: 600)
        let (cgImage, _) = try await generator.image(at: targetTime)
        return PlatformImage.fromCGImage(cgImage)
    }

    static func extractLastFrame(from videoURL: URL) async throws -> PlatformImage {
        let asset = AVURLAsset(url: videoURL)
        let duration = try await asset.load(.duration)
        let targetSeconds = max(0, CMTimeGetSeconds(duration) - 0.05)

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero

        let targetTime = CMTime(seconds: targetSeconds, preferredTimescale: 600)
        let (cgImage, _) = try await generator.image(at: targetTime)
        return PlatformImage.fromCGImage(cgImage)
    }

    static func extractThumbnail(from videoURL: URL) async throws -> PlatformImage {
        let asset = AVURLAsset(url: videoURL)
        let duration = try await asset.load(.duration)
        let total = CMTimeGetSeconds(duration)
        let sampleTime = total.isFinite && total > 0.2 ? min(0.35, total * 0.25) : 0.0

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 640, height: 640)

        let targetTime = CMTime(seconds: sampleTime, preferredTimescale: 600)
        let (cgImage, _) = try await generator.image(at: targetTime)
        return PlatformImage.fromCGImage(cgImage)
    }

    static func videoDuration(of videoURL: URL) async -> Double? {
        let asset = AVURLAsset(url: videoURL)
        guard let duration = try? await asset.load(.duration) else { return nil }
        let seconds = CMTimeGetSeconds(duration)
        return seconds.isFinite && seconds > 0 ? seconds : nil
    }

    enum StitchError: LocalizedError {
        case insufficientClips
        case missingVideoTrack(String)
        case exportSessionUnavailable
        case exportFailed(String)

        var errorDescription: String? {
            switch self {
            case .insufficientClips:
                return "Select at least 2 clips to stitch."
            case .missingVideoTrack(let name):
                return "No video track found in \(name)."
            case .exportSessionUnavailable:
                return "Could not create AVAssetExportSession."
            case .exportFailed(let reason):
                return "Video stitching failed: \(reason)"
            }
        }
    }

    /// Concatenates multiple MP4 clips sequentially into a single MP4 file using AVMutableComposition.
    static func stitchVideos(urls: [URL]) async throws -> URL {
        guard urls.count >= 2 else {
            throw StitchError.insufficientClips
        }

        let composition = AVMutableComposition()
        guard let compositionVideoTrack = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else {
            throw StitchError.exportSessionUnavailable
        }

        var cursor = CMTime.zero
        var appliedTransform = false

        for url in urls {
            let asset = AVURLAsset(url: url)
            let videoTracks = try await asset.loadTracks(withMediaType: .video)
            guard let sourceTrack = videoTracks.first else {
                throw StitchError.missingVideoTrack(url.lastPathComponent)
            }

            let duration = try await asset.load(.duration)
            guard duration.isValid, CMTimeGetSeconds(duration) > 0 else { continue }

            let timeRange = CMTimeRange(start: .zero, duration: duration)
            try compositionVideoTrack.insertTimeRange(timeRange, of: sourceTrack, at: cursor)

            if !appliedTransform {
                let transform = try await sourceTrack.load(.preferredTransform)
                compositionVideoTrack.preferredTransform = transform
                appliedTransform = true
            }

            cursor = CMTimeAdd(cursor, duration)
        }

        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("wamu_stitched_\(UUID().uuidString).mp4")
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }

        guard let exportSession = AVAssetExportSession(
            asset: composition,
            presetName: AVAssetExportPresetHighestQuality
        ) else {
            throw StitchError.exportSessionUnavailable
        }
        exportSession.shouldOptimizeForNetworkUse = true

        if #available(macOS 15.0, iOS 18.0, *) {
            try await exportSession.export(to: outputURL, as: .mp4)
        } else {
            exportSession.outputURL = outputURL
            exportSession.outputFileType = .mp4
            await exportSession.export()
            if exportSession.status != .completed {
                let message = exportSession.error?.localizedDescription ?? "Unknown export error"
                throw StitchError.exportFailed(message)
            }
        }

        return outputURL
    }
}
