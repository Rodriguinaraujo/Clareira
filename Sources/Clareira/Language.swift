import Foundation

enum AppLanguage: String, CaseIterable {
    case automatic, portuguese = "pt", english = "en"
    static let key = "ClareiraLanguage"

    func resolved(preferred: [String]) -> Self {
        guard self == .automatic else { return self }
        guard let first = preferred.first else { return .english }
        return Locale.Language(identifier: first).languageCode?.identifier == "pt" ? .portuguese : .english
    }

    private static let system = Self.automatic.resolved(preferred: Locale.preferredLanguages)

    static var current: Self {
        let selection = Self(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .automatic
        return selection == .automatic ? system : selection
    }

    static var locale: Locale {
        Locale(identifier: current == .portuguese ? "pt_BR" : "en_US")
    }

    var title: String {
        switch self {
        case .automatic: L("Automático")
        case .portuguese: L("Português")
        case .english: L("Inglês")
        }
    }

    static var homebrewURL: URL {
        URL(string: current == .portuguese ? "https://brew.sh/pt-br/" : "https://brew.sh/")!
    }

    // Use the same catalog in the standalone app and in SwiftPM builds.
    static let englishStrings: [String: String] = {
        var url = Bundle.main.url(forResource: "English", withExtension: "strings")
        #if SWIFT_PACKAGE
        if url == nil { url = Bundle.module.url(forResource: "English", withExtension: "strings") }
        #endif
        guard let url, let data = try? Data(contentsOf: url),
              let values = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String]
        else { return [:] }
        return values
    }()
}

// Portuguese source strings double as keys. Only format static templates,
// never paths, process names or text read from a user's files.
func L(_ key: String, _ values: Any...) -> String {
    let text = AppLanguage.current == .english ? AppLanguage.englishStrings[key] ?? key : key
    guard !values.isEmpty else { return text }
    return String(format: text, arguments: values.map { String(describing: $0) as NSString })
}
