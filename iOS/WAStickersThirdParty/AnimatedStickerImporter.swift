import AVFoundation
import UIKit
import UniformTypeIdentifiers

/// Converts a bounded portion of a video, GIF or animated WebP into a compatible WebP.
enum AnimatedStickerImporter {
    static func isVideoFile(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return type.conforms(to: .movie) || type.conforms(to: .video)
    }

    static func load(_ url: URL) async throws -> Data {
        switch url.pathExtension.lowercased() {
        case "webp": return try animation(Data(contentsOf: url), alreadyWebP: true)
        case "gif": return try animation(Data(contentsOf: url), alreadyWebP: false)
        default: return try await video(url)
        }
    }

    private static func animation(_ input: Data, alreadyWebP: Bool) throws -> Data {
        if alreadyWebP, let valid = try? ImageData.imageDataIfCompliant(rawData: input, extensionType: .webp, isTray: false), valid.animated {
            return input
        }
        guard let decoder = YYImageDecoder(data: input, scale: 1), decoder.frameCount > 1, decoder.frameCount <= 10000 else {
            throw LibraryError.unsupportedMedia
        }
        var ends: [Double] = []
        var total = 0.0
        for index in 0..<decoder.frameCount {
            let duration = decoder.frameDuration(at: index)
            total += duration.isFinite && duration >= 0.008 ? duration : 0.1
            ends.append(total)
        }
        let duration = min(total, Double(Limits.MaxAnimatedStickerTotalDurationMS) / 1000)
        return try encode(duration: duration) { time in
            let index = ends.firstIndex(where: { $0 > time }) ?? (ends.count - 1)
            guard let image = decoder.frame(at: UInt(index), decodeForDisplay: true)?.image else { throw LibraryError.unsupportedMedia }
            return image
        }
    }

    private static func video(_ url: URL) async throws -> Data {
        let asset = AVURLAsset(url: url)
        let assetDuration = try await asset.load(.duration)
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        let seconds = CMTimeGetSeconds(assetDuration)
        guard seconds.isFinite, seconds > 0, !videoTracks.isEmpty else { throw LibraryError.unsupportedMedia }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 512, height: 512)
        // The default tolerance can select the same keyframe for many timestamps.
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let duration = min(seconds, Double(Limits.MaxAnimatedStickerTotalDurationMS) / 1000)
        return try encode(duration: duration) { time in
            let image = try generator.copyCGImage(at: CMTime(seconds: time, preferredTimescale: 600), actualTime: nil)
            return UIImage(cgImage: image)
        }
    }

    private static func encode(duration: Double, frame: (Double) throws -> UIImage) throws -> Data {
        guard duration.isFinite, duration >= 0.016 else { throw LibraryError.unsupportedMedia }
        let durationMS = Int((duration * 1000).rounded(.down))
        // Keep 10 fps while reducing quality and image detail before dropping frames.
        let attempts: [(fps: Double, resolution: CGFloat, quality: Float)] = [
            (10, 512, 60), (10, 512, 30), (10, 512, 10),
            (10, 320, 25), (10, 320, 10), (10, 192, 15),
            (8, 192, 15), (6, 192, 10), (6, 128, 10), (4, 128, 10)
        ]
        for attempt in attempts {
            let count = max(2, min(100, Int(ceil(duration * attempt.fps))))
            guard durationMS / count >= Limits.MinAnimatedStickerFrameDurationMS else { continue }
            guard let encoder = StickerWebPAnimationEncoder(width: 512, height: 512, quality: attempt.quality) else {
                throw LibraryError.unsupportedMedia
            }
            for index in 0..<count {
                try autoreleasepool {
                    let image = try frame((Double(index) + 0.5) * duration / Double(count))
                    guard image.size.width > 0, image.size.height > 0 else { throw LibraryError.unsupportedMedia }
                    let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = false
                    let reduced = UIGraphicsImageRenderer(size: CGSize(width: attempt.resolution, height: attempt.resolution), format: format).image { context in
                        context.cgContext.interpolationQuality = .high
                        let scale = min(attempt.resolution / image.size.width, attempt.resolution / image.size.height)
                        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
                        image.draw(in: CGRect(x: (attempt.resolution - size.width) / 2, y: (attempt.resolution - size.height) / 2, width: size.width, height: size.height))
                    }
                    let canvas = UIGraphicsImageRenderer(size: CGSize(width: 512, height: 512), format: format).image { _ in
                        reduced.draw(in: CGRect(x: 0, y: 0, width: 512, height: 512))
                    }
                    guard encoder.add(canvas, timestampMS: Int32(index * durationMS / count)) else {
                        throw LibraryError.unsupportedMedia
                    }
                }
            }
            if let output = encoder.finish(withDurationMS: Int32(durationMS)), output.count <= Limits.MaxAnimatedStickerFileSize,
               let valid = try? ImageData.imageDataIfCompliant(rawData: output, extensionType: .webp, isTray: false), valid.animated {
                return output
            }
        }
        throw LibraryError.animationTooLarge
    }
}
