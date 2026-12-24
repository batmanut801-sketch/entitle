import Foundation

/// Writes every step and parse error to Documents/entitle.log.txt.
enum EntitleLog {
    private static let queue = DispatchQueue(label: "com.frankie.entitle.log")
    private static let formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    static var fileURL: URL {
        AppPaths.documentsDirectory.appendingPathComponent("entitle.log.txt")
    }

    static func log(_ message: String) {
        queue.sync {
            let line = "[\(formatter.string(from: Date()))] \(message)\n"
            guard let data = line.data(using: .utf8) else { return }
            let fm = FileManager.default
            let url = fileURL
            if !fm.fileExists(atPath: url.path) {
                AppPaths.setup()
                fm.createFile(atPath: url.path, contents: data)
                return
            }
            if let handle = try? FileHandle(forWritingTo: url) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            }
        }
    }

    static func rotateIfNeeded() {
        queue.sync {
            let url = fileURL
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
                  let size = (attributes[.size] as? NSNumber)?.intValue,
                  size > 1_000_000 else { return }
            guard let data = try? Data(contentsOf: url) else { return }
            let keep = data.suffix(400_000)
            try? Data(keep).write(to: url, options: .atomic)
        }
    }
}
