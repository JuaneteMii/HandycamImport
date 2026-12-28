import Foundation
import UniformTypeIdentifiers

enum MediaKind: String, Codable, Hashable, Sendable {
    case video
    case photo

    var displayName: String {
        switch self {
        case .video: return L10n.tr("media.video")
        case .photo: return L10n.tr("media.photo")
        }
    }
}

struct MediaItem: Identifiable, Hashable, Sendable {
    let id: String // Stable fingerprint: filename + size + modification timestamp
    let url: URL
    let fileName: String
    let fileExtension: String
    let kind: MediaKind
    let fileSize: Int64
    let creationDate: Date
    var duration: TimeInterval?
    var resolution: String?
    var videoCodec: String?
    var isInterlaced: Bool
    var needsConversion: Bool

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }

    var formattedDuration: String? {
        guard let duration, duration > 0 else { return nil }
        let totalSeconds = Int(duration.rounded())
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        } else {
            return String(format: "%d:%02d", minutes, seconds)
        }
    }

    var formatBadge: String {
        fileExtension.uppercased()
    }

    static func stableID(fileName: String, fileSize: Int64, date: Date) -> String {
        let ts = Int(date.timeIntervalSince1970)
        return "\(fileName)_\(fileSize)_\(ts)"
    }
}

struct MediaDaySection: Identifiable, Hashable {
    let id: Date // Start of day
    let title: String
    let subtitle: String
    let items: [MediaItem]
}

enum MediaFilter: String, CaseIterable, Identifiable {
    case all
    case unimported
    case videos
    case photos

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .all: return L10n.tr("filter.all")
        case .unimported: return L10n.tr("filter.new")
        case .videos: return L10n.tr("filter.videos")
        case .photos: return L10n.tr("filter.photos")
        }
    }

    var systemImage: String {
        switch self {
        case .all: return "photo.on.rectangle.angled"
        case .unimported: return "sparkles"
        case .videos: return "video.fill"
        case .photos: return "photo.fill"
        }
    }
}

enum VideoQualityPreset: String, CaseIterable, Identifiable, Codable {
    case high
    case balanced
    case archive

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .high: return L10n.tr("quality.high")
        case .balanced: return L10n.tr("quality.balanced")
        case .archive: return L10n.tr("quality.archive")
        }
    }

    var videoBitrateKbps: Int {
        switch self {
        case .balanced: return 4000
        case .high: return 6500
        case .archive: return 10000
        }
    }

    var descriptionText: String {
        switch self {
        case .balanced: return L10n.tr("quality.balanced.desc")
        case .high: return L10n.tr("quality.high.desc")
        case .archive: return L10n.tr("quality.archive.desc")
        }
    }
}

struct ImportSettings: Codable, Equatable {
    var deinterlace: Bool = true
    var fixAnamorphicAspect: Bool = true
    var quality: VideoQualityPreset = .high
    var saveToHandycamAlbum: Bool = true
    var albumName: String = "Handycam"
    var sortNewestFirst: Bool = true

    private static let key = "HandycamImportSettings.v1"

    static func load() -> ImportSettings {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode(ImportSettings.self, from: data) else {
            return ImportSettings()
        }
        return decoded
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}
