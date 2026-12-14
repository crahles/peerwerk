import Foundation

/// An empty selection follows macOS, including its per-app language preference.
struct AppLanguage {
    static let key = "appLanguage"
    static let system = AppLanguage("")
    static var current: AppLanguage { AppLanguage(UserDefaults.standard.string(forKey: key) ?? "") }

    let code: String
    let bundle: Bundle
    var locale: Locale { code.isEmpty ? .autoupdatingCurrent : Locale(identifier: code) }

    static func choices(in bundle: Bundle = .main) -> [String] {
        bundle.localizations.filter { $0 != "Base" }.sorted()
    }

    static func nativeName(_ code: String) -> String {
        let locale = Locale(identifier: code)
        return locale.localizedString(forIdentifier: code) ?? code
    }

    init(_ selection: String, in source: Bundle = .main) {
        guard Self.choices(in: source).contains(selection),
              let url = source.url(forResource: selection, withExtension: "lproj"),
              let language = Bundle(url: url) else {
            code = ""
            bundle = source
            return
        }
        code = selection
        bundle = language
    }

    // Foundation strings, unlike SwiftUI labels, don't automatically inherit the view's locale.
    func text(_ value: String.LocalizationValue) -> String {
        String(localized: value, bundle: bundle, locale: locale)
    }
}
