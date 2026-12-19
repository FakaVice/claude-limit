// Ventana principal: resumen, historial, sesiones y ajustes.

import Charts
import SwiftUI

enum DashTab: String, CaseIterable, Identifiable {
    case summary = "Resumen", history = "Historial", sessions = "Sesiones", settings = "Ajustes"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .summary: "gauge.with.dots.needle.50percent"
        case .history: "chart.bar.fill"
        case .sessions: "bubble.left.and.bubble.right.fill"
        case .settings: "gearshape.fill"
        }
    }
}

final class DashModel: ObservableObject {
    @Published var tab = DashTab.summary
    @Published var history = History()
    @Published var peakRules = PeakRules()
}

struct DashActions {
    var refresh: () -> Void = {}
    var connect: () -> Void = {}
    var disconnect: () -> Void = {}
    var test: () -> Void = {}
    var folder: () -> Void = {}
    var duet: () -> Void = {}
    var quit: () -> Void = {}
    var savePeak: (PeakRules) -> Void = { _ in }
}

struct DashboardView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var dash: DashModel
    @ObservedObject var settings: AppSettings
    var actions = DashActions()
    var scrolls = true          // false solo para generar imágenes

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            if scrolls { ScrollView { page } } else { page.frame(maxHeight: .infinity, alignment: .top) }
        }
        .frame(minWidth: 860, minHeight: 620)
        .background(Color.paper)
        .foregroundStyle(Color.ink)
        .tint(.claude)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                MascotView(pixel: 1.8)
                Text("Claude Limit").font(.system(size: 16, weight: .medium, design: .serif))
            }
            .padding(.bottom, 16)
            ForEach(DashTab.allCases) { tab in
                Button { dash.tab = tab } label: {
                    Label(tab.rawValue, systemImage: tab.icon)
                        .font(.system(size: 13, weight: dash.tab == tab ? .semibold : .regular))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .background(dash.tab == tab ? Color.claude.opacity(0.16) : .clear,
                                    in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
            Button("Actualizar", action: actions.refresh).buttonStyle(.plain)
                .font(.system(size: 12)).foregroundStyle(Color.inkSoft)
        }
        .padding(.horizontal, 14)
        .padding(.top, 40)
        .padding(.bottom, 16)
        .frame(width: 190)
        .background(Color.card.opacity(0.6))
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(dash.tab.rawValue).font(.system(size: 26, weight: .medium, design: .serif))
            switch dash.tab {
            case .summary: summary
            case .history: history
            case .sessions: sessions
            case .settings: settingsPage
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Resumen

    @ViewBuilder private var summary: some View {
        HStack(spacing: 16) {
            gauge("Sesión de 5 horas", model.limits?.fiveHour)
            gauge("Semana", model.limits?.sevenDay)
        }
        if !model.connected {
            card("Cuenta") {
                Text("Conecta tu cuenta para ver los porcentajes del plan.").foregroundStyle(Color.inkSoft)
                Button("Conectar cuenta de Claude", action: actions.connect).buttonStyle(.borderedProminent)
            }
        }
        peakCard
        if let s = model.snapshot {
            HStack(spacing: 16) {
                tile("Tokens hoy", fmt(s.today.billable))
                tile("Últimas 5 horas", fmt(s.fiveHours.billable))
                tile("7 días", fmt(s.week.billable))
                tile("Media por día activo", fmt(dash.history.average))
            }
            card("Hoy por modelo") {
                bars(s.todayByModel.map { NamedUsage(name: prettyModel($0.model), tokens: $0.totals.billable) })
            }
        }
    }

    private func gauge(_ title: String, _ w: WindowLimit?) -> some View {
        let pct = AppModel.current(w)
        return card(title) {
            HStack(spacing: 18) {
                ZStack {
                    Ring(percent: pct, width: 10)
                    Text(pct.map { String(format: "%.0f%%", $0) } ?? "–")
                        .font(.system(size: 22, weight: .semibold, design: .rounded)).monospacedDigit()
                }
                .frame(width: 100, height: 100)
                VStack(alignment: .leading, spacing: 4) {
                    Text(pct.map { String(format: "%.0f%% disponible", max(0, 100 - $0)) } ?? "Sin datos")
                        .font(.system(size: 13, weight: .medium))
                    if let reset = w?.resetsAt, reset > Date() {
                        Text("Reinicia \(reset.formatted(.dateTime.weekday(.abbreviated).hour().minute().locale(Locale(identifier: "es"))))")
                            .font(.system(size: 12)).foregroundStyle(Color.inkSoft)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var peakCard: some View {
        let (color, text): (Color, String) = switch model.peak {
        case .normal: (.inkSoft, "Horario normal")
        case .soon(let at): (.claudeAmber, "Hora punta desde las \(at.formatted(date: .omitted, time: .shortened))")
        case .peak(let until): (.claudeRed, "Hora punta hasta las \(until.formatted(date: .omitted, time: .shortened))")
        }
        return card("Horario punta") {
            HStack(spacing: 8) {
                Circle().fill(color).frame(width: 9, height: 9)
                Text(text).font(.system(size: 13, weight: .medium))
                Spacer()
                Text("Afecta al chat; Claude Code está exento.").font(.system(size: 11)).foregroundStyle(Color.inkSoft)
            }
        }
    }

    // MARK: Historial

    @ViewBuilder private var history: some View {
        card("Tokens por día · últimos 30 días") {
            Chart(dash.history.days) { d in
                BarMark(x: .value("Día", d.day, unit: .day), y: .value("Tokens", d.tokens))
                    .foregroundStyle(Color.claude)
                    .cornerRadius(3)
            }
            .chartYAxis {
                AxisMarks { v in
                    AxisGridLine()
                    AxisValueLabel { if let n = v.as(Int.self) { Text(fmt(n)) } }
                }
            }
            .frame(height: 220)
            Text("Total \(fmt(dash.history.total)) · media \(fmt(dash.history.average)) por día activo · solo Claude Code, sin lecturas de caché")
                .font(.system(size: 11)).foregroundStyle(Color.inkSoft)
        }
        HStack(alignment: .top, spacing: 16) {
            card("Por modelo") { bars(dash.history.models) }
            card("Por proyecto") { bars(Array(dash.history.projects.prefix(8))) }
        }
    }

    private func bars(_ items: [NamedUsage]) -> some View {
        let top = max(items.first?.tokens ?? 1, 1)
        return VStack(spacing: 10) {
            if items.isEmpty { Text("Sin uso todavía").foregroundStyle(Color.inkSoft) }
            ForEach(items) { item in
                VStack(spacing: 4) {
                    HStack {
                        Text(item.name).lineLimit(1)
                        Spacer()
                        Text(fmt(item.tokens)).monospacedDigit().foregroundStyle(Color.inkSoft)
                    }
                    .font(.system(size: 12))
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.hairline)
                            Capsule().fill(Color.claude)
                                .frame(width: max(5, g.size.width * CGFloat(item.tokens) / CGFloat(top)))
                        }
                    }
                    .frame(height: 5)
                }
            }
        }
    }

    // MARK: Sesiones

    @ViewBuilder private var sessions: some View {
        card("Sesiones de Claude Code · 30 días") {
            if dash.history.sessions.isEmpty { Text("Sin sesiones").foregroundStyle(Color.inkSoft) }
            ForEach(dash.history.sessions.prefix(30)) { s in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                        Text("\(s.model) · \(s.last.formatted(.relative(presentation: .named).locale(Locale(identifier: "es"))))")
                            .font(.system(size: 11)).foregroundStyle(Color.inkSoft)
                    }
                    Spacer()
                    Text(fmt(s.tokens)).monospacedDigit().font(.system(size: 13))
                    Button("Abrir") {
                        if let id = s.appID, let url = URL(string: "claude://code/continue?session=\(id)") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .disabled(s.appID == nil)
                }
                .padding(.vertical, 3)
                Divider()
            }
        }
    }

    // MARK: Ajustes

    @ViewBuilder private var settingsPage: some View {
        card("Notch y barra de menús") {
            toggle("Mostrar mascota y anillo junto al notch", $settings.showNotch)
            toggle("Punto de horario punta", $settings.showPeakDot)
            row("Texto en la barra de menús") {
                Picker("", selection: $settings.menuText) {
                    Text("Tokens de hoy").tag("tokens")
                    Text("% de la sesión").tag("percent")
                    Text("Solo icono").tag("none")
                }
            }
            row("Apariencia") {
                Picker("", selection: $settings.appearance) {
                    Text("Sistema").tag("system")
                    Text("Clara").tag("light")
                    Text("Oscura").tag("dark")
                }
            }
        }
        card("Avisos") {
            toggle("Avisos desde el notch", $settings.showNotices)
            toggle("Sonido al avisar", $settings.sound)
            row("Duración del aviso: \(Int(settings.bannerSeconds)) s") {
                Slider(value: $settings.bannerSeconds, in: 5...15, step: 1).frame(width: 200)
            }
            Button("Probar aviso", action: actions.test)
        }
        card("Cuenta y datos") {
            row("Consultar el porcentaje cada") {
                Picker("", selection: $settings.refreshMinutes) {
                    ForEach([1, 2, 5, 10, 15], id: \.self) { Text("\($0) min").tag($0) }
                }
            }
            row(model.connected ? "Cuenta conectada" : "Cuenta sin conectar") {
                if model.connected { Button("Desconectar", action: actions.disconnect) }
                else { Button("Conectar", action: actions.connect) }
            }
        }
        peakEditor
        card("General") {
            toggle("Abrir al iniciar sesión", $settings.launchAtLogin)
            HStack {
                Button("Abrir registros", action: actions.folder)
                Button("Abrir Claude Duet", action: actions.duet)
                Spacer()
                Button("Salir de Claude Limit", action: actions.quit)
            }
        }
    }

    private var peakEditor: some View {
        let rules = Binding(get: { dash.peakRules }, set: { dash.peakRules = $0; actions.savePeak($0) })
        let names = ["Dom", "Lun", "Mar", "Mié", "Jue", "Vie", "Sáb"]
        return card("Horario punta") {
            HStack(spacing: 6) {
                ForEach(1...7, id: \.self) { day in
                    let on = rules.wrappedValue.days.contains(day)
                    Button(names[day - 1]) {
                        if on { rules.wrappedValue.days.removeAll { $0 == day } }
                        else { rules.wrappedValue.days.append(day) }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(on ? .white : Color.inkSoft)
                    .frame(width: 38, height: 24)
                    .background(on ? Color.claude : Color.hairline, in: Capsule())
                }
            }
            Stepper("Empieza a las \(rules.wrappedValue.start):00", value: rules.start, in: 0...23)
            Stepper("Termina a las \(rules.wrappedValue.end):00", value: rules.end, in: 1...23)
            Text("Horas en la zona \(rules.wrappedValue.timezone). Comprobado: \(rules.wrappedValue.verified).")
                .font(.system(size: 11)).foregroundStyle(Color.inkSoft)
        }
    }

    // MARK: Piezas

    private func toggle(_ title: String, _ value: Binding<Bool>) -> some View {
        row(title) { Toggle("", isOn: value).toggleStyle(.switch).controlSize(.small) }
    }

    private func row<C: View>(_ title: String, @ViewBuilder _ control: () -> C) -> some View {
        HStack {
            Text(title).font(.system(size: 13))
            Spacer()
            control().labelsHidden().fixedSize()
        }
    }

    private func tile(_ title: String, _ value: String) -> some View {
        card(title) { Text(value).font(.system(size: 22, weight: .semibold, design: .rounded)) }
    }

    private func card<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.inkSoft)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.hairline))
    }
}
