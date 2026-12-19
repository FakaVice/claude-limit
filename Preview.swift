// Renderiza las vistas y el icono a PNG, sin necesidad de pantalla.

import SwiftUI

struct AppIcon: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.98, green: 0.976, blue: 0.96),
                                              Color(red: 0.93, green: 0.91, blue: 0.86)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 824, height: 824)
                .shadow(color: .black.opacity(0.25), radius: 18, y: 12)
            Circle().stroke(Color.claude.opacity(0.18), lineWidth: 52).frame(width: 610, height: 610)
            Circle().trim(from: 0, to: 0.72)
                .stroke(Color.claude, style: StrokeStyle(lineWidth: 52, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 610, height: 610)
            MascotView(pixel: 25)
        }
        .frame(width: 1024, height: 1024)
    }
}

enum Preview {
    static func png<V: View>(_ view: V, scale: CGFloat, dark: Bool, to url: URL) {
        let host = NSHostingView(rootView: view)
        let size = host.fittingSize
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.backgroundColor = .clear
        window.isOpaque = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
        rep.size = size
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }

    static func render(to dir: URL) {
        let model = AppModel()
        var t = Totals(); t.output = 28500; t.cacheCreate = 176000
        var w = Totals(); w.output = 449000
        var opus = Totals(); opus.output = 140000
        var haiku = Totals(); haiku.output = 64000
        model.snapshot = Snapshot(today: t, fiveHours: t, week: w,
                                  todayByModel: [("claude-opus-5-5", opus), ("claude-haiku-5-5", haiku)],
                                  todayByProject: [], updated: Date())
        model.peak = .peak(until: Date().addingTimeInterval(7200))
        model.limits = PlanLimits(
            fiveHour: WindowLimit(usedPercent: 42, resetsAt: Date().addingTimeInterval(5400)),
            sevenDay: WindowLimit(usedPercent: 76, resetsAt: Date().addingTimeInterval(3 * 86400)),
            updated: Date())

        png(PopoverView(model: model), scale: 2, dark: false, to: dir.appendingPathComponent("panel-claro.png"))
        png(PopoverView(model: model), scale: 2, dark: true, to: dir.appendingPathComponent("panel-oscuro.png"))

        let dash = DashModel()
        let history = makeHistory(UsageReader())
        dash.history = history
        let settings = AppSettings()
        model.connected = true
        for tab in DashTab.allCases {
            dash.tab = tab
            png(DashboardView(model: model, dash: dash, settings: settings, scrolls: false)
                    .frame(width: 940, height: tab == .settings ? 900 : 660),
                scale: 1, dark: false, to: dir.appendingPathComponent("dash-\(tab.rawValue).png"))
        }

        let banner = BannerModel()
        banner.title = "Ordenar carpeta en la nube"
        banner.detail = "Bash: mkdir -p Proyectos/Apps && mv notas.md Proyectos/"
        banner.isPermission = true
        banner.expanded = true
        let notch = VStack(spacing: 20) {
            WingsView(model: model, notchWidth: 180, height: 32)
                .overlay(NotchShape(radius: 11).stroke(.white.opacity(0.25)).frame(width: 180).offset(x: -9))
            BannerView(model: banner, notchWidth: 180, notchHeight: 32)
        }
        .padding(20)
        .background(Color(red: 0.45, green: 0.55, blue: 0.68))
        png(notch, scale: 2, dark: true, to: dir.appendingPathComponent("notch.png"))
    }

    static func iconset(at dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for base in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let px = base * scale
                let name = "icon_\(base)x\(base)\(scale == 2 ? "@2x" : "").png"
                png(AppIcon(), scale: CGFloat(px) / 1024, dark: false, to: dir.appendingPathComponent(name))
            }
        }
    }
}
