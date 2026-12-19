// Panel que se abre desde la barra de menús o desde el notch.

import SwiftUI

final class AppModel: ObservableObject {
    @Published var snapshot: Snapshot?
    @Published var limits: PlanLimits?
    @Published var connected = false
    @Published var peak = PeakStatus.normal

    /// Porcentaje vigente: si la ventana ya se reinició, vale 0.
    static func current(_ w: WindowLimit?) -> Double? {
        guard let w else { return nil }
        if let reset = w.resetsAt, reset < Date() { return 0 }
        return w.usedPercent
    }
}

struct PopoverView: View {
    @ObservedObject var model: AppModel
    var onRefresh: () -> Void = {}
    var onTest: () -> Void = {}
    var onFolder: () -> Void = {}
    var onQuit: () -> Void = {}
    var onConnect: () -> Void = {}
    var onDisconnect: () -> Void = {}
    var onDuet: () -> Void = {}
    var onDashboard: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            peakRow
            limitsCard
            if let s = model.snapshot {
                tokensCard(s)
                if !s.todayByModel.isEmpty { modelsCard(s) }
            }
            Button(action: onDashboard) {
                Label("Abrir dashboard", systemImage: "macwindow")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(Color.claude, in: Capsule())
            }
            .buttonStyle(.plain)
            footer
        }
        .padding(16)
        .frame(width: 320)
        .background(Color.paper)
    }

    private var header: some View {
        HStack(spacing: 10) {
            MascotView(pixel: 2)
            Text("Claude Limit")
                .font(.system(size: 20, weight: .medium, design: .serif))
                .foregroundStyle(Color.ink)
            Spacer()
            if let s = model.snapshot {
                Text(s.updated, style: .time)
                    .font(.system(size: 11))
                    .foregroundStyle(Color.inkSoft)
            }
        }
    }

    @ViewBuilder private var peakRow: some View {
        switch model.peak {
        case .normal: EmptyView()
        case .soon(let at): peakLabel(.claudeAmber, "Hora punta desde las \(hour(at))")
        case .peak(let until): peakLabel(.claudeRed, "Hora punta hasta las \(hour(until))")
        }
    }

    private func peakLabel(_ color: Color, _ title: String) -> some View {
        card {
            HStack(alignment: .top, spacing: 8) {
                Circle().fill(color).frame(width: 9, height: 9).padding(.top, 3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.ink)
                    Text("Afecta al chat de claude.ai; Claude Code está exento.")
                        .font(.system(size: 10)).foregroundStyle(Color.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func hour(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    @ViewBuilder private var limitsCard: some View {
        card {
            if let l = model.limits {
                HStack(spacing: 0) {
                    gauge("Sesión · 5 h", l.fiveHour)
                    Divider().frame(height: 90)
                    gauge("Semana", l.sevenDay)
                }
                let minutes = Int(Date().timeIntervalSince(l.updated) / 60)
                if minutes >= 30 {
                    Text("Dato de hace \(minutes) min")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.inkSoft)
                        .frame(maxWidth: .infinity)
                }
            } else {
                HStack(spacing: 12) {
                    Ring(percent: nil, width: 5).frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Límites del plan sin datos")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.ink)
                        Text(model.connected ? "Consultando tu uso…" : "Inicia sesión una vez y se actualizará solo.")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                if !model.connected {
                    Button(action: onConnect) {
                        Text("Conectar cuenta de Claude")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(Color.claude, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func gauge(_ title: String, _ window: WindowLimit?) -> some View {
        let pct = AppModel.current(window)
        return VStack(spacing: 6) {
            ZStack {
                Ring(percent: pct, width: 7)
                Text(pct.map { String(format: "%.0f%%", $0) } ?? "–")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Color.ink)
            }
            .frame(width: 72, height: 72)
            Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.ink)
            Text(resetText(window)).font(.system(size: 10)).foregroundStyle(Color.inkSoft)
        }
        .frame(maxWidth: .infinity)
    }

    private func resetText(_ w: WindowLimit?) -> String {
        guard let reset = w?.resetsAt, reset > Date() else { return " " }
        let df = DateFormatter()
        df.locale = Locale(identifier: "es")
        df.dateFormat = Calendar.current.isDateInToday(reset) ? "'Reinicia' HH:mm" : "'Reinicia' EEE HH:mm"
        return df.string(from: reset)
    }

    private func tokensCard(_ s: Snapshot) -> some View {
        card {
            HStack(alignment: .top, spacing: 0) {
                stat("Hoy", s.today.billable)
                stat("Últimas 5 h", s.fiveHours.billable)
                stat("7 días", s.week.billable)
            }
            Text("Tokens sin contar lecturas de caché")
                .font(.system(size: 10))
                .foregroundStyle(Color.inkSoft)
        }
    }

    private func stat(_ title: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 11)).foregroundStyle(Color.inkSoft)
            Text(fmt(value))
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func modelsCard(_ s: Snapshot) -> some View {
        let top = max(s.todayByModel.first?.totals.billable ?? 1, 1)
        return card {
            ForEach(s.todayByModel, id: \.model) { item in
                VStack(spacing: 4) {
                    HStack {
                        Text(prettyModel(item.model)).font(.system(size: 12, weight: .medium))
                        Spacer()
                        Text(fmt(item.totals.billable)).font(.system(size: 12)).monospacedDigit()
                            .foregroundStyle(Color.inkSoft)
                    }
                    .foregroundStyle(Color.ink)
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.hairline)
                            Capsule().fill(Color.claude)
                                .frame(width: max(5, g.size.width * CGFloat(item.totals.billable) / CGFloat(top)))
                        }
                    }
                    .frame(height: 5)
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 14) {
            icon("arrow.clockwise", "Actualizar", onRefresh)
            icon("bell", "Probar aviso", onTest)
            icon("folder", "Abrir registros", onFolder)
            icon("bubble.left.and.bubble.right", "Abrir Claude Duet", onDuet)
            if model.connected {
                icon("person.crop.circle.badge.xmark", "Desconectar cuenta", onDisconnect)
            }
            Spacer()
            icon("power", "Salir", onQuit)
        }
        .padding(.horizontal, 4)
    }

    private func icon(_ symbol: String, _ help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.inkSoft)
                .frame(width: 24, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.hairline))
    }
}
