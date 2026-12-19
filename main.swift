// Claude Usage — barra de menús y notch para macOS.
//   ClaudeUsage                  → app
//   ClaudeUsage --dump           → resumen por consola
//   ClaudeUsage --render <dir>   → guarda PNG del diseño (con datos de ejemplo)
//   ClaudeUsage --icon <dir>     → genera el .iconset de la app

import SwiftUI

func makeSnapshot(_ reader: UsageReader) -> Snapshot {
    let now = Date()
    let startToday = Calendar.current.startOfDay(for: now)
    let fiveAgo = now.addingTimeInterval(-5 * 3600)

    var today = Totals(), fiveH = Totals(), week = Totals()
    var byModel: [String: Totals] = [:]
    var byProject: [String: Int] = [:]

    for r in reader.load(since: now.addingTimeInterval(-7 * 86400)) {
        week.add(r)
        if r.timestamp >= fiveAgo { fiveH.add(r) }
        if r.timestamp >= startToday {
            today.add(r)
            byModel[r.model, default: Totals()].add(r)
            byProject[r.project, default: 0] += r.billable
        }
    }

    return Snapshot(
        today: today, fiveHours: fiveH, week: week,
        todayByModel: byModel.filter { $0.value.billable > 0 }
            .map { (model: $0.key, totals: $0.value) }
            .sorted { $0.totals.billable > $1.totals.billable },
        todayByProject: byProject.map { (project: $0.key, tokens: $0.value) }
            .sorted { $0.tokens > $1.tokens }.prefix(3).map { $0 },
        updated: now)
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private let model = AppModel()
    private let reader = UsageReader()
    private let queue = DispatchQueue(label: "claude-usage.scan")
    private var overlay: NotchOverlay!
    private var watcher: EventWatcher?
    private var lastNotice: [String: Date] = [:]
    private var timer: Timer?
    private let web = ClaudeWeb()
    private let settings = AppSettings()
    private let dash = DashModel()
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Store.ensureDir()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = Mascot.image()
        statusItem.button?.imagePosition = .imageLeading
        statusItem.button?.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        statusItem.button?.target = self
        statusItem.button?.action = #selector(toggleFromMenuBar)

        overlay = NotchOverlay(model: model) { [weak self] in
            self?.togglePopover(from: self?.overlay.anchorView)
        }
        overlay.settings = settings
        overlay.layout()
        settings.onChange = { [weak self] in DispatchQueue.main.async { self?.applySettings() } }
        applySettings()

        popover.behavior = .transient
        let host = NSHostingController(rootView: PopoverView(
            model: model,
            onRefresh: { [weak self] in
                self?.web.refresh(minInterval: 30)
                self?.refresh()
            },
            onTest: { [weak self] in
                self?.popover.performClose(nil)
                self?.overlay.showBanner(title: "Claude · prueba", detail: "Así se verán los avisos pendientes")
            },
            onFolder: { [weak self] in
                guard let self else { return }
                NSWorkspace.shared.open(self.reader.projectsFolder)
            },
            onQuit: { NSApp.terminate(nil) },
            onConnect: { [weak self] in
                self?.popover.performClose(nil)
                self?.web.connect()
            },
            onDisconnect: { [weak self] in self?.web.disconnect() },
            onDuet: { NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications/Claude Duet.app")) },
            onDashboard: { [weak self] in self?.openDashboard() }))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host

        watcher = EventWatcher { [weak self] event in
            // Tras una petición de permiso, Claude manda además un aviso genérico: se omite.
            let key = event.session ?? event.title
            if event.requestID == nil, let last = self?.lastNotice[key], Date().timeIntervalSince(last) < 30 { return }
            if event.requestID != nil { self?.lastNotice[key] = Date() }
            self?.overlay.showBanner(title: event.title, detail: event.message,
                                     session: event.session, requestID: event.requestID)
            self?.refresh()
        }
        watcher?.start()

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.overlay.layout() }

        NSApp.mainMenu = makeEditMenu()
        web.onUpdate = { [weak self] in self?.refresh() }

        // Diagnóstico: simula el clic en el notch desde fuera de la app.
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("local.claude-usage-menubar.open"), object: nil, queue: .main
        ) { [weak self] _ in self?.togglePopover(from: self?.overlay.anchorView) }

        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("local.claude-usage-menubar.dashboard"), object: nil, queue: .main
        ) { [weak self] _ in self?.openDashboard() }

        refresh()
        web.refresh()
        // Abierta a mano (no al iniciar sesión): mostrar el dashboard.
        if !CommandLine.arguments.contains("--background") { openDashboard() }
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.web.refresh(minInterval: Double(self.settings.refreshMinutes) * 60 - 10)
            self.refresh()
        }
    }

    // MARK: Dashboard y ajustes

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openDashboard()
        return false
    }

    private func openDashboard() {
        popover.performClose(nil)
        if window == nil {
            let actions = DashActions(
                refresh: { [weak self] in self?.web.refresh(minInterval: 30); self?.refresh() },
                connect: { [weak self] in self?.web.connect() },
                disconnect: { [weak self] in self?.web.disconnect() },
                test: { [weak self] in
                    self?.overlay.showBanner(title: "Claude · prueba", detail: "Así se verán los avisos pendientes")
                },
                folder: { [weak self] in
                    guard let self else { return }
                    NSWorkspace.shared.open(self.reader.projectsFolder)
                },
                duet: { NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications/Claude Duet.app")) },
                quit: { NSApp.terminate(nil) },
                savePeak: { [weak self] rules in rules.save(); self?.refresh() })
            let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 940, height: 660),
                               styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                               backing: .buffered, defer: false)
            win.title = "Claude Limit"
            win.titlebarAppearsTransparent = true
            win.titleVisibility = .hidden
            win.isReleasedWhenClosed = false
            win.delegate = self
            win.contentViewController = NSHostingController(rootView: DashboardView(
                model: model, dash: dash, settings: settings, actions: actions))
            win.setContentSize(NSSize(width: 940, height: 660))
            win.center()
            window = win
        }
        NSApp.setActivationPolicy(.regular)          // aparece en el Dock mientras está abierto
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        refresh()
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    private func applySettings() {
        NSApp.appearance = settings.appearance == "light" ? NSAppearance(named: .aqua)
            : settings.appearance == "dark" ? NSAppearance(named: .darkAqua) : nil
        overlay.layout()
        refresh()
    }

    private func updateMenuText() {
        let text: String
        switch settings.menuText {
        case "percent": text = AppModel.current(model.limits?.fiveHour).map { String(format: " %.0f%%", $0) } ?? " –"
        case "none": text = ""
        default: text = model.snapshot.map { " " + fmt($0.today.billable) } ?? ""
        }
        statusItem.button?.title = text
    }

    @objc private func toggleFromMenuBar() { togglePopover(from: statusItem.button) }

    private func togglePopover(from anchor: NSView?) {
        guard let anchor else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            web.refresh(minInterval: 60)
            refresh()
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: anchor.isFlipped ? .maxY : .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func refresh() {
        let rules = PeakRules.load()
        dash.peakRules = rules
        model.peak = settings.showPeakDot ? rules.status() : .normal
        let wantsHistory = window?.isVisible == true
        queue.async { [weak self] in
            guard let self else { return }
            let snap = makeSnapshot(self.reader)
            let limits = Store.readLimits()
            let history = wantsHistory ? makeHistory(self.reader) : nil
            DispatchQueue.main.async {
                self.model.connected = self.web.connected
                self.model.snapshot = snap
                self.model.limits = limits
                if let history { self.dash.history = history }
                self.updateMenuText()
            }
        }
    }
}

// MARK: - Arranque

let args = CommandLine.arguments

if args.contains("--dump") {
    let iso = ISO8601DateFormatter()
    for t in ["2026-12-16T11:30:00Z", "2026-12-16T12:30:00Z", "2026-12-16T15:00:00Z",
              "2026-12-16T21:30:00Z", "2026-12-19T15:00:00Z"] {
        print("punta", t, PeakRules().status(at: iso.date(from: t)!))
    }
    let s = makeSnapshot(UsageReader())
    print("hoy: \(s.today.billable)  5h: \(s.fiveHours.billable)  7 días: \(s.week.billable)")
    for m in s.todayByModel { print("  \(prettyModel(m.model)): \(m.totals.billable)") }
    exit(0)
}

_ = NSApplication.shared
if args.contains("--check-web") {
    ClaudeWeb.check()
    exit(0)
}
if let i = args.firstIndex(of: "--render"), args.count > i + 1 {
    Preview.render(to: URL(fileURLWithPath: args[i + 1]))
    exit(0)
}
if let i = args.firstIndex(of: "--icon"), args.count > i + 1 {
    Preview.iconset(at: URL(fileURLWithPath: args[i + 1]))
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
