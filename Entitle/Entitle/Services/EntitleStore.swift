import Foundation
import Combine

struct AlertInfo: Identifiable {
    let id = UUID()
    var title: String
    var message: String
}

struct EditTarget: Identifiable {
    let id = UUID()
    var key: String?
    var isNew: Bool
}

struct ExportResult: Identifiable {
    let id = UUID()
    var url: URL
    var fileName: String
    var keyCount: Int
    var savedAt: Date
    var savedFolder: String { "On My iPhone > Entitle" }
}

enum PickerMode: String, Identifiable {
    case ipa
    case entitlements
    var id: String { rawValue }
}

struct IPALoadOutcome: @unchecked Sendable {
    var storedURL: URL?
    var analysis: IPAAnalysis?
    var errorMessage: String?
}

struct EntitlementImportOutcome: @unchecked Sendable {
    var dictionary: [String: Any]?
    var errorMessage: String?
}

/// Common keys that can be added with one tap. Each keeps its real plist type.
enum CommonEntitlement: String, CaseIterable, Identifiable {
    case applicationIdentifier = "application-identifier"
    case teamIdentifier = "com.apple.developer.team-identifier"
    case getTaskAllow = "get-task-allow"
    case keychainAccessGroups = "keychain-access-groups"
    case applicationGroups = "com.apple.security.application-groups"
    case apsEnvironment = "aps-environment"
    case associatedDomains = "com.apple.developer.associated-domains"
    case icloudContainerIdentifiers = "com.apple.developer.icloud-container-identifiers"

    var id: String { rawValue }
    var key: String { rawValue }

    var typeLabel: String {
        switch self {
        case .applicationIdentifier, .teamIdentifier, .apsEnvironment:
            return "String"
        case .getTaskAllow:
            return "Boolean"
        case .keychainAccessGroups, .applicationGroups, .associatedDomains, .icloudContainerIdentifiers:
            return "Array of strings"
        }
    }

    var detail: String {
        switch self {
        case .applicationIdentifier: return "Team ID + bundle ID"
        case .teamIdentifier: return "Apple Developer team"
        case .getTaskAllow: return "Debug builds"
        case .keychainAccessGroups: return "Shared keychain groups"
        case .applicationGroups: return "App groups"
        case .apsEnvironment: return "development or production"
        case .associatedDomains: return "Universal links"
        case .icloudContainerIdentifiers: return "iCloud containers"
        }
    }

    @MainActor
    func defaultValue(store: EntitleStore) -> Any {
        switch self {
        case .applicationIdentifier:
            return store.suggestedApplicationIdentifier
        case .teamIdentifier:
            return store.suggestedTeamID ?? ""
        case .getTaskAllow:
            return true
        case .keychainAccessGroups:
            let appID = store.suggestedApplicationIdentifier
            return appID.isEmpty ? [String]() : [appID]
        case .applicationGroups:
            return [String]()
        case .apsEnvironment:
            return "development"
        case .associatedDomains:
            return [String]()
        case .icloudContainerIdentifiers:
            return [String]()
        }
    }
}

@MainActor
final class EntitleStore: ObservableObject {
    @Published var analysis: IPAAnalysis?
    @Published var sourceName: String?
    @Published var editingImportedFile = false
    @Published var appName = "app"
    @Published var entitlements: [String: Any] = [:]
    @Published var originalFromIPA: [String: Any] = [:]
    @Published var hasOriginalFromIPA = false
    @Published var busy = false
    @Published var statusText = ""
    @Published var alert: AlertInfo?
    @Published var editTarget: EditTarget?
    @Published var exportResult: ExportResult?
    @Published var lastExport: ExportResult?

    var sortedKeys: [String] { entitlements.keys.sorted() }

    var isShowingResults: Bool { analysis != nil || sourceName != nil }

    var suggestedTeamID: String? {
        if let team = analysis?.profileInfo.teamID, !team.isEmpty { return team }
        return nil
    }

    var suggestedApplicationIdentifier: String {
        if let appID = analysis?.profileInfo.applicationIdentifier, !appID.isEmpty { return appID }
        if let bundleID = analysis?.bundleID, !bundleID.isEmpty {
            if let team = suggestedTeamID { return "\(team).\(bundleID)" }
            return bundleID
        }
        return ""
    }

    // MARK: - Open and import

    func handlePicked(urls: [URL], mode: PickerMode) {
        guard let first = urls.first else { return }
        if urls.count > 1 {
            EntitleLog.log("Picker returned \(urls.count) files; using \(first.lastPathComponent)")
        }
        let ext = first.pathExtension.lowercased()
        if mode == .ipa {
            guard ext == "ipa" else {
                let message = "\"\(first.lastPathComponent)\" is not an .ipa file. Choose an .ipa file, or use Import .entitlements for a .plist file."
                EntitleLog.log("Rejected file: \(message)")
                alert = AlertInfo(title: "Not an IPA", message: message)
                return
            }
            openIPA(url: first, securityScoped: false)
        } else {
            if ext == "ipa" {
                openIPA(url: first, securityScoped: false)
            } else {
                importEntitlements(url: first, securityScoped: false)
            }
        }
    }

    func handleOpenURL(_ url: URL) {
        let ext = url.pathExtension.lowercased()
        EntitleLog.log("Share sheet opened: \(url.lastPathComponent)")
        if ext == "ipa" {
            openIPA(url: url, securityScoped: true)
        } else if ext == "entitlements" || ext == "plist" {
            importEntitlements(url: url, securityScoped: true)
        } else {
            let message = "\"\(url.lastPathComponent)\" is not an .ipa, .entitlements or .plist file."
            EntitleLog.log("Rejected shared file: \(message)")
            alert = AlertInfo(title: "Unsupported file", message: message)
        }
    }

    func openIPA(url: URL, securityScoped: Bool) {
        guard !busy else { return }
        busy = true
        statusText = "Reading IPA…"
        EntitleLog.log("Opening IPA: \(url.lastPathComponent)")

        Task {
            let accessed = securityScoped ? url.startAccessingSecurityScopedResource() : false
            let outcome = await Task.detached(priority: .userInitiated) { () -> IPALoadOutcome in
                do {
                    let stored = try AppPaths.copyIPA(from: url)
                    EntitleLog.log("Copied IPA into the app folder: \(stored.lastPathComponent)")
                    let result = EntitlementEngine.analyzeIPA(at: stored)
                    return IPALoadOutcome(storedURL: stored, analysis: result, errorMessage: nil)
                } catch {
                    return IPALoadOutcome(storedURL: nil, analysis: nil, errorMessage: error.localizedDescription)
                }
            }.value
            if accessed { url.stopAccessingSecurityScopedResource() }

            if let stored = outcome.storedURL, let result = outcome.analysis {
                applyAnalysis(result, storedURL: stored)
            } else {
                let message = outcome.errorMessage ?? "The IPA could not be opened."
                EntitleLog.log("IPA open failed: \(message)")
                alert = AlertInfo(title: "Could not open IPA", message: message)
            }
            busy = false
        }
    }

    private func applyAnalysis(_ result: IPAAnalysis, storedURL: URL) {
        analysis = result
        editingImportedFile = false
        sourceName = storedURL.lastPathComponent
        appName = result.appName
        entitlements = result.mergedEntitlements
        originalFromIPA = result.mergedEntitlements
        hasOriginalFromIPA = true
        EntitleLog.log("Loaded: app \(result.appName), \(entitlements.count) editable keys")
        if entitlements.isEmpty {
            EntitleLog.log("Note: no entitlements found. Notes: \(result.notes.joined(separator: " | "))")
        }
    }

    func importEntitlements(url: URL, securityScoped: Bool) {
        guard !busy else { return }
        busy = true
        statusText = "Reading file…"
        EntitleLog.log("Importing entitlements file: \(url.lastPathComponent)")

        Task {
            let accessed = securityScoped ? url.startAccessingSecurityScopedResource() : false
            let outcome = await Task.detached(priority: .userInitiated) { () -> EntitlementImportOutcome in
                do {
                    let data = try Data(contentsOf: url)
                    switch EntitlementPlist.parseEntitlementsFile(data) {
                    case .success(let dictionary):
                        EntitleLog.log("Parsed \(url.lastPathComponent): \(dictionary.count) keys")
                        return EntitlementImportOutcome(dictionary: dictionary, errorMessage: nil)
                    case .failure(let error):
                        return EntitlementImportOutcome(dictionary: nil, errorMessage: error.localizedDescription)
                    }
                } catch {
                    return EntitlementImportOutcome(dictionary: nil, errorMessage: error.localizedDescription)
                }
            }.value
            if accessed { url.stopAccessingSecurityScopedResource() }

            if let dictionary = outcome.dictionary {
                let name = url.lastPathComponent
                entitlements = dictionary
                sourceName = name
                editingImportedFile = true
                appName = EntitleStore.appNameFromEntitlementsFile(name)
                EntitleLog.log("Editing imported file \(name): \(dictionary.count) keys")
                if dictionary.isEmpty {
                    alert = AlertInfo(title: "File imported, but it is empty", message: "\"\(name)\" has no entitlement keys. Use Add key or the common entitlements to add some.")
                }
            } else {
                let message = outcome.errorMessage ?? "The file could not be read."
                EntitleLog.log("Import failed: \(message)")
                alert = AlertInfo(title: "Could not import file", message: message)
            }
            busy = false
        }
    }

    nonisolated static func appNameFromEntitlementsFile(_ fileName: String) -> String {
        var base = (fileName as NSString).deletingPathExtension
        if base.lowercased().hasPrefix("entitlements-") {
            base = String(base.dropFirst("entitlements-".count))
        }
        return AppPaths.sanitize(base)
    }

    // MARK: - Edit

    func setValue(key: String, value: Any) {
        guard !key.isEmpty else { return }
        entitlements[key] = value
    }

    func deleteKey(_ key: String) {
        guard entitlements[key] != nil else { return }
        entitlements.removeValue(forKey: key)
        EntitleLog.log("Deleted key \(key)")
    }

    func addCommon(_ item: CommonEntitlement) {
        guard entitlements[item.key] == nil else { return }
        let value = item.defaultValue(store: self)
        entitlements[item.key] = value
        EntitleLog.log("Added common key \(item.key) (\(EntitlementValues.typeName(value)))")
    }

    func resetToOriginal() {
        guard hasOriginalFromIPA else { return }
        entitlements = originalFromIPA
        editingImportedFile = false
        if let analysis {
            sourceName = analysis.ipaURL.lastPathComponent
            appName = analysis.appName
        }
        EntitleLog.log("Reset to the IPA's original entitlements: \(entitlements.count) keys")
        alert = AlertInfo(title: "Reset done", message: "The list is back to the IPA's original entitlements (\(entitlements.count) \(entitlements.count == 1 ? "key" : "keys")).")
    }

    // MARK: - Export

    func export() {
        guard !entitlements.isEmpty else {
            EntitleLog.log("Export stopped: the entitlements dictionary is empty, no file written")
            alert = AlertInfo(title: "Nothing to export", message: "The entitlements list is empty. Add at least one key before you export. No file was written.")
            return
        }
        do {
            let url = AppPaths.exportURL(appName: appName)
            let data = try EntitlementValues.xmlData(for: entitlements)
            try data.write(to: url, options: .atomic)
            let result = ExportResult(url: url, fileName: url.lastPathComponent, keyCount: entitlements.count, savedAt: Date())
            lastExport = result
            exportResult = result
            EntitleLog.log("Exported \(entitlements.count) keys to Documents/\(url.lastPathComponent) (\(data.count) bytes)")
        } catch {
            EntitleLog.log("Export failed: \(error.localizedDescription)")
            alert = AlertInfo(title: "Export failed", message: "The file could not be written: \(error.localizedDescription)")
        }
    }
}
