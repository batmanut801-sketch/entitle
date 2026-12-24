import Foundation

enum AppPaths {
    static var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static var appSupportDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Entitle", isDirectory: true)
    }

    /// Stored copies of picked IPAs, inside this app's own folder.
    static var ipaDirectory: URL {
        appSupportDirectory.appendingPathComponent("ipas", isDirectory: true)
    }

    static func setup() {
        let fm = FileManager.default
        for directory in [appSupportDirectory, ipaDirectory] {
            try? fm.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        if !fm.fileExists(atPath: EntitleLog.fileURL.path) {
            fm.createFile(atPath: EntitleLog.fileURL.path, contents: Data())
        }
    }

    /// Copies a picked IPA into the app's folder and returns the stored URL.
    static func copyIPA(from source: URL) throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: ipaDirectory, withIntermediateDirectories: true)
        let base = sanitize(source.deletingPathExtension().lastPathComponent)
        let destination = ipaDirectory.appendingPathComponent("\(base).ipa")
        if source.standardizedFileURL == destination.standardizedFileURL {
            return destination
        }
        if fm.fileExists(atPath: destination.path) {
            try fm.removeItem(at: destination)
        }
        try fm.copyItem(at: source, to: destination)
        return destination
    }

    /// Export path in Documents, which is On My iPhone > Entitle in the Files app.
    static func exportURL(appName: String) -> URL {
        documentsDirectory.appendingPathComponent("entitlements-\(sanitize(appName)).plist")
    }

    static func sanitize(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        var output = ""
        for scalar in name.unicodeScalars {
            if allowed.contains(scalar) {
                output.unicodeScalars.append(scalar)
            } else if scalar == " " {
                output.append("-")
            }
        }
        let trimmed = output.trimmingCharacters(in: CharacterSet(charactersIn: "-_."))
        return trimmed.isEmpty ? "app" : trimmed
    }
}
