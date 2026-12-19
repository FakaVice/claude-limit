// Notch: dos "alas" negras a los lados de la cámara (mascota y anillo de %)
// y un aviso que se despliega desde él.

import SwiftUI

/// Pantalla con notch si la hay; si no, la principal.
func notchScreen() -> NSScreen {
    NSScreen.screens.first { $0.auxiliaryTopLeftArea != nil } ?? NSScreen.main ?? NSScreen.screens[0]
}

/// Medidas del notch; sin notch se simula una cápsula pequeña en el centro.
func notchMetrics(_ screen: NSScreen) -> (minX: CGFloat, width: CGFloat, height: CGFloat) {
    if let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
        return (l.maxX, r.minX - l.maxX, max(screen.safeAreaInsets.top, l.height))
    }
    return (screen.frame.midX - 20, 40, 28)
}

/// Forma del notch: recta arriba, esquinas inferiores continuas.
struct NotchShape: Shape {
    var radius: CGFloat
    func path(in rect: CGRect) -> Path {
        UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius,
                               style: .continuous).path(in: rect)
    }
}

let leftWing: CGFloat = 44
let rightWing: CGFloat = 62

struct WingsView: View {
    @ObservedObject var model: AppModel
    var notchWidth: CGFloat
    var height: CGFloat
    private var peakColor: Color {
        if case .peak = model.peak { return .claudeRed }
        return .claudeAmber
    }

    var body: some View {
        let pct = AppModel.current(model.limits?.fiveHour)
        HStack(spacing: 0) {
            MascotView(pixel: 1.5)
                .overlay(alignment: .topTrailing) {
                    // Punto de horario punta: rojo dentro, ámbar poco antes, nada el resto.
                    if model.peak != .normal {
                        Circle().fill(peakColor).frame(width: 6, height: 6).offset(x: 5, y: -4)
                    }
                }
                .frame(width: leftWing)
            Color.clear.frame(width: notchWidth)
            HStack(spacing: 5) {
                Ring(percent: pct, width: 2.5, track: .white.opacity(0.18))
                    .frame(width: 17, height: 17)
                Text(pct.map { String(format: "%.0f%%", $0) } ?? "–")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
            .frame(width: rightWing, alignment: .center)
        }
        .frame(height: height)
        .background(NotchShape(radius: 11).fill(.black))
    }
}

final class BannerModel: ObservableObject {
    @Published var title = ""
    @Published var detail = ""
    @Published var isPermission = false
    @Published var expanded = false
}

let bannerWidth: CGFloat = 440
let bannerBody: CGFloat = 132          // alto bajo el notch
let bannerPad: CGFloat = 18
let buttonHeight: CGFloat = 30
let buttonBottom: CGFloat = 14

struct BannerView: View {
    @ObservedObject var model: BannerModel
    var notchWidth: CGFloat
    var notchHeight: CGFloat

    var body: some View {
        let open = model.expanded
        let height = notchHeight + bannerBody
        ZStack(alignment: .top) {
            NotchShape(radius: open ? 26 : 11)
                .fill(.black)
                .frame(width: open ? bannerWidth : notchWidth + leftWing + rightWing,
                       height: open ? height : notchHeight)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    MascotView(pixel: 1.6)
                    Text(model.title).font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white).lineLimit(1)
                    Spacer(minLength: 0)
                    Text(model.isPermission ? "Pide permiso" : "Pendiente")
                        .font(.system(size: 11)).foregroundStyle(Color.claude)
                }
                Text(model.detail)
                    .font(.system(size: 11, design: model.isPermission ? .monospaced : .default))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                HStack(spacing: 10) {
                    if model.isPermission { button("Denegar", .white.opacity(0.14)) }
                    button(model.isPermission ? "Revisar y aprobar" : "Abrir sesión", .claude)
                }
            }
            .padding(.horizontal, bannerPad)
            .padding(.top, notchHeight + 4)
            .padding(.bottom, buttonBottom)
            .frame(width: bannerWidth, height: height)
            .opacity(open ? 1 : 0)
        }
        .frame(width: bannerWidth, height: height, alignment: .top)
    }

    // Solo dibujo: los clics los resuelve NotchOverlay por posición.
    private func button(_ label: String, _ color: Color) -> some View {
        Text(label)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: buttonHeight)
            .background(color, in: Capsule())
    }
}

/// Responde al primer clic aunque la app no esté activa.
final class ClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Ventana sin borde que no roba el foco.
final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    // Permite dibujar por encima de la barra de menús.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    static func make() -> OverlayPanel {
        let p = OverlayPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        return p
    }
}

final class NotchOverlay {
    private let model: AppModel
    private let onClick: () -> Void
    private let wings = OverlayPanel.make()
    private let banner = OverlayPanel.make()
    private let bannerModel = BannerModel()
    private var bannerHide: DispatchWorkItem?
    private var bannerClose: DispatchWorkItem?
    private var monitors: [Any] = []
    var settings: AppSettings?

    /// Vista de las alas, para anclar el panel debajo del notch.
    var anchorView: NSView? { wings.contentView }

    init(model: AppModel, onClick: @escaping () -> Void) {
        self.model = model
        self.onClick = onClick
        // La barra de menús puede quedarse con el clic antes de que llegue a la
        // ventana, así que se observa el ratón y se compara con la zona de las alas.
        let check: () -> Void = { [weak self] in
            guard let self else { return }
            let mouse = NSEvent.mouseLocation
            if self.banner.isVisible && self.banner.frame.contains(mouse) {
                DispatchQueue.main.async { self.clickedBanner(at: mouse) }
            } else if self.wings.isVisible && self.wings.frame.insetBy(dx: 0, dy: -2).contains(mouse) {
                DispatchQueue.main.async { self.onClick() }
            }
        }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown, handler: { _ in check() }) {
            monitors.append(m)
        }
        if let m = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown, handler: { event in
            check()
            return event
        }) {
            monitors.append(m)
        }
    }

    /// (Re)coloca las alas; llamar al arrancar y al cambiar de pantalla.
    func layout() {
        let screen = notchScreen()
        let n = notchMetrics(screen)
        let frame = NSRect(x: n.minX - leftWing, y: screen.frame.maxY - n.height,
                           width: leftWing + n.width + rightWing, height: n.height)
        wings.contentView = ClickHostingView(rootView: WingsView(
            model: model, notchWidth: n.width, height: n.height))
        wings.setFrame(frame, display: true)
        if settings?.showNotch ?? true { wings.orderFrontRegardless() } else { wings.orderOut(nil) }
    }

    private var session: String?
    private var requestID: String?

    func showBanner(title: String, detail: String, session: String? = nil,
                    requestID: String? = nil) {
        let duration = settings?.bannerSeconds ?? 15
        if settings?.showNotices == false {          // avisos apagados: no retener el permiso
            self.requestID = requestID
            answer("pass")
            return
        }
        if settings?.sound == true { NSSound(named: "Glass")?.play() }
        let screen = notchScreen()
        let n = notchMetrics(screen)
        answer("pass")                      // libera una petición anterior sin responder
        bannerHide?.cancel()
        bannerClose?.cancel()
        self.session = session
        self.requestID = requestID
        bannerModel.title = title
        bannerModel.detail = detail
        bannerModel.isPermission = requestID != nil
        bannerModel.expanded = false
        banner.contentView = ClickHostingView(rootView: BannerView(
            model: bannerModel, notchWidth: n.width, notchHeight: n.height))
        let height = n.height + bannerBody
        banner.setFrame(NSRect(x: n.minX + n.width / 2 - bannerWidth / 2,
                               y: screen.frame.maxY - height,
                               width: bannerWidth, height: height), display: true)
        banner.orderFrontRegardless()
        DispatchQueue.main.async {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.76)) { self.bannerModel.expanded = true }
        }
        let work = DispatchWorkItem { [weak self] in self?.hideBanner() }
        bannerHide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }

    /// Contesta al hook que está esperando: "deny" deniega, "pass" deja el diálogo normal.
    private func answer(_ choice: String) {
        guard let id = requestID else { return }
        requestID = nil
        let dir = Store.dir.appendingPathComponent("decisions", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? choice.write(to: dir.appendingPathComponent(id), atomically: true, encoding: .utf8)
    }

    private func clickedBanner(at point: NSPoint) {
        let f = banner.frame
        let onButtons = point.y >= f.minY + buttonBottom && point.y <= f.minY + buttonBottom + buttonHeight
        if requestID != nil && onButtons && point.x >= f.minX + bannerPad && point.x <= f.midX - 5 {
            answer("deny")
        } else {
            answer("pass")
            openSession()
        }
        hideBanner()
    }

    private func openSession() {
        if let session, let url = URL(string: "claude://code/continue?session=\(session)") {
            NSWorkspace.shared.open(url)
        } else {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications/Claude.app"))
        }
    }

    private func hideBanner() {
        answer("pass")
        bannerHide?.cancel()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) { bannerModel.expanded = false }
        let close = DispatchWorkItem { [weak self] in self?.banner.orderOut(nil) }
        bannerClose = close
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: close)
    }
}
