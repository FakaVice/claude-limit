// Lectura y suma de tokens desde los registros de Claude Code.

import Foundation

// MARK: - Datos

struct UsageRecord {
    let key: String          // id del mensaje (o uuid) para no contar dos veces
    let timestamp: Date
    let model: String
    let input: Int
    let output: Int
    let cacheCreate: Int
    let cacheRead: Int
    let project: String
    let session: String

    /// Tokens que cuentan para el consumo "facturable" (sin lecturas de caché).
    var billable: Int { input + output + cacheCreate }
}

struct Totals {
    var input = 0
    var output = 0
    var cacheCreate = 0
    var cacheRead = 0

    var billable: Int { input + output + cacheCreate }

    mutating func add(_ r: UsageRecord) {
        input += r.input
        output += r.output
        cacheCreate += r.cacheCreate
        cacheRead += r.cacheRead
    }
}

struct Snapshot {
    let today: Totals
    let fiveHours: Totals
    let week: Totals
    let todayByModel: [(model: String, totals: Totals)]
    let todayByProject: [(project: String, tokens: Int)]
    let updated: Date
}

// MARK: - Lectura de registros

final class UsageReader {
    private let root: URL
    private var cache: [String: (mtime: Date, records: [UsageRecord])] = [:]
    private let needle = Data("\"usage\"".utf8)
    private let isoFrac: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private let isoPlain = ISO8601DateFormatter()

    init() {
        if let custom = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"], !custom.isEmpty {
            root = URL(fileURLWithPath: custom).appendingPathComponent("projects")
        } else {
            root = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent(".claude/projects")
        }
    }

    var projectsFolder: URL { root }

    /// Devuelve los registros con fecha >= cutoff, sin duplicados.
    func load(since cutoff: Date) -> [UsageRecord] {
        guard let en = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        var files: [URL] = []
        for case let url as URL in en where url.pathExtension == "jsonl" {
            files.append(url)
        }

        var byKey: [String: UsageRecord] = [:]
        for url in files {
            guard let mtime = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate else { continue }
            // Si el archivo no se tocó desde el corte, no tiene nada reciente.
            if mtime < cutoff { continue }

            let records: [UsageRecord]
            if let hit = cache[url.path], hit.mtime == mtime {
                records = hit.records
            } else {
                records = parse(url)
                cache[url.path] = (mtime, records)
            }

            for r in records where r.timestamp >= cutoff {
                if let old = byKey[r.key] {
                    // Un mismo mensaje aparece varias veces; nos quedamos con el recuento mayor.
                    if r.input + r.output + r.cacheCreate + r.cacheRead
                        > old.input + old.output + old.cacheCreate + old.cacheRead {
                        byKey[r.key] = r
                    }
                } else {
                    byKey[r.key] = r
                }
            }
        }
        return Array(byKey.values)
    }

    private func parse(_ url: URL) -> [UsageRecord] {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return [] }
        // Los subagentes viven en <sesión>/subagents/: cuentan para su sesión.
        var owner = url.deletingPathExtension()
        if owner.deletingLastPathComponent().lastPathComponent == "subagents" {
            owner = owner.deletingLastPathComponent().deletingLastPathComponent()
        }
        let session = owner.lastPathComponent
        let project = owner.deletingLastPathComponent().lastPathComponent
        var out: [UsageRecord] = []

        for line in data.split(separator: UInt8(ascii: "\n")) {
            let d = Data(line)
            guard d.range(of: needle) != nil,
                  let obj = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
                  let msg = obj["message"] as? [String: Any],
                  let usage = msg["usage"] as? [String: Any],
                  let tsString = obj["timestamp"] as? String,
                  let ts = isoFrac.date(from: tsString) ?? isoPlain.date(from: tsString)
            else { continue }

            func n(_ k: String) -> Int { (usage[k] as? NSNumber)?.intValue ?? 0 }

            let key = (msg["id"] as? String) ?? (obj["uuid"] as? String) ?? UUID().uuidString
            out.append(UsageRecord(
                key: key,
                timestamp: ts,
                model: (msg["model"] as? String) ?? "desconocido",
                input: n("input_tokens"),
                output: n("output_tokens"),
                cacheCreate: n("cache_creation_input_tokens"),
                cacheRead: n("cache_read_input_tokens"),
                project: project,
                session: session
            ))
        }
        return out
    }
}

// MARK: - Formato

func fmt(_ n: Int) -> String {
    let d = Double(n)
    if d >= 1e9 { return String(format: "%.1fB", d / 1e9) }
    if d >= 1e6 { return String(format: "%.1fM", d / 1e6) }
    if d >= 1e3 { return String(format: "%.1fk", d / 1e3) }
    return "\(n)"
}

func prettyModel(_ m: String) -> String {
    let parts = m.lowercased().split(separator: "-").map(String.init)
    let families = ["opus", "sonnet", "haiku", "fable"]
    guard let fam = parts.first(where: { families.contains($0) }) else { return m }
    let name = fam.prefix(1).uppercased() + fam.dropFirst()
    let version = parts.filter { $0.count <= 2 && Int($0) != nil }.joined(separator: ".")
    return version.isEmpty ? name : "\(name) \(version)"
}

func prettyProject(_ folder: String) -> String {
    if folder.contains("scratch-workspaces") { return "Sesión sin carpeta" }
    let parts = folder.split(separator: "-").map(String.init)
    if parts.count >= 2 { return parts.suffix(2).joined(separator: "/") }
    return folder
}

func padR(_ s: String, _ n: Int) -> String {
    s.count >= n ? s : s + String(repeating: " ", count: n - s.count)
}

func padL(_ s: String, _ n: Int) -> String {
    s.count >= n ? s : String(repeating: " ", count: n - s.count) + s
}

