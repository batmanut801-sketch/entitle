import Foundation

/// Info taken from embedded.mobileprovision.
struct ProfileInfo: @unchecked Sendable {
    var applicationIdentifier: String?
    var teamID: String?
    var expirationDate: Date?
    var deviceCount: Int?
    var getTaskAllow: Bool?
    var profileName: String?
    var teamName: String?
}

/// Everything Entitle learned from one IPA file.
struct IPAAnalysis: @unchecked Sendable {
    var ipaURL: URL
    var appName: String
    var bundleID: String? = nil
    var version: String? = nil
    var build: String? = nil
    var executableName: String? = nil
    var profileFound: Bool = false
    /// True when embedded.mobileprovision is in the IPA but could not be read or parsed.
    var profileReadFailed: Bool = false
    var profileEntitlements: [String: Any] = [:]
    var signatureEntitlements: [String: Any]? = nil
    var profileInfo = ProfileInfo()
    var mergedEntitlements: [String: Any] = [:]
    var diffNotes: [String] = []
    var sourcesMatch: Bool = false
    var notes: [String] = []

    var hasEntitlements: Bool { !mergedEntitlements.isEmpty }
}

enum EntitlementKind: String, CaseIterable, Identifiable, Sendable {
    case string
    case bool
    case stringArray
    case integer
    case raw

    var id: String { rawValue }

    var title: String {
        switch self {
        case .string: return "String"
        case .bool: return "Boolean"
        case .stringArray: return "Array of strings"
        case .integer: return "Number"
        case .raw: return "Raw plist (dictionary, mixed array, data)"
        }
    }

    var shortTitle: String {
        switch self {
        case .string: return "String"
        case .bool: return "Bool"
        case .stringArray: return "Array"
        case .integer: return "Number"
        case .raw: return "Plist"
        }
    }
}

enum EntitlementValueError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        }
    }
}

/// Helpers that keep plist values in their real type while the user edits them.
enum EntitlementValues {
    /// Plist booleans are NSNumber values with objCType "c" (or "B"). Integers use "q", "i" or "l".
    static func isBool(_ value: Any) -> Bool {
        guard let number = value as? NSNumber else { return false }
        let type = String(cString: number.objCType)
        return type == "c" || type == "B"
    }

    static func bool(_ value: Any?) -> Bool {
        guard let value else { return false }
        if let number = value as? NSNumber { return number.boolValue }
        if let flag = value as? Bool { return flag }
        return false
    }

    static func string(_ value: Any?) -> String {
        if let text = value as? String { return text }
        if let number = value as? NSNumber {
            if isBool(number) { return number.boolValue ? "true" : "false" }
            return number.stringValue
        }
        return ""
    }

    static func stringArray(_ value: Any?) -> [String] {
        guard let array = value as? [Any] else { return [] }
        return array.compactMap { $0 as? String }
    }

    static func integer(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber, !isBool(number) else { return nil }
        let type = String(cString: number.objCType)
        if type == "d" || type == "f" { return nil }
        return number.intValue
    }

    static func kind(of value: Any) -> EntitlementKind {
        if isBool(value) { return .bool }
        if value is String { return .string }
        if let array = value as? [Any] {
            return array.allSatisfy { $0 is String } ? .stringArray : .raw
        }
        if let number = value as? NSNumber {
            let type = String(cString: number.objCType)
            if type == "d" || type == "f" { return .raw }
            return .integer
        }
        return .raw
    }

    static func typeName(_ value: Any) -> String {
        if isBool(value) { return "boolean" }
        if value is String { return "string" }
        if let array = value as? [Any] {
            return array.allSatisfy { $0 is String } ? "array of strings" : "array"
        }
        if value is [String: Any] { return "dictionary" }
        if value is Data { return "data" }
        if value is Date { return "date" }
        if value is NSNumber { return "number" }
        return "value"
    }

    /// Short text for a list row.
    static func summary(_ value: Any) -> String {
        switch kind(of: value) {
        case .bool:
            return bool(value) ? "true" : "false"
        case .string:
            let text = string(value)
            return text.isEmpty ? "(empty string)" : text
        case .stringArray:
            let items = stringArray(value)
            if items.isEmpty { return "(empty array)" }
            let joined = items.joined(separator: ", ")
            return joined.count > 220 ? String(joined.prefix(220)) + "…" : joined
        case .integer:
            return String(integer(value) ?? 0)
        case .raw:
            if let dictionary = value as? [String: Any] {
                return dictionary.isEmpty ? "(empty dictionary)" : "Dictionary · \(dictionary.count) \(dictionary.count == 1 ? "key" : "keys")"
            }
            if let array = value as? [Any] {
                return "Array · \(array.count) \(array.count == 1 ? "item" : "items")"
            }
            if let date = value as? Date {
                return prettyDate(date)
            }
            if let data = value as? Data {
                return "Data · \(data.count) bytes"
            }
            if let number = value as? NSNumber {
                return number.stringValue
            }
            return "\(value)"
        }
    }

    /// Writes a dictionary as an Apple XML plist (the .entitlements format).
    static func xmlData(for dictionary: [String: Any]) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: dictionary, format: .xml, options: 0)
    }

    /// Wraps one value as {"value": ...} so any plist value can be shown and edited as a full XML plist.
    static func rawXML(_ value: Any) -> String {
        let wrapper: [String: Any] = ["value": value]
        guard let data = try? PropertyListSerialization.data(fromPropertyList: wrapper, format: .xml, options: 0),
              let text = String(data: data, encoding: .utf8) else { return "" }
        return text
    }

    static func templateRawXML(for kind: EntitlementKind) -> String {
        if kind == .raw { return rawXML([String: Any]()) }
        return rawXML("")
    }

    static func parseRawXML(_ text: String) -> Result<Any, EntitlementValueError> {
        guard let data = text.data(using: .utf8), !data.isEmpty else {
            return .failure(.message("Paste a full XML plist with one dictionary key named \"value\"."))
        }
        do {
            let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
            guard let wrapper = plist as? [String: Any], let value = wrapper["value"] else {
                return .failure(.message("The XML plist must be a dictionary with one key named \"value\"."))
            }
            return .success(value)
        } catch {
            return .failure(.message("This is not a valid XML plist: \(error.localizedDescription)"))
        }
    }

    static func prettyDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    /// Compares two plist values, including nested arrays and dictionaries.
    static func same(_ first: Any, _ second: Any) -> Bool {
        let left = NSDictionary(dictionary: ["v": first])
        let right = NSDictionary(dictionary: ["v": second])
        return left.isEqual(right)
    }
}
