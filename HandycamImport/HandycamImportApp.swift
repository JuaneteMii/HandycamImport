import SwiftUI
import UIKit

@main
struct HandycamImportApp: App {
    init() {
        UINavigationBar.appearance(whenContainedInInstancesOf: [UIDocumentBrowserViewController.self]).tintColor = nil
        UINavigationBar.appearance(whenContainedInInstancesOf: [UIDocumentPickerViewController.self]).tintColor = nil
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
