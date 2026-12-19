// Datos del dashboard: 30 días por día, modelo, proyecto y sesión.

import Foundation

struct DayUsage: Identifiable { let day: Date; let tokens: Int; var id: Date { day } }
struct NamedUsage: Identifiable { let name: String; let tokens: Int; var id: String { name } }
struct SessionUsage: Identifiable {
    let id: String            // sesión de Claude Code
    let appID: String?        // id en la app de Claude, para abrirla
    let title: String
    let last: Date
    let tokens: Int
    let model: String
}

struct History {
    var days: [DayUsage] = []
    var models: [NamedUsage] = []
    var projects: [NamedUsage] = []
    var sessions: [SessionUsage] = []
    var total: Int { days.reduce(0) { $0 + $1.tokens } }
    var average: Int {
        let active = days.filter { $0.tokens > 0 }.count
        return active == 0 ? 0 : total / active
    }
}

private func sessionTitles() -> [String: (appID: String, title: String)] {
    let root = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Claude/claude-code-sessions")
    var out: [String: (String, String)] = [:]
    guard let en = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { return out }
    for case let url as URL in en where url.lastPathComponent.hasPrefix("local_") && url.pathExtension == "json" {
        guard let data = try? Data(contentsOf: url),
              let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let cli = o["cliSessionId"] as? String, let app = o["sessionId"] as? String
        else { continue }
        out[cli] = (app, o["title"] as? String ?? "Sin título")
    }
    return out
}

func makeHistory(_ reader: UsageReader) -> History {
    let cal = Calendar.current
    let today = cal.startOfDay(for: Date())
    let start = cal.date(byAdding: .day, value: -29, to: today)!
    let records = reader.load(since: start)
    let titles = sessionTitles()

    var days: [Date: Int] = [:], models: [String: Int] = [:], projects: [String: Int] = [:]
    var sessions: [String: [UsageRecord]] = [:]
    for r in records {
        days[cal.startOfDay(for: r.timestamp), default: 0] += r.billable
        models[prettyModel(r.model), default: 0] += r.billable
        projects[prettyProject(r.project), default: 0] += r.billable
        sessions[r.session, default: []].append(r)
    }
    func ranked(_ d: [String: Int]) -> [NamedUsage] {
        d.filter { $0.value > 0 }.map { NamedUsage(name: $0.key, tokens: $0.value) }.sorted { $0.tokens > $1.tokens }
    }
    return History(
        days: (0..<30).map { i in
            let d = cal.date(byAdding: .day, value: i, to: start)!
            return DayUsage(day: d, tokens: days[d] ?? 0)
        },
        models: ranked(models),
        projects: ranked(projects),
        sessions: sessions.map { id, list in
            let newest = list.max { $0.timestamp < $1.timestamp }!
            return SessionUsage(id: id, appID: titles[id]?.appID,
                                title: titles[id]?.title ?? prettyProject(newest.project),
                                last: newest.timestamp,
                                tokens: list.reduce(0) { $0 + $1.billable },
                                model: prettyModel(newest.model))
        }.sorted { $0.last > $1.last })
}
