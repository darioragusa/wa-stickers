import AVFoundation

/// Extracts an MP4 audio track as a validated Ogg Opus sticker sound.
enum StickerAudioConverter {
    enum ConversionError: LocalizedError {
        case failed

        var errorDescription: String? {
            switch self {
            case .failed: return "Impossibile estrarre l'audio: verifica che il video contenga una traccia audio supportata."
            }
        }
    }

    static func opus(from url: URL) async throws -> Data {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw ConversionError.failed }
        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = CMTimeRange(start: .zero, duration: CMTime(seconds: 9.9, preferredTimescale: 48000))
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false
        ]
        let trackOutput = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
        guard reader.canAdd(trackOutput) else { throw ConversionError.failed }
        reader.add(trackOutput)
        guard reader.startReading() else { throw reader.error ?? ConversionError.failed }
        var pcm = Data()
        while let sample = trackOutput.copyNextSampleBuffer() {
            guard let block = CMSampleBufferGetDataBuffer(sample) else { throw ConversionError.failed }
            let size = CMBlockBufferGetDataLength(block)
            if size == 0 { continue }
            guard size <= 960000 - pcm.count else { throw ConversionError.failed }
            let offset = pcm.count
            pcm.count += size
            let status = pcm.withUnsafeMutableBytes { bytes in
                CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: size, destination: bytes.baseAddress!.advanced(by: offset))
            }
            guard status == kCMBlockBufferNoErr else { throw ConversionError.failed }
        }
        guard reader.status == .completed, !pcm.isEmpty, pcm.count % 2 == 0 else { throw reader.error ?? ConversionError.failed }
        var samples = [Int16](repeating: 0, count: pcm.count / 2)
        _ = samples.withUnsafeMutableBytes { pcm.copyBytes(to: $0) }
        let output = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("opus")
        defer { try? FileManager.default.removeItem(at: output) }
        let encoded = samples.withUnsafeBufferPointer { StickerEncodeOggOpus($0.baseAddress, UInt($0.count), output.path) }
        guard encoded else { throw ConversionError.failed }
        let data = try Data(contentsOf: output)
        _ = try SoundData.soundDataIfCompliant(rawData: data, extensionType: .opus)
        return data
    }
}
