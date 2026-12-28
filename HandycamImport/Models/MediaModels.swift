import Foundation
import UniformTypeIdentifiers

enum MediaKind: String, Codable, Hashable, Sendable {
    case video
    case photo

    var displayName: String {
        switch self {
        case .video: return "Vídeo"
        case .photo: return "Foto"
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
    case all = "Todos"
    case unimported = "Nuevos"
    case videos = "Vídeos"
    case photos = "Fotos"

    var id: String { rawValue }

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
    case high = "Alta (recomendado)"
    case balanced = "Equilibrada"
    case archive = "Máxima (archivo)"

    var id: String { rawValue }

    var videoBitrateKbps: Int {
        switch self {
        case .balanced: return 4000
        case .high: return 6500
        case .archive: return 10000
        }
    }

    var descriptionText: String {
        switch self {
        case .balanced: return "4 Mbps · H.264 · Archivos más ligeros"
        case .high: return "6,5 Mbps · H.264 · Ideal para Sony Handycam 576i/480i y HD"
        case .archive: return "10 Mbps · H.264 · Máxima fidelidad original"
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
