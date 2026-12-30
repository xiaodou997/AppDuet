import Foundation

public enum Language: String, CaseIterable {
    case system
    case english = "en"
    case simplifiedChinese = "zh-Hans"

    public static let preferenceKey = "appduet.language"
    public static var preference: Language {
        get { Language(rawValue: UserDefaults.standard.string(forKey: preferenceKey) ?? "") ?? .system }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: preferenceKey) }
    }

    public func resolve(_ preferences: [String] = Locale.preferredLanguages) -> Language {
        guard self == .system else { return self }
        for value in preferences {
            switch value.split(whereSeparator: { $0 == "-" || $0 == "_" }).first?.lowercased() {
            case "zh": return .simplifiedChinese
            case "en": return .english
            default: continue
            }
        }
        return .english
    }

    public var label: String {
        switch self {
        case .system: return L("lang.system")
        case .english: return "English"
        case .simplifiedChinese: return "简体中文"
        }
    }
}

public enum Strings {
    // In a packaged app the same .lproj folders live in Contents/Resources.
    // SwiftPM places them in a separate bundle for tests and swift run.
    static let tables: [Language: [String: String]] = {
        var result: [Language: [String: String]] = [:]
        for language in Language.allCases where language != .system {
            func file(_ bundle: Bundle) -> URL? {
                for tag in [language.rawValue, language.rawValue.lowercased()] {
                    if let path = bundle.resourceURL?.appendingPathComponent(
                        tag + ".lproj/Localizable.strings"),
                        FileManager.default.fileExists(atPath: path.path)
                    {
                        return path
                    }
                }
                return nil
            }
            guard let url = file(Bundle.main) ?? file(Bundle.module),
                let data = try? Data(contentsOf: url),
                let table = try? PropertyListSerialization.propertyList(from: data, format: nil)
                    as? [String: String]
            else { continue }
            result[language] = table
        }
        return result
    }()

    // Numbered placeholders are evaluated once. A user label can contain braces or % signs.
    public static func text(_ key: String, language: Language, values: [String] = []) -> String {
        let template = tables[language.resolve()]?[key] ?? tables[.english]?[key] ?? key
        guard !values.isEmpty else { return template }
        var output = ""
        var rest = template[...]
        while let start = rest.firstIndex(of: "{"), let end = rest[start...].firstIndex(of: "}") {
            output += rest[..<start]
            if let n = Int(rest[rest.index(after: start)..<end]), values.indices.contains(n) {
                output += values[n]
            } else {
                output += rest[start...end]
            }
            rest = rest[rest.index(after: end)...]
        }
        return output + rest
    }
}

public func L(_ key: String, _ values: CustomStringConvertible...) -> String {
    Strings.text(key, language: Language.preference, values: values.map(\.description))
}
