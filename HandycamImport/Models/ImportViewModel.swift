import Foundation
import SwiftUI
import Observation
import UIKit

struct ImportBatchSummary: Identifiable {
    let id = UUID()
    let importedCount: Int
    let failedCount: Int
    let lastError: String?
}

@MainActor
@Observable
final class ImportViewModel {
    // Connected source
    var connectedFolderURL: URL?
    var pickedFileURLs: [URL] = []
    var volumeName: String = "Handycam"
    var cameraHint: String?
    private var scopedURLs: [URL] = []

    var hasActiveSource: Bool {
        connectedFolderURL != nil || !pickedFileURLs.isEmpty
    }

    // Library state
    var items: [MediaItem] = []
    var importedIDs: Set<String> = []
    var isScanning: Bool = false
    var scanError: String?

    // Filtering & Selection
    var activeFilter: MediaFilter = .all
    var isSelecting: Bool = false
    var selectedIDs: Set<String> = []

    // Settings
    var settings: ImportSettings = .load() {
        didSet { settings.save() }
    }

    // Active Import State
    var isImporting: Bool = false
    var importCurrentIndex: Int = 0
    var importTotalCount: Int = 0
    var importCurrentFileName: String = ""
    var importPhaseText: String = ""
    var importCurrentItemProgress: Double = 0
    var importSummary: ImportBatchSummary?

    // UI Presentation
    var showFolderImporter: Bool = false
    var showFilesImporter: Bool = false
    var pickerErrorMessage: String?
    var showSettings: Bool = false
    var previewItem: MediaItem?

    private let scanner = HandycamScanner()
    private var probeTask: Task<Void, Never>?
    private var importTask: Task<Void, Never>?

    var hasSavedBookmark: Bool {
        ImportHistoryStore.shared.restoreLastFolderURL() != nil
    }

    init() {
        importedIDs = ImportHistoryStore.shared.loadImportedIDs()
        Self.ensureAppDocumentsVisibleInFiles()
    }

    /// Creates the app's Documents folder with a tiny subfolder so "En mi iPhone > Handycam"
    /// immediately appears in the native iOS Files app (works even when sideloaded File Picker is broken).
    private static func ensureAppDocumentsVisibleInFiles() {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let inbox = docs.appendingPathComponent("Importar aqui", isDirectory: true)
        try? FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
    }

    func openLocalDocumentsFolder() {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        releaseCurrentAccess()
        connectedFolderURL = docs
        pickedFileURLs = []
        Task {
            await rescanCurrentFolder()
        }
    }

    // MARK: - Computed Views

    var filteredItems: [MediaItem] {
        let base: [MediaItem]
        switch activeFilter {
        case .all:
            base = items
        case .unimported:
            base = items.filter { !importedIDs.contains($0.id) }
        case .videos:
            base = items.filter { $0.kind == .video }
        case .photos:
            base = items.filter { $0.kind == .photo }
        }
        return base.sorted { lhs, rhs in
            if settings.sortNewestFirst {
                return lhs.creationDate > rhs.creationDate
            } else {
                return lhs.creationDate < rhs.creationDate
            }
        }
    }

    var daySections: [MediaDaySection] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: filteredItems) { item in
            calendar.startOfDay(for: item.creationDate)
        }

        let sortedDays = grouped.keys.sorted { lhs, rhs in
            settings.sortNewestFirst ? (lhs > rhs) : (lhs < rhs)
        }

        return sortedDays.map { day in
            let dayItems = grouped[day] ?? []
            let title = Self.formatDayTitle(day)
            let videos = dayItems.filter { $0.kind == .video }.count
            let photos = dayItems.filter { $0.kind == .photo }.count
            let subtitle = Self.formatCountSubtitle(videos: videos, photos: photos)
            return MediaDaySection(id: day, title: title, subtitle: subtitle, items: dayItems)
        }
    }

    var unimportedItems: [MediaItem] {
        items.filter { !importedIDs.contains($0.id) }
    }

    var videoCount: Int {
        items.filter { $0.kind == .video }.count
    }

    var photoCount: Int {
        items.filter { $0.kind == .photo }.count
    }

    var importOverallProgress: Double {
        guard importTotalCount > 0 else { return 0 }
        let completed = Double(max(importCurrentIndex - 1, 0))
        return min(max((completed + importCurrentItemProgress) / Double(importTotalCount), 0), 1)
    }

    // MARK: - Folder & File Connection / Scanning

    func openFolderPicker() {
        NativeDocumentPickerPresenter.shared.presentFolderPicker { [weak self] url in
            self?.connectFolder(url: url)
        }
    }

    func openFilePicker() {
        NativeDocumentPickerPresenter.shared.presentImportFilesPicker(allowsMultiple: true) { [weak self] urls in
            self?.connectFiles(urls: urls)
        }
    }

    func openSingleFilePicker() {
        NativeDocumentPickerPresenter.shared.presentImportFilesPicker(allowsMultiple: false) { [weak self] urls in
            self?.connectFiles(urls: urls)
        }
    }

    func handleFolderImporterResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            if let first = urls.first {
                connectFolder(url: first)
            }
        case .failure(let error):
            pickerErrorMessage = error.localizedDescription
        }
    }

    func handleFilesImporterResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            if !urls.isEmpty {
                connectFiles(urls: urls)
            }
        case .failure(let error):
            pickerErrorMessage = error.localizedDescription
        }
    }

    func handleIncomingURL(_ url: URL) {
        var isDir: ObjCBool = false
        let accessed = url.startAccessingSecurityScopedResource()
        let exists = FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
        if accessed {
            url.stopAccessingSecurityScopedResource()
        }
        if exists && isDir.boolValue {
            connectFolder(url: url)
        } else {
            connectFiles(urls: [url])
        }
    }

    func connectFolder(url: URL) {
        releaseCurrentAccess()

        if url.startAccessingSecurityScopedResource() {
            scopedURLs.append(url)
        }
        connectedFolderURL = url
        pickedFileURLs = []
        ImportHistoryStore.shared.saveFolderBookmark(for: url)
        Task {
            await rescanCurrentFolder()
        }
    }

    func connectFiles(urls: [URL]) {
        guard !urls.isEmpty else { return }
        releaseCurrentAccess()

        for url in urls {
            if url.startAccessingSecurityScopedResource() {
                scopedURLs.append(url)
            }
        }
        connectedFolderURL = nil
        pickedFileURLs = urls
        Task {
            await rescanCurrentFolder()
        }
    }

    func reconnectLastFolder() {
        guard let url = ImportHistoryStore.shared.restoreLastFolderURL() else {
            openFolderPicker()
            return
        }
        connectFolder(url: url)
    }

    func disconnectFolder() {
        probeTask?.cancel()
        releaseCurrentAccess()
        connectedFolderURL = nil
        pickedFileURLs = []
        items = []
        selectedIDs = []
        isSelecting = false
        cameraHint = nil
        scanError = nil
    }

    func rescanCurrentFolder() async {
        probeTask?.cancel()
        isScanning = true
        scanError = nil

        do {
            let result: HandycamScanner.ScanResult
            if let url = connectedFolderURL {
                result = try await scanner.scan(rootURL: url)
            } else if !pickedFileURLs.isEmpty {
                result = await scanner.scanFiles(urls: pickedFileURLs)
            } else {
                isScanning = false
                return
            }

            volumeName = result.volumeName
            cameraHint = result.detectedCameraHint
            items = result.items
            importedIDs = ImportHistoryStore.shared.loadImportedIDs()
            isScanning = false

            startBackgroundVideoProbing()
        } catch {
            isScanning = false
            scanError = error.localizedDescription
        }
    }

    private func startBackgroundVideoProbing() {
        let videoSnapshot = items.filter { $0.kind == .video }
        probeTask = Task { [weak self] in
            for video in videoSnapshot {
                if Task.isCancelled { return }
                let info = await MediaEngine.shared.probeVideo(url: video.url)
                if Task.isCancelled { return }
                await MainActor.run {
                    guard let self, let idx = self.items.firstIndex(where: { $0.id == video.id }) else { return }
                    self.items[idx].duration = info.duration
                    self.items[idx].resolution = info.resolution
                    self.items[idx].videoCodec = info.codec
                }
            }
        }
    }

    private func releaseCurrentAccess() {
        for url in scopedURLs {
            url.stopAccessingSecurityScopedResource()
        }
        scopedURLs.removeAll()
    }

    // MARK: - Selection

    func toggleSelection(for item: MediaItem) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if selectedIDs.contains(item.id) {
            selectedIDs.remove(item.id)
        } else {
            selectedIDs.insert(item.id)
        }
    }

    func toggleDaySelection(_ section: MediaDaySection) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let ids = Set(section.items.map(\.id))
        let allSelected = ids.isSubset(of: selectedIDs)
        if !isSelecting {
            isSelecting = true
        }
        if allSelected {
            selectedIDs.subtract(ids)
        } else {
            selectedIDs.formUnion(ids)
        }
    }

    func isDayFullySelected(_ section: MediaDaySection) -> Bool {
        let ids = Set(section.items.map(\.id))
        return !ids.isEmpty && ids.isSubset(of: selectedIDs)
    }

    func toggleSelectionMode() {
        withAnimation(.snappy) {
            isSelecting.toggle()
            if !isSelecting {
                selectedIDs.removeAll()
            }
        }
    }

    func selectAllVisible() {
        isSelecting = true
        selectedIDs = Set(filteredItems.map(\.id))
    }

    func clearSelection() {
        selectedIDs.removeAll()
    }

    // MARK: - Importing to iOS Photos

    func importSelected() {
        let targets = items.filter { selectedIDs.contains($0.id) }
        guard !targets.isEmpty else { return }
        startImportBatch(targets)
    }

    func importAllUnimported() {
        let targets = unimportedItems
        guard !targets.isEmpty else { return }
        startImportBatch(targets)
    }

    func importSingleItem(_ item: MediaItem) {
        startImportBatch([item])
    }

    func cancelImport() {
        importTask?.cancel()
        Task {
            await MediaEngine.shared.cancelAllConversions()
        }
    }

    private func startImportBatch(_ batch: [MediaItem]) {
        guard !isImporting else { return }
        isImporting = true
        importTotalCount = batch.count
        importCurrentIndex = 0
        importCurrentItemProgress = 0
        importCurrentFileName = ""
        importPhaseText = L10n.tr("progress.preparing")
        let currentSettings = settings

        importTask = Task { [weak self] in
            guard let self else { return }
            var successCount = 0
            var failCount = 0
            var lastError: String?

            // Request Photos permission up-front before converting anything
            let granted = await PhotosImporter.shared.requestPermission(needsAlbumAccess: currentSettings.saveToHandycamAlbum)
            guard granted else {
                await MainActor.run {
                    self.isImporting = false
                    self.importSummary = ImportBatchSummary(
                        importedCount: 0,
                        failedCount: batch.count,
                        lastError: PhotosImportError.permissionDenied.localizedDescription
                    )
                }
                return
            }

            for (index, item) in batch.enumerated() {
                if Task.isCancelled { break }

                await MainActor.run {
                    self.importCurrentIndex = index + 1
                    self.importCurrentFileName = item.fileName
                    self.importCurrentItemProgress = 0
                    self.importPhaseText = item.kind == .video && item.needsConversion
                        ? L10n.tr("progress.converting", item.formatBadge)
                        : L10n.tr("progress.preparing_item", item.kind.displayName.lowercased())
                }

                var temporaryURL: URL?
                do {
                    let finalURL: URL
                    if item.kind == .video {
                        let converted = try await MediaEngine.shared.convertForPhotos(
                            item: item,
                            settings: currentSettings
                        ) { progress in
                            Task { @MainActor in
                                self.importCurrentItemProgress = progress * 0.9
                            }
                        }
                        finalURL = converted
                        if converted != item.url {
                            temporaryURL = converted
                        }
                    } else {
                        finalURL = item.url
                        await MainActor.run {
                            self.importCurrentItemProgress = 0.5
                        }
                    }

                    if Task.isCancelled { break }

                    await MainActor.run {
                        self.importPhaseText = L10n.tr("progress.saving")
                        self.importCurrentItemProgress = 0.95
                    }

                    let album = currentSettings.saveToHandycamAlbum ? currentSettings.albumName : nil
                    try await PhotosImporter.shared.saveToPhotos(
                        fileURL: finalURL,
                        kind: item.kind,
                        creationDate: item.creationDate,
                        albumName: album
                    )

                    ImportHistoryStore.shared.markImported(item.id)
                    successCount += 1

                    await MainActor.run {
                        self.importedIDs.insert(item.id)
                        self.selectedIDs.remove(item.id)
                        self.importCurrentItemProgress = 1.0
                    }
                } catch is CancellationError {
                    break
                } catch MediaEngineError.cancelled {
                    break
                } catch {
                    failCount += 1
                    lastError = error.localizedDescription
                }

                if let temp = temporaryURL {
                    try? FileManager.default.removeItem(at: temp)
                }
            }

            await MediaEngine.shared.cleanupTemporaryExports()

            await MainActor.run {
                self.isImporting = false
                if self.selectedIDs.isEmpty {
                    self.isSelecting = false
                }
                if successCount > 0 || failCount > 0 {
                    UINotificationFeedbackGenerator().notificationOccurred(failCount == 0 ? .success : .warning)
                    self.importSummary = ImportBatchSummary(
                        importedCount: successCount,
                        failedCount: failCount,
                        lastError: lastError
                    )
                }
            }
        }
    }

    func resetImportHistory() {
        ImportHistoryStore.shared.clearHistory()
        importedIDs.removeAll()
    }

    // MARK: - Formatting Helpers

    private static func formatDayTitle(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return L10n.tr("day.today") }
        if cal.isDateInYesterday(date) { return L10n.tr("day.yesterday") }

        let df = DateFormatter()
        df.locale = Locale.current
        let sameYear = cal.component(.year, from: date) == cal.component(.year, from: Date())
        df.setLocalizedDateFormatFromTemplate(sameYear ? "MMMMd" : "yMMMMd")
        return df.string(from: date)
    }

    private static func formatCountSubtitle(videos: Int, photos: Int) -> String {
        var parts: [String] = []
        if videos > 0 {
            parts.append(videos == 1 ? L10n.tr("count.video.one") : L10n.tr("count.video.many", videos))
        }
        if photos > 0 {
            parts.append(photos == 1 ? L10n.tr("count.photo.one") : L10n.tr("count.photo.many", photos))
        }
        return parts.joined(separator: " · ")
    }
}
