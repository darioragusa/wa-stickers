import AVFoundation
import UIKit

/// Converts a bounded portion of a video, GIF or animated WebP into a compatible WebP.
enum AnimatedStickerImporter {
    static func load(_ url: URL) async throws -> Data {
        switch url.pathExtension.lowercased() {
        case "mp4": return try await video(url)
        case "webp": return try animation(Data(contentsOf: url), alreadyWebP: true)
        case "gif": return try animation(Data(contentsOf: url), alreadyWebP: false)
        default: throw LibraryError.unsupportedMedia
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
        let duration = min(seconds, Double(Limits.MaxAnimatedStickerTotalDurationMS) / 1000)
        return try encode(duration: duration) { time in
            let image = try generator.copyCGImage(at: CMTime(seconds: time, preferredTimescale: 600), actualTime: nil)
            return UIImage(cgImage: image)
        }
    }

    private static func encode(duration: Double, frame: (Double) throws -> UIImage) throws -> Data {
        guard duration.isFinite, duration >= 0.016 else { throw LibraryError.unsupportedMedia }
        let count = max(2, min(100, Int(ceil(duration * 10))))
        let frameDuration = floor(duration * 1000 / Double(count)) / 1000
        guard frameDuration >= 0.008 else { throw LibraryError.unsupportedMedia }
        for quality: CGFloat in [0.75, 0.5, 0.3, 0.15] {
            guard let encoder = YYImageEncoder(type: .webP) else { throw LibraryError.unsupportedMedia }
            encoder.lossless = false
            encoder.quality = quality
            encoder.loopCount = 0
            for index in 0..<count {
                try autoreleasepool {
                    let image = try frame((Double(index) + 0.5) * duration / Double(count))
                    guard image.size.width > 0, image.size.height > 0 else { throw LibraryError.unsupportedMedia }
                    let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = false
                    let canvas = UIGraphicsImageRenderer(size: CGSize(width: 512, height: 512), format: format).image { _ in
                        let scale = min(512 / image.size.width, 512 / image.size.height)
                        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
                        image.draw(in: CGRect(x: (512 - size.width) / 2, y: (512 - size.height) / 2, width: size.width, height: size.height))
                    }
                    encoder.add(canvas, duration: frameDuration)
                }
            }
            if let output = encoder.encode(), output.count <= Limits.MaxAnimatedStickerFileSize,
               let valid = try? ImageData.imageDataIfCompliant(rawData: output, extensionType: .webp, isTray: false), valid.animated {
                return output
            }
        }
        throw LibraryError.animationTooLarge
    }
}
