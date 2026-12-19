// Preferencias del usuario (UserDefaults) e inicio de sesión automático.

import SwiftUI

final class AppSettings: ObservableObject {
    private let store = UserDefaults.standard
    var onChange: () -> Void = {}

    @Published var showNotch: Bool { didSet { save("showNotch", showNotch) } }
    @Published var showNotices: Bool { didSet { save("showNotices", showNotices) } }
    @Published var sound: Bool { didSet { save("sound", sound) } }
    @Published var bannerSeconds: Double { didSet { save("bannerSeconds", bannerSeconds) } }
    @Published var showPeakDot: Bool { didSet { save("showPeakDot", showPeakDot) } }
    @Published var menuText: String { didSet { save("menuText", menuText) } }          // tokens | percent | none
    @Published var refreshMinutes: Int { didSet { save("refreshMinutes", refreshMinutes) } }
    @Published var appearance: String { didSet { save("appearance", appearance) } }    // system | light | dark
    @Published var launchAtLogin: Bool { didSet { LoginItem.set(launchAtLogin) } }

    init() {
        func bool(_ k: String, _ d: Bool) -> Bool { UserDefaults.standard.object(forKey: k) as? Bool ?? d }
        showNotch = bool("showNotch", true)
        showNotices = bool("showNotices", true)
        sound = bool("sound", false)
        showPeakDot = bool("showPeakDot", true)
        bannerSeconds = UserDefaults.standard.object(forKey: "bannerSeconds") as? Double ?? 15
        menuText = UserDefaults.standard.string(forKey: "menuText") ?? "tokens"
        refreshMinutes = UserDefaults.standard.object(forKey: "refreshMinutes") as? Int ?? 5
        appearance = UserDefaults.standard.string(forKey: "appearance") ?? "system"
        launchAtLogin = LoginItem.enabled
    }

    private func save(_ key: String, _ value: Any) {
        store.set(value, forKey: key)
        onChange()
    }
}

/// El archivo de LaunchAgents que abre la app al iniciar sesión.
enum LoginItem {
    static var file: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/local.claude-usage-menubar.plist")
    }
    static var enabled: Bool { FileManager.default.fileExists(atPath: file.path) }

    static func set(_ on: Bool) {
        if !on { try? FileManager.default.removeItem(at: file); return }
        guard let exe = Bundle.main.executablePath else { return }
        let plist: [String: Any] = ["Label": "local.claude-usage-menubar",
                                    "ProgramArguments": [exe, "--background"],
                                    "RunAtLoad": true, "ProcessType": "Interactive"]
        if let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) {
            try? data.write(to: file)
        }
    }
}
