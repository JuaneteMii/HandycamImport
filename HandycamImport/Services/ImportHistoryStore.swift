import Foundation

/// Tracks which Handycam files have already been imported to iOS Photos
/// and stores a security-scoped bookmark to the last connected USB folder.
final class ImportHistoryStore {
    static let shared = ImportHistoryStore()

    private let importedIDsKey = "HandycamImportedIDs.v1"
    private let lastBookmarkKey = "HandycamLastFolderBookmark.v1"

    func loadImportedIDs() -> Set<String> {
        let array = UserDefaults.standard.stringArray(forKey: importedIDsKey) ?? []
        return Set(array)
    }

    func markImported(_ id: String) {
        var set = loadImportedIDs()
        set.insert(id)
        UserDefaults.standard.set(Array(set), forKey: importedIDsKey)
    }

    func clearHistory() {
        UserDefaults.standard.removeObject(forKey: importedIDsKey)
    }

    func saveFolderBookmark(for url: URL) {
        if let data = try? url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(data, forKey: lastBookmarkKey)
        }
    }

    func restoreLastFolderURL() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: lastBookmarkKey) else { return nil }
        var isStale = false
        return try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &isStale)
    }
}
