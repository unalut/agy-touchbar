import Foundation

enum Logger {
    private static let logURL = URL(fileURLWithPath: "/tmp/agy-touchbar.log")
    private static let queue = DispatchQueue(label: "de.sumaberlin.AGYTouchBar.logger")
    private static let formatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func reset() {
        queue.sync {
            let header = "=== AGYTouchBar launched at \(formatter.string(from: Date())) ===\n"
            try? header.data(using: .utf8)?.write(to: logURL, options: .atomic)
        }
    }

    static func log(_ message: String) {
        let line = "[\(formatter.string(from: Date()))] \(message)\n"
        queue.async {
            guard let data = line.data(using: .utf8) else { return }
            if FileManager.default.fileExists(atPath: logURL.path) {
                if let handle = try? FileHandle(forWritingTo: logURL) {
                    _ = try? handle.seekToEnd()
                    try? handle.write(contentsOf: data)
                    try? handle.close()
                }
            } else {
                try? data.write(to: logURL, options: .atomic)
            }
        }
    }
}
