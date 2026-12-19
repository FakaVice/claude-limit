// Horario punta de Claude. Se lee de peak.json (editable sin recompilar) y la app
// lo vuelve a leer cada minuto. Si Anthropic lo elimina, pon "days": [].

import Foundation

struct PeakRules {
    var timezone = "America/Los_Angeles"
    var days = [2, 3, 4, 5, 6]        // 1 = domingo … 7 = sábado
    var start = 5                     // hora de inicio en esa zona
    var end = 11
    var warnMinutes = 60              // amarillo antes de empezar
    var verified = "2026-12-16"

    static var file: URL { Store.dir.appendingPathComponent("peak.json") }

    static func load() -> PeakRules {
        var rules = PeakRules()
        guard let data = try? Data(contentsOf: file),
              let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else {
            // Solo se crea si no existe. Un archivo ilegible se deja intacto para
            // que se pueda corregir; mientras tanto rigen los valores de fábrica.
            if !FileManager.default.fileExists(atPath: file.path) { rules.save() }
            return rules
        }
        rules.timezone = o["timezone"] as? String ?? rules.timezone
        rules.days = o["days"] as? [Int] ?? rules.days
        rules.start = o["start_hour"] as? Int ?? rules.start
        rules.end = o["end_hour"] as? Int ?? rules.end
        rules.warnMinutes = o["warn_minutes"] as? Int ?? rules.warnMinutes
        rules.verified = o["verified"] as? String ?? rules.verified
        return rules
    }

    func save() {
        let o: [String: Any] = ["timezone": timezone, "days": days, "start_hour": start,
                                "end_hour": end, "warn_minutes": warnMinutes, "verified": verified]
        Store.ensureDir()
        if let data = try? JSONSerialization.data(withJSONObject: o, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: Self.file)
        }
    }

    func status(at now: Date = Date()) -> PeakStatus {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: timezone) ?? .current
        guard days.contains(cal.component(.weekday, from: now)),
              let from = cal.date(bySettingHour: start, minute: 0, second: 0, of: now),
              let to = cal.date(bySettingHour: end, minute: 0, second: 0, of: now)
        else { return .normal }
        if now >= from && now < to { return .peak(until: to) }
        if now < from && from.timeIntervalSince(now) <= Double(warnMinutes) * 60 { return .soon(at: from) }
        return .normal
    }
}

enum PeakStatus: Equatable {
    case normal
    case soon(at: Date)
    case peak(until: Date)
}
