import Foundation
import UniformTypeIdentifiers
import UIKit

/// Direct UIKit document picker presenter implementing both plural and singular
/// `UIDocumentPickerDelegate` methods with explicit `controller.dismiss(animated: true)`.
///
/// For `asCopy: true` picks, iOS deletes the temporary Inbox copies shortly after
/// `didPickDocumentsAt` returns, so we synchronously stage them into `Caches/PickedMedia`
/// (preserving their original modification dates) before returning.
@MainActor
final class NativeDocumentPickerPresenter: NSObject, UIDocumentPickerDelegate {
    static let shared = NativeDocumentPickerPresenter()

    private var onPickedURLs: (([URL]) -> Void)?
    private var onCancelled: (() -> Void)?
    private var currentPickIsCopy = false

    func presentImportFilesPicker(
        allowsMultiple: Bool,
        onPicked: @escaping ([URL]) -> Void,
        onCancel: (() -> Void)? = nil
    ) {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        picker.allowsMultipleSelection = allowsMultiple
        picker.shouldShowFileExtensions = true
        currentPickIsCopy = true
        present(picker, onPickedURLs: onPicked, onCancel: onCancel)
    }

    func presentFolderPicker(
        onPicked: @escaping (URL) -> Void,
        onCancel: (() -> Void)? = nil
    ) {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
        picker.allowsMultipleSelection = false
        picker.shouldShowFileExtensions = true
        currentPickIsCopy = false
        present(picker, onPickedURLs: { urls in
            if let first = urls.first {
                onPicked(first)
            }
        }, onCancel: onCancel)
    }

    private func present(
        _ picker: UIDocumentPickerViewController,
        onPickedURLs: @escaping ([URL]) -> Void,
        onCancel: (() -> Void)?
    ) {
        guard let presenter = Self.topMostViewController() else { return }
        self.onPickedURLs = onPickedURLs
        self.onCancelled = onCancel
        picker.delegate = self
        presenter.present(picker, animated: true)
    }

    // MARK: - Synchronous Staging for asCopy: true

    private nonisolated static func stageCopiedURLsIfNeeded(_ urls: [URL], isCopy: Bool) -> [URL] {
        guard isCopy else { return urls }
        let fm = FileManager.default
        guard let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first else { return urls }
        let sessionDir = caches
            .appendingPathComponent("PickedMedia", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? fm.createDirectory(at: sessionDir, withIntermediateDirectories: true)

        var staged: [URL] = []
        for url in urls {
            let attrs = try? fm.attributesOfItem(atPath: url.path)
            let dest = sessionDir.appendingPathComponent(url.lastPathComponent)
            try? fm.removeItem(at: dest)
            do {
                try fm.copyItem(at: url, to: dest)
                if let mdate = attrs?[.modificationDate] as? Date {
                    try? fm.setAttributes([.modificationDate: mdate], ofItemAtPath: dest.path)
                }
                staged.append(dest)
            } catch {
                // Fall back to original URL if copy fails
                staged.append(url)
            }
        }
        return staged
    }

    // MARK: - UIDocumentPickerDelegate

    nonisolated func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        // Stage synchronously BEFORE returning from delegate so iOS doesn't purge tmp/Inbox copies!
        let staged = Self.stageCopiedURLsIfNeeded(urls, isCopy: true)
        Task { @MainActor in
            let isCopy = self.currentPickIsCopy
            let finalURLs = isCopy ? staged : urls
            let callback = self.onPickedURLs
            self.onPickedURLs = nil
            self.onCancelled = nil
            controller.dismiss(animated: true) {
                callback?(finalURLs)
            }
        }
    }

    nonisolated func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentAt url: URL) {
        let staged = Self.stageCopiedURLsIfNeeded([url], isCopy: true)
        Task { @MainActor in
            let isCopy = self.currentPickIsCopy
            let finalURLs = isCopy ? staged : [url]
            let callback = self.onPickedURLs
            self.onPickedURLs = nil
            self.onCancelled = nil
            controller.dismiss(animated: true) {
                callback?(finalURLs)
            }
        }
    }

    nonisolated func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        Task { @MainActor in
            let callback = self.onCancelled
            self.onPickedURLs = nil
            self.onCancelled = nil
            controller.dismiss(animated: true) {
                callback?()
            }
        }
    }

    private static func topMostViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive }

        guard let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.flatMap(\.windows).first,
              var top = window.rootViewController else {
            return nil
        }
        while let presented = top.presentedViewController {
            top = presented
        }
        return top
    }
}
