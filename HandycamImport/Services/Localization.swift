import Foundation

/// Lightweight localization helper backed by `.lproj/Localizable.strings`
/// (supports EN, ES, FR, DE, PT, IT, JA automatically via iOS system language).
enum L10n {
    static func tr(_ key: String) -> String {
        NSLocalizedString(key, comment: "")
    }

    static func tr(_ key: String, _ args: CVarArg...) -> String {
        String(format: NSLocalizedString(key, comment: ""), locale: Locale.current, arguments: args)
    }
}
