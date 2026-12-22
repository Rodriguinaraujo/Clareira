import Foundation

@main
struct LanguageTests {
    static func main() {
        for code in ["pt", "pt-BR", "pt-PT", "pt_AO", "pt-MZ"] {
            precondition(AppLanguage.automatic.resolved(preferred: [code, "en"]) == .portuguese)
        }
        for code in ["en", "fr-CA", "es-ES", "de", "zh-Hant", "ja", "es-BR"] {
            precondition(AppLanguage.automatic.resolved(preferred: [code, "pt-BR"]) == .english)
        }
        precondition(AppLanguage.automatic.resolved(preferred: []) == .english)
        precondition(AppLanguage.english.resolved(preferred: ["pt"]) == .english)
        precondition(AppLanguage.portuguese.resolved(preferred: ["en"]) == .portuguese)

        let translations = AppLanguage.englishStrings
        precondition(translations["Visão geral"] == "Overview")
        for (key, value) in translations {
            precondition(!value.isEmpty)
            precondition(key.components(separatedBy: "%@").count == value.components(separatedBy: "%@").count)
        }
        precondition(AppLanguage.current.rawValue == CommandLine.arguments.last)
        let english = AppLanguage.current == .english
        precondition(L("Giro %@%%", 70) == (english ? "Speed 70%" : "Giro 70%"))
        precondition(L("Seleção • %@ de %@", 2, 3) == (english ? "Selected • 2 of 3" : "Seleção • 2 de 3"))
        print("Idioma • \(AppLanguage.current.rawValue) • \(translations.count) traduções verificadas")
    }
}
