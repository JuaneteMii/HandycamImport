import Foundation
import ImageIO

/// Scans a connected USB Handycam / SD card folder for videos and photos.
/// Specifically tuned for Sony Handycam (DCR-SX30E, DCR-SR, HDR-CX, etc.),
/// JVC Everio (.MOD/.TOD), Panasonic, Canon, and standard DCIM cameras.
final class HandycamScanner: Sendable {
    static let legacyVideoExtensions: Set<String> = [
        "mpg", "mpeg", "mod", "tod", "mts", "m2ts", "avi", "dv", "vob", "ts", "asf", "wmv", "mkv", "3gp"
    ]

    static let nativeVideoExtensions: Set<String> = [
        "mp4", "mov", "m4v"
    ]

    static let photoExtensions: Set<String> = [
        "jpg", "jpeg", "png", "heic", "heif", "tif", "tiff"
    ]

    struct ScanResult: Sendable {
        let volumeName: String
        let detectedCameraHint: String?
        let items: [MediaItem]
    }

    func scan(rootURL: URL) async throws -> ScanResult {
        try await Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            let keys: [URLResourceKey] = [
                .isRegularFileKey,
                .isDirectoryKey,
                .fileSizeKey,
                .contentModificationDateKey,
                .creationDateKey,
                .nameKey
            ]

            var items: [MediaItem] = []
            var sawMPRoot = false
            var sawAVCHD = false
            var sawSDVideo = false
            var sawMSDCF = false

            guard let enumerator = fm.enumerator(
                at: rootURL,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else {
                return ScanResult(volumeName: rootURL.lastPathComponent, detectedCameraHint: nil, items: [])
            }

            while let next = enumerator.nextObject() as? URL {
                let name = next.lastPathComponent
                if name.hasPrefix("._") || name.hasPrefix(".") { continue }

                let upper = name.uppercased()
                if upper == "MP_ROOT" { sawMPRoot = true }
                if upper == "AVCHD" || upper == "BDMV" { sawAVCHD = true }
                if upper == "SD_VIDEO" { sawSDVideo = true }
                if upper.contains("MSDCF") { sawMSDCF = true }

                guard let values = try? next.resourceValues(forKeys: Set(keys)),
                      values.isRegularFile == true else {
                    continue
                }

                let ext = next.pathExtension.lowercased()
                let isLegacyVideo = Self.legacyVideoExtensions.contains(ext)
                let isNativeVideo = Self.nativeVideoExtensions.contains(ext)
                let isPhoto = Self.photoExtensions.contains(ext)

                guard isLegacyVideo || isNativeVideo || isPhoto else { continue }

                let fileSize = Int64(values.fileSize ?? 0)
                if fileSize < 1024 { continue } // Skip empty/corrupt stubs

                let kind: MediaKind = isPhoto ? .photo : .video
                let date = Self.extractBestDate(for: next, kind: kind, resourceValues: values)
                let id = MediaItem.stableID(fileName: name, fileSize: fileSize, date: date)

                let item = MediaItem(
                    id: id,
                    url: next,
                    fileName: name,
                    fileExtension: ext,
                    kind: kind,
                    fileSize: fileSize,
                    creationDate: date,
                    duration: nil,
                    resolution: nil,
                    videoCodec: nil,
                    isInterlaced: isLegacyVideo && (ext == "mpg" || ext == "mpeg" || ext == "mod" || ext == "mts" || ext == "m2ts"),
                    needsConversion: isLegacyVideo
                )
                items.append(item)
            }

            let hint: String?
            if sawMPRoot || sawMSDCF {
                hint = L10n.tr("status.sony_detected")
            } else if sawAVCHD {
                hint = L10n.tr("status.avchd_detected")
            } else if sawSDVideo {
                hint = L10n.tr("status.sd_detected")
            } else {
                hint = nil
            }

            let volumeName = rootURL.lastPathComponent.isEmpty ? L10n.tr("app.title") : rootURL.lastPathComponent
            return ScanResult(volumeName: volumeName, detectedCameraHint: hint, items: items)
        }.value
    }

    /// Scans an explicit list of user-picked files (fallback when choosing files directly instead of a folder).
    func scanFiles(urls: [URL]) async -> ScanResult {
        await Task.detached(priority: .userInitiated) {
            let keys: Set<URLResourceKey> = [
                .isRegularFileKey,
                .fileSizeKey,
                .contentModificationDateKey,
                .creationDateKey,
                .nameKey
            ]
            var items: [MediaItem] = []

            for url in urls {
                let name = url.lastPathComponent
                if name.hasPrefix("._") || name.hasPrefix(".") { continue }

                let ext = url.pathExtension.lowercased()
                let isLegacyVideo = Self.legacyVideoExtensions.contains(ext)
                let isNativeVideo = Self.nativeVideoExtensions.contains(ext)
                let isPhoto = Self.photoExtensions.contains(ext)
                guard isLegacyVideo || isNativeVideo || isPhoto else { continue }

                let values = (try? url.resourceValues(forKeys: keys)) ?? URLResourceValues()
                let fileSize = Int64(values.fileSize ?? 0)
                let kind: MediaKind = isPhoto ? .photo : .video
                let date = Self.extractBestDate(for: url, kind: kind, resourceValues: values)
                let id = MediaItem.stableID(fileName: name, fileSize: fileSize, date: date)

                items.append(MediaItem(
                    id: id,
                    url: url,
                    fileName: name,
                    fileExtension: ext,
                    kind: kind,
                    fileSize: fileSize,
                    creationDate: date,
                    duration: nil,
                    resolution: nil,
                    videoCodec: nil,
                    isInterlaced: isLegacyVideo && (ext == "mpg" || ext == "mpeg" || ext == "mod" || ext == "mts" || ext == "m2ts"),
                    needsConversion: isLegacyVideo
                ))
            }

            let rawFolder = urls.first?.deletingLastPathComponent().lastPathComponent ?? ""
            let isStagedUUID = UUID(uuidString: rawFolder) != nil || rawFolder.isEmpty
            let folderName = isStagedUUID ? L10n.tr("app.title") : rawFolder
            return ScanResult(volumeName: folderName, detectedCameraHint: L10n.tr("status.files_selected"), items: items)
        }.value
    }

    private static func extractBestDate(for url: URL, kind: MediaKind, resourceValues: URLResourceValues) -> Date {
        // 1. For photos, try EXIF DateTimeOriginal first
        if kind == .photo, let exifDate = readEXIFDate(from: url) {
            return exifDate
        }

        // 2. For .MOD / .MPG files, check if a .MOI sidecar exists (JVC/Panasonic/Canon/some Sony)
        if kind == .video, let moiDate = readMOISidecarDate(for: url) {
            return moiDate
        }

        // 3. Fall back to filesystem modification date (FAT32 Handycams like DCR-SX30E store recording time in mtime)
        if let mtime = resourceValues.contentModificationDate, mtime.timeIntervalSince1970 > 946684800 { // > year 2000
            return mtime
        }
        if let ctime = resourceValues.creationDate, ctime.timeIntervalSince1970 > 946684800 {
            return ctime
        }
        return Date()
    }

    private static func readEXIFDate(from url: URL) -> Date? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return nil
        }
        let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        let raw = (exif?[kCGImagePropertyExifDateTimeOriginal] as? String)
            ?? (exif?[kCGImagePropertyExifDateTimeDigitized] as? String)
            ?? (tiff?[kCGImagePropertyTIFFDateTime] as? String)
        guard let raw else { return nil }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.date(from: raw)
    }

    /// Parses standard camcorder .MOI sidecar binary header (bytes 6..13: big-endian YYYY, MM, DD, HH, mm, ss).
    private static func readMOISidecarDate(for videoURL: URL) -> Date? {
        let moiURL = videoURL.deletingPathExtension().appendingPathExtension("MOI")
        let lowerMoiURL = videoURL.deletingPathExtension().appendingPathExtension("moi")
        let target = FileManager.default.fileExists(atPath: moiURL.path) ? moiURL :
                     (FileManager.default.fileExists(atPath: lowerMoiURL.path) ? lowerMoiURL : nil)
        guard let target, let data = try? Data(contentsOf: target), data.count >= 14 else {
            return nil
        }
        let year = Int(data[6]) << 8 | Int(data[7])
        let month = Int(data[8])
        let day = Int(data[9])
        let hour = Int(data[10])
        let minute = Int(data[11])
        let second = Int(data[12])
        guard (1995...2099).contains(year), (1...12).contains(month), (1...31).contains(day) else {
            return nil
        }
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = hour
        comps.minute = minute
        comps.second = second
        return Calendar.current.date(from: comps)
    }
}
