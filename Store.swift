// Archivos de intercambio entre los scripts de Claude Code y la app.
//   limits.json  → escrito por hooks/statusline.py con los límites reales del plan
//   events.jsonl → escrito por hooks/notify.py cuando Claude Code necesita tu atención

import Foundation

struct WindowLimit {
    let usedPercent: Double
    let resetsAt: Date?
}

struct PlanLimits {
    let fiveHour: WindowLimit?
    let sevenDay: WindowLimit?
    let updated: Date
}

struct PendingEvent {
    let timestamp: Date
    let message: String
    let title: String
    let session: String?       // id de sesión en la app de Claude
    let requestID: String?     // solo en peticiones de permiso
}

enum Store {
    static var dir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/ClaudeUsage", isDirectory: true)
    }

    static var limitsFile: URL { dir.appendingPathComponent("limits.json") }
    static var eventsFile: URL { dir.appendingPathComponent("events.jsonl") }

    static func ensureDir() {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    /// Solo letras, números, guion y guion bajo: se usa en rutas y enlaces.
    static func safeID(_ id: String?) -> String? {
        guard let id, id.range(of: "^[A-Za-z0-9_-]{1,128}$", options: .regularExpression) != nil else { return nil }
        return id
    }

    /// Conserva los últimos avisos y deja el archivo legible solo para ti.
    static func trimEvents(keep: Int = 50) {
        guard let data = try? Data(contentsOf: eventsFile) else { return }
        let lines = data.split(separator: UInt8(ascii: "\n"))
        if lines.count > keep {
            var out = Data()
            for line in lines.suffix(keep) { out.append(contentsOf: line); out.append(UInt8(ascii: "\n")) }
            try? out.write(to: eventsFile, options: .atomic)
        }
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: eventsFile.path)
    }

    static func readLimits() -> PlanLimits? {
        guard let data = try? Data(contentsOf: limitsFile),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let updated = (obj["updated"] as? NSNumber)?.doubleValue
        else { return nil }

        func window(_ key: String) -> WindowLimit? {
            guard let w = obj[key] as? [String: Any],
                  let pct = (w["used_percentage"] as? NSNumber)?.doubleValue else { return nil }
            let reset = (w["resets_at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
            return WindowLimit(usedPercent: pct, resetsAt: reset)
        }

        return PlanLimits(
            fiveHour: window("five_hour"),
            sevenDay: window("seven_day"),
            updated: Date(timeIntervalSince1970: updated)
        )
    }
}

/// Vigila events.jsonl y devuelve solo las líneas nuevas desde la última comprobación.
final class EventWatcher {
    private var offset: UInt64
    private let onEvent: (PendingEvent) -> Void
    private var timer: Timer?
    private let iso = ISO8601DateFormatter()

    init(onEvent: @escaping (PendingEvent) -> Void) {
        self.onEvent = onEvent
        Store.trimEvents()
        // Empezamos al final del archivo: no mostramos avisos antiguos al arrancar.
        let size = (try? FileManager.default.attributesOfItem(atPath: Store.eventsFile.path)[.size] as? NSNumber)?.uint64Value ?? 0
        offset = size
    }

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.poll() }
    }

    private func poll() {
        guard let handle = try? FileHandle(forReadingFrom: Store.eventsFile) else { return }
        defer { try? handle.close() }

        let end = (try? handle.seekToEnd()) ?? 0
        if end < offset { offset = 0 }          // el archivo se recortó o se recreó
        guard end > offset else { return }

        try? handle.seek(toOffset: offset)
        let data = handle.readData(ofLength: Int(end - offset))
        offset = end

        for line in data.split(separator: UInt8(ascii: "\n")) {
            guard let obj = (try? JSONSerialization.jsonObject(with: Data(line))) as? [String: Any] else { continue }
            let ts = (obj["ts"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) } ?? Date()
            let message = (obj["message"] as? String) ?? "Claude necesita tu atención"
            let isPermission = (obj["event"] as? String) == "PermissionRequest"
            onEvent(PendingEvent(
                timestamp: ts, message: message,
                title: (obj["title"] as? String) ?? "Claude",
                session: Store.safeID(obj["session"] as? String),
                requestID: isPermission ? Store.safeID(obj["id"] as? String) : nil))
        }
    }
}
