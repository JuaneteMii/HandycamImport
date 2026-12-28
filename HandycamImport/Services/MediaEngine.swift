import Foundation
import UIKit
import AVFoundation
import ImageIO
import ffmpegkit

struct VideoProbeInfo: Sendable {
    let duration: TimeInterval?
    let resolution: String?
    let codec: String?
    let creationDate: Date?
}

enum MediaEngineError: LocalizedError {
    case conversionFailed(String)
    case cancelled
    case outputMissing

    var errorDescription: String? {
        switch self {
        case .conversionFailed(let msg): return L10n.tr("error.conversion_failed", msg)
        case .cancelled: return L10n.tr("error.cancelled")
        case .outputMissing: return L10n.tr("error.output_missing")
        }
    }
}

/// Handles thumbnails, FFprobe metadata, preview proxies, and hardware-accelerated
/// VideoToolbox H.264 + AAC transcoding for legacy Handycam formats (.MPG, .MOD, .MTS, .AVI, etc.).
actor MediaEngine {
    static let shared = MediaEngine()

    private let memoryCache = NSCache<NSString, UIImage>()
    private let thumbDir: URL
    private let previewDir: URL
    private let exportDir: URL

    init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        thumbDir = caches.appendingPathComponent("HandycamThumbnails", isDirectory: true)
        previewDir = caches.appendingPathComponent("HandycamPreviews", isDirectory: true)
        exportDir = FileManager.default.temporaryDirectory.appendingPathComponent("HandycamExports", isDirectory: true)

        try? FileManager.default.createDirectory(at: thumbDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: previewDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: exportDir, withIntermediateDirectories: true)

        memoryCache.countLimit = 400
    }

    // MARK: - Probe

    func probeVideo(url: URL) async -> VideoProbeInfo {
        await Task.detached(priority: .utility) {
            let session = FFprobeKit.getMediaInformation(url.path)
            guard let info = session?.getMediaInformation() else {
                return VideoProbeInfo(duration: nil, resolution: nil, codec: nil, creationDate: nil)
            }

            let duration = info.getDuration().flatMap { Double($0) }
            var resolution: String?
            var codec: String?

            if let streams = info.getStreams() as? [StreamInformation] {
                if let videoStream = streams.first(where: { $0.getType() == "video" }) {
                    codec = videoStream.getCodec()?.uppercased()
                    if let w = videoStream.getWidth(), let h = videoStream.getHeight() {
                        resolution = "\(w)×\(h)"
                    }
                }
            }

            var creationDate: Date?
            if let tags = info.getTags() as? [String: Any],
               let raw = tags["creation_time"] as? String {
                let iso = ISO8601DateFormatter()
                iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                creationDate = iso.date(from: raw)
                if creationDate == nil {
                    iso.formatOptions = [.withInternetDateTime]
                    creationDate = iso.date(from: raw)
                }
            }

            return VideoProbeInfo(duration: duration, resolution: resolution, codec: codec, creationDate: creationDate)
        }.value
    }

    // MARK: - Thumbnails

    func thumbnail(for item: MediaItem) async -> UIImage? {
        let key = item.id as NSString
        if let cached = memoryCache.object(forKey: key) {
            return cached
        }

        let diskURL = thumbDir.appendingPathComponent("\(safeFileName(item.id)).jpg")
        if let diskData = try? Data(contentsOf: diskURL),
           let image = UIImage(data: diskData) {
            memoryCache.setObject(image, forKey: key)
            return image
        }

        let generated: UIImage?
        switch item.kind {
        case .photo:
            generated = await generatePhotoThumbnail(url: item.url)
        case .video:
            if !item.needsConversion {
                if let native = await generateNativeVideoThumbnail(url: item.url) {
                    generated = native
                } else {
                    generated = await generateFFmpegThumbnail(url: item.url, outputURL: diskURL)
                }
            } else {
                generated = await generateFFmpegThumbnail(url: item.url, outputURL: diskURL)
            }
        }

        if let generated {
            memoryCache.setObject(generated, forKey: key)
            if !FileManager.default.fileExists(atPath: diskURL.path),
               let jpeg = generated.jpegData(compressionQuality: 0.78) {
                try? jpeg.write(to: diskURL)
            }
        }
        return generated
    }

    private func generatePhotoThumbnail(url: URL) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            if let source = CGImageSourceCreateWithURL(url as CFURL, nil) {
                let options: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 420
                ]
                if let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
                    return UIImage(cgImage: cgImage)
                }
            }
            if let data = try? Data(contentsOf: url) {
                return UIImage(data: data)
            }
            return nil
        }.value
    }

    private func generateNativeVideoThumbnail(url: URL) async -> UIImage? {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 420, height: 420)
        do {
            let (cgImage, _) = try await generator.image(at: CMTime(seconds: 0.2, preferredTimescale: 600))
            return UIImage(cgImage: cgImage)
        } catch {
            return nil
        }
    }

    /// Extracts a thumbnail from legacy camcorder video (.MPG, .MOD, .MTS, .AVI, etc.).
    /// Because ffmpeg-kit-spm `min` disables the `image2` muxer while keeping `mp4` +
    /// `h264_videotoolbox`, we encode a single hardware frame into a tiny temporary `.mp4`
    /// (~15 KB, ~30 ms) and decode it natively with `AVAssetImageGenerator`.
    private func generateFFmpegThumbnail(url: URL, outputURL: URL) async -> UIImage? {
        let tempMP4 = thumbDir.appendingPathComponent("thumb_\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: tempMP4) }

        let attempts: [[String]] = [
            // Attempt 1: 0.2s in, scaled cleanly to 420px wide, 1 frame -> hardware H.264 MP4
            [
                "-y", "-i", url.path,
                "-ss", "0.2", "-frames:v", "1", "-an",
                "-vf", "scale=420:-2",
                "-c:v", "h264_videotoolbox", "-allow_sw", "1", "-pix_fmt", "yuv420p",
                "-f", "mp4", tempMP4.path
            ],
            // Attempt 2: immediate frame 0 (for very short clips or unindexed MPEG-2 streams)
            [
                "-y", "-i", url.path,
                "-frames:v", "1", "-an",
                "-vf", "scale=420:-2",
                "-c:v", "h264_videotoolbox", "-allow_sw", "1", "-pix_fmt", "yuv420p",
                "-f", "mp4", tempMP4.path
            ],
            // Attempt 3: frame 0 with mpeg4 software encoder fallback
            [
                "-y", "-i", url.path,
                "-frames:v", "1", "-an",
                "-vf", "scale=420:-2",
                "-c:v", "mpeg4", "-pix_fmt", "yuv420p",
                "-f", "mp4", tempMP4.path
            ]
        ]

        for args in attempts {
            try? FileManager.default.removeItem(at: tempMP4)
            let session = FFmpegKit.execute(withArguments: args)
            if ReturnCode.isSuccess(session?.getReturnCode()),
               FileManager.default.fileExists(atPath: tempMP4.path),
               let img = await extractFirstFrame(from: tempMP4) {
                if let jpeg = img.jpegData(compressionQuality: 0.78) {
                    try? jpeg.write(to: outputURL)
                }
                return img
            }
        }
        return nil
    }

    private func extractFirstFrame(from mp4URL: URL) async -> UIImage? {
        let asset = AVURLAsset(url: mp4URL)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .positiveInfinity
        generator.requestedTimeToleranceAfter = .positiveInfinity
        generator.maximumSize = CGSize(width: 480, height: 480)
        do {
            let (cgImage, _) = try await generator.image(at: .zero)
            return UIImage(cgImage: cgImage)
        } catch {
            return nil
        }
    }

    // MARK: - Preview Proxy for Legacy Video

    func preparePreviewURL(
        for item: MediaItem,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        if !item.needsConversion {
            let asset = AVURLAsset(url: item.url)
            if (try? await asset.load(.isPlayable)) == true {
                return item.url
            }
        }

        let cachedPreview = previewDir.appendingPathComponent("\(safeFileName(item.id)).mp4")
        if FileManager.default.fileExists(atPath: cachedPreview.path) {
            return cachedPreview
        }

        let probe = await probeVideo(url: item.url)
        let totalMs = (probe.duration ?? item.duration ?? 0) * 1000.0

        let args = [
            "-y", "-i", item.url.path,
            "-vf", "yadif=0:-1:0,scale=trunc(ih*dar/2)*2:ih,setsar=1",
            "-c:v", "h264_videotoolbox", "-b:v", "3500k", "-allow_sw", "1", "-pix_fmt", "yuv420p",
            "-c:a", "aac", "-b:a", "128k", "-ac", "2", "-ar", "48000",
            "-movflags", "+faststart",
            cachedPreview.path
        ]

        try await runFFmpeg(arguments: args, totalDurationMs: totalMs, onProgress: onProgress)
        guard FileManager.default.fileExists(atPath: cachedPreview.path) else {
            throw MediaEngineError.outputMissing
        }
        return cachedPreview
    }

    // MARK: - Full Quality Conversion for Photos Library

    func convertForPhotos(
        item: MediaItem,
        settings: ImportSettings,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        if !item.needsConversion {
            let asset = AVURLAsset(url: item.url)
            if (try? await asset.load(.isPlayable)) == true {
                onProgress(1.0)
                return item.url
            }
        }

        let baseName = item.url.deletingPathExtension().lastPathComponent
        let outputURL = exportDir.appendingPathComponent("\(baseName)_\(UUID().uuidString.prefix(6)).mp4")
        try? FileManager.default.removeItem(at: outputURL)

        let probe = await probeVideo(url: item.url)
        let totalMs = (probe.duration ?? item.duration ?? 0) * 1000.0

        var filters: [String] = []
        if settings.deinterlace {
            filters.append("yadif=0:-1:0")
        }
        if settings.fixAnamorphicAspect {
            filters.append("scale=trunc(ih*dar/2)*2:ih")
            filters.append("setsar=1")
        }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        let dateMeta = iso.string(from: item.creationDate)

        var args: [String] = ["-y", "-i", item.url.path]
        if !filters.isEmpty {
            args.append(contentsOf: ["-vf", filters.joined(separator: ",")])
        }
        args.append(contentsOf: [
            "-c:v", "h264_videotoolbox",
            "-b:v", "\(settings.quality.videoBitrateKbps)k",
            "-allow_sw", "1",
            "-pix_fmt", "yuv420p",
            "-c:a", "aac",
            "-b:a", "192k",
            "-ac", "2",
            "-ar", "48000",
            "-metadata", "creation_time=\(dateMeta)",
            "-movflags", "+faststart",
            outputURL.path
        ])

        try await runFFmpeg(arguments: args, totalDurationMs: totalMs, onProgress: onProgress)

        guard FileManager.default.fileExists(atPath: outputURL.path) else {
            throw MediaEngineError.outputMissing
        }
        return outputURL
    }

    func cleanupTemporaryExports() {
        try? FileManager.default.removeItem(at: exportDir)
        try? FileManager.default.createDirectory(at: exportDir, withIntermediateDirectories: true)
    }

    func clearPreviewCache() {
        try? FileManager.default.removeItem(at: previewDir)
        try? FileManager.default.createDirectory(at: previewDir, withIntermediateDirectories: true)
    }

    func cancelAllConversions() {
        FFmpegKit.cancel()
    }

    // MARK: - Private FFmpeg Runner

    private func runFFmpeg(
        arguments: [String],
        totalDurationMs: Double,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            FFmpegKit.execute(
                withArgumentsAsync: arguments,
                withCompleteCallback: { session in
                    guard let session else {
                        continuation.resume(throwing: MediaEngineError.conversionFailed("Sesión nula"))
                        return
                    }
                    let rc = session.getReturnCode()
                    if ReturnCode.isSuccess(rc) {
                        onProgress(1.0)
                        continuation.resume()
                    } else if ReturnCode.isCancel(rc) {
                        continuation.resume(throwing: MediaEngineError.cancelled)
                    } else {
                        let tail = session.getAllLogsAsString()?.suffix(400) ?? "Código \(rc?.getValue() ?? -1)"
                        continuation.resume(throwing: MediaEngineError.conversionFailed(String(tail)))
                    }
                },
                withLogCallback: nil,
                withStatisticsCallback: { stats in
                    guard let stats, totalDurationMs > 0 else { return }
                    let currentMs = Double(stats.getTime())
                    let ratio = min(max(currentMs / totalDurationMs, 0.0), 0.99)
                    onProgress(ratio)
                }
            )
        }
    }

    private func safeFileName(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        return raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }.map(String.init).joined()
    }
}
