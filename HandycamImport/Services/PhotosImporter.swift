import Foundation
import Photos

enum PhotosImportError: LocalizedError {
    case permissionDenied
    case saveFailed(String)

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Permiso denegado. Activa el acceso a Fotos en Ajustes > Handycam."
        case .saveFailed(let msg):
            return "No se pudo guardar en Fotos: \(msg)"
        }
    }
}

/// Saves imported photos and converted videos into the iOS Photos library,
/// preserving their original recording date and optionally organizing them in a "Handycam" album.
final class PhotosImporter: Sendable {
    static let shared = PhotosImporter()

    func requestPermission(needsAlbumAccess: Bool) async -> Bool {
        let level: PHAccessLevel = needsAlbumAccess ? .readWrite : .addOnly
        let current = PHPhotoLibrary.authorizationStatus(for: level)
        if current == .authorized || current == .limited {
            return true
        }
        let result = await PHPhotoLibrary.requestAuthorization(for: level)
        return result == .authorized || result == .limited
    }

    func saveToPhotos(
        fileURL: URL,
        kind: MediaKind,
        creationDate: Date,
        albumName: String?
    ) async throws {
        let wantsAlbum = (albumName?.isEmpty == false)
        let granted = await requestPermission(needsAlbumAccess: wantsAlbum)
        guard granted else {
            throw PhotosImportError.permissionDenied
        }

        let targetAlbum: PHAssetCollection?
        if let albumName, !albumName.isEmpty {
            targetAlbum = try? await fetchOrCreateAlbum(named: albumName)
        } else {
            targetAlbum = nil
        }

        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            request.creationDate = creationDate

            let options = PHAssetResourceCreationOptions()
            options.shouldMoveFile = false

            switch kind {
            case .photo:
                request.addResource(with: .photo, fileURL: fileURL, options: options)
            case .video:
                request.addResource(with: .video, fileURL: fileURL, options: options)
            }

            if let album = targetAlbum,
               let placeholder = request.placeholderForCreatedAsset,
               let albumChange = PHAssetCollectionChangeRequest(for: album) {
                albumChange.addAssets([placeholder] as NSArray)
            }
        }
    }

    private func fetchOrCreateAlbum(named name: String) async throws -> PHAssetCollection? {
        let fetchOptions = PHFetchOptions()
        fetchOptions.predicate = NSPredicate(format: "title = %@", name)
        if let existing = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: fetchOptions).firstObject {
            return existing
        }

        var localIdentifier: String?
        try await PHPhotoLibrary.shared().performChanges {
            let createRequest = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: name)
            localIdentifier = createRequest.placeholderForCreatedAssetCollection.localIdentifier
        }

        if let id = localIdentifier {
            return PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject
        }
        return nil
    }
}
