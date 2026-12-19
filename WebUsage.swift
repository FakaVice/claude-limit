// Porcentaje del plan desde claude.ai, sin consola.
// El usuario inicia sesión en una ventana propia de la app; la sesión queda en el
// almacén de WebKit de la app y la consulta se hace desde la propia página.
// Usa una API no documentada de claude.ai: puede cambiar sin aviso.

import SwiftUI
import WebKit

final class ClaudeWeb: NSObject, WKUIDelegate, WKNavigationDelegate, NSWindowDelegate, NSTextFieldDelegate {
    private static let connectedKey = "webConnected"
    private var web: WKWebView?
    private var window: NSWindow?
    private let address = NSTextField(labelWithString: "")
    private var urlObserver: NSKeyValueObservation?
    private var loginTimer: Timer?
    private var lastFetch = Date.distantPast
    private var busy = false

    var onUpdate: () -> Void = {}

    var connected: Bool {
        get { UserDefaults.standard.bool(forKey: Self.connectedKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.connectedKey) }
    }

    private static let script = """
    const r = await fetch('/api/organizations', {credentials: 'include'});
    if (!r.ok) return {status: r.status};
    const orgs = await r.json();
    const chat = o => (o.capabilities || []).includes('chat') ? 1 : 0;
    for (const org of orgs.sort((a, b) => chat(b) - chat(a))) {
      const u = await fetch('/api/organizations/' + org.uuid + '/usage', {credentials: 'include'});
      if (!u.ok) continue;
      const j = await u.json();
      if ('five_hour' in j || 'seven_day' in j)
        return {status: 200, five_hour: j.five_hour, seven_day: j.seven_day};
    }
    return {status: 404};
    """

    private func webView() -> WKWebView {
        if let web { return web }
        let w = WKWebView(frame: NSRect(x: 0, y: 0, width: 480, height: 680))
        w.uiDelegate = self
        w.navigationDelegate = self
        web = w
        return w
    }

    private func load(_ url: String) {
        webView().load(URLRequest(url: URL(string: url)!))
    }

    /// Consulta periódica; no hace nada hasta que el usuario conecte su cuenta.
    func refresh(minInterval: TimeInterval = 240) {
        guard connected, Date().timeIntervalSince(lastFetch) >= minInterval else { return }
        lastFetch = Date()
        if webView().url?.host == "claude.ai" { fetch() }
        else { load("https://claude.ai/settings/usage") }   // fetch() al terminar de cargar
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if connected && window?.isVisible != true && webView.url?.host == "claude.ai" { fetch() }
    }

    /// Ejecuta la consulta dentro de la página. `done` recibe el código HTTP.
    func fetch(done: ((Int) -> Void)? = nil) {
        guard !busy, webView().url?.host == "claude.ai" else { done?(0); return }
        busy = true
        webView().callAsyncJavaScript(Self.script, arguments: [:], in: nil, in: .defaultClient) { [weak self] result in
            guard let self else { return }
            self.busy = false
            guard case .success(let value) = result, let obj = value as? [String: Any] else { done?(0); return }
            let status = (obj["status"] as? NSNumber)?.intValue ?? 0
            if status == 200 {
                self.save(obj)
            } else if status == 401 || status == 403 {
                if self.window?.isVisible != true { self.connected = false }   // sesión caducada
            }
            self.onUpdate()
            done?(status)
        }
    }

    private func save(_ obj: [String: Any]) {
        var out: [String: Any] = ["updated": Int(Date().timeIntervalSince1970)]
        for key in ["five_hour", "seven_day"] {
            let w = obj[key] as? [String: Any]
            var entry: [String: Any] = ["used_percentage": (w?["utilization"] as? NSNumber)?.doubleValue ?? 0]
            if let text = w?["resets_at"] as? String {
                let plain = text.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
                if let date = ISO8601DateFormatter().date(from: plain) {
                    entry["resets_at"] = date.timeIntervalSince1970
                }
            }
            out[key] = entry
        }
        Store.ensureDir()
        if let data = try? JSONSerialization.data(withJSONObject: out) {
            try? data.write(to: Store.limitsFile, options: .atomic)
        }
    }

    // MARK: Conectar / desconectar

    func connect() {
        if window == nil {
            let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 720),
                               styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            win.title = "Conectar con Claude"
            win.isReleasedWhenClosed = false
            win.delegate = self

            let field = NSTextField()
            field.placeholderString = "¿Te llegó un enlace por correo? Pégalo aquí y pulsa Intro"
            field.delegate = self
            address.font = .systemFont(ofSize: 11)
            address.textColor = .secondaryLabelColor
            address.lineBreakMode = .byTruncatingTail
            urlObserver = webView().observe(\.url, options: [.initial, .new]) { [weak self] web, _ in
                let url = web.url
                let lock = url?.scheme == "https" ? "🔒 " : "⚠️ Sin cifrar: "
                self?.address.stringValue = url?.host.map { lock + $0 } ?? ""
            }
            let stack = NSStackView(views: [address, field, webView()])
            stack.orientation = .vertical
            stack.spacing = 6
            stack.edgeInsets = NSEdgeInsets(top: 8, left: 0, bottom: 0, right: 0)
            field.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -16).isActive = true
            webView().widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            win.contentView = stack
            win.center()
            window = win
        }
        load("https://claude.ai/login")
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)

        loginTimer?.invalidate()
        loginTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            self?.fetch { status in
                guard let self, status == 200 else { return }
                self.connected = true
                self.lastFetch = Date()
                self.window?.close()
                self.onUpdate()
            }
        }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard selector == #selector(NSResponder.insertNewline(_:)) else { return false }
        let text = control.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: text), url.scheme == "https", url.host == "claude.ai" {
            webView().load(URLRequest(url: url))
            control.stringValue = ""
        }
        return true
    }

    // Las ventanas emergentes de inicio de sesión se abren en la misma vista.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if action.targetFrame == nil { webView.load(action.request) }
        return nil
    }

    func windowWillClose(_ notification: Notification) {
        loginTimer?.invalidate()
        loginTimer = nil
    }

    func disconnect() {
        connected = false
        try? FileManager.default.removeItem(at: Store.limitsFile)
        WKWebsiteDataStore.default().removeData(
            ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast
        ) { [weak self] in
            self?.web = nil
            self?.window = nil
            self?.urlObserver = nil
            self?.onUpdate()
        }
    }

    /// Diagnóstico sin sesión: carga claude.ai y devuelve el código de la consulta.
    static func check() {
        let client = ClaudeWeb()
        client.load("https://claude.ai/login")
        var status: Int?
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { client.fetch { status = $0 } }
        let limit = Date().addingTimeInterval(25)
        while status == nil && Date() < limit { RunLoop.current.run(until: Date().addingTimeInterval(0.2)) }
        print("página: \(client.web?.url?.host ?? "-")  código: \(status.map(String.init) ?? "sin respuesta")")
    }
}

/// Sin menú de edición, una app de barra no admite ⌘C / ⌘V en sus ventanas.
func makeEditMenu() -> NSMenu {
    let main = NSMenu()
    let item = NSMenuItem()
    let edit = NSMenu(title: "Edición")
    edit.addItem(withTitle: "Cortar", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    edit.addItem(withTitle: "Copiar", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    edit.addItem(withTitle: "Pegar", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    edit.addItem(withTitle: "Seleccionar todo", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    item.submenu = edit
    main.addItem(item)
    return main
}
