import SwiftUI
import Charts

struct DataView: View {
    @EnvironmentObject private var ctrl: Ctrl
    @State private var showDevices = false
    @State private var showIndicators = false

    @ViewBuilder
    private func tile(_ p: Pid) -> some View {
        switch ctrl.indicatorStyle {
        case 1: RingTile(pid: p)
        case 2: IconTile(pid: p)
        default: GraphTile(p: p)
        }
    }

    var body: some View {
        NavigationStack {
            Page {
                GlassCard {
                    HStack(spacing: 12) {
                        Image(systemName: "antenna.radiowaves.left.and.right")
                            .foregroundStyle(ctrl.conn == .on ? Color.blue : Color.secondary)
                        Text(ctrl.status).font(.subheadline.weight(.medium))
                        Spacer()
                        switch ctrl.conn {
                        case .on:
                            Button("Desconectar") { Task { await ctrl.disconnect() } }
                        case .connecting:
                            ProgressView()
                        default:
                            Button("Conectar") { showDevices = true }.buttonStyle(.borderedProminent)
                        }
                    }
                }
                if ctrl.conn == .off || ctrl.conn == .error {
                    GlassCard {
                        HStack {
                            Text("Prueba la app sin coche").foregroundStyle(.secondary)
                            Spacer()
                            Button("Modo demo") { ctrl.startDemo() }
                        }
                    }
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: ctrl.indicatorStyle == 0 ? 300 : 160), spacing: 12, alignment: .top)], spacing: 12) {
                    ForEach(ctrl.shown) { p in
                        NavigationLink {
                            GraphView(pid: p)
                        } label: {
                            tile(p)
                        }
                        .buttonStyle(.plain)
                    }
                }
                if ctrl.conn == .on { ExtendedCard() }
            }
            .navigationTitle("Datos")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { showIndicators = true } label: { Image(systemName: "checklist") }
                        .accessibilityLabel("Editar indicadores")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if ctrl.recording { Image(systemName: "circle.fill").foregroundStyle(.red) }
                }
            }
            .sheet(isPresented: $showIndicators) {
                NavigationStack {
                    IndicatorsView()
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Listo") { showIndicators = false }
                            }
                        }
                }
            }
            .sheet(isPresented: $showDevices) { DevicesView() }
        }
    }
}

struct GraphTile: View {
    @EnvironmentObject private var ctrl: Ctrl
    @EnvironmentObject private var live: LiveData
    let p: Pid
    @ScaledMetric(relativeTo: .largeTitle) private var bigNumber: CGFloat = 38

    var body: some View {
        GlassCard {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(p.name).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(ctrl.show(p, live.values[p.id]))
                            .font(.system(size: bigNumber, weight: .bold)).monospacedDigit()
                        Text(ctrl.unitLabel(p)).font(.callout.weight(.medium)).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Image(systemName: "chart.xyaxis.line").foregroundStyle(.secondary)
            }
        }
    }
}

struct ExtendedCard: View {
    @EnvironmentObject private var ctrl: Ctrl
    @State private var loading = false

    private func val(_ p: Probe) -> String {
        if ctrl.extValues.isEmpty { return "—" }
        let v = ctrl.extValues[p.did] ?? ""
        guard let d = Double(v) else { return "sin respuesta" }
        let c = ctrl.units.convert(d, unit: p.unit, decimals: 1)
        return fmt(c.value, c.decimals) + " " + c.unit
    }

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Datos extendidos").font(.headline)
                    Spacer()
                    Text("Experimental").font(.caption.weight(.semibold)).foregroundStyle(.orange)
                }
                Text("Pregunta a la centralita con señales específicas de BMW. Puede que tu E91 no responda.")
                    .font(.footnote).foregroundStyle(.secondary)
                ForEach(probes, id: \.did) { p in
                    HStack {
                        Text(p.name)
                        Spacer()
                        Text(val(p)).fontWeight(.semibold)
                    }
                }
                HStack {
                    Spacer()
                    Button(loading ? "Consultando…" : "Consultar") {
                        loading = true
                        Task {
                            await ctrl.readExtended()
                            loading = false
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(loading)
                }
            }
        }
    }
}

struct LineChart: View {
    let values: [Double]
    var body: some View {
        Chart {
            ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                LineMark(x: .value("n", i), y: .value("v", v))
                    .foregroundStyle(Color.blue)
            }
        }
        .chartXAxis(.hidden)
    }
}

struct GraphView: View {
    @EnvironmentObject private var ctrl: Ctrl
    @EnvironmentObject private var live: LiveData
    let pid: Pid

    var body: some View {
        let h = live.history[pid.id] ?? []
        Page {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(ctrl.show(pid, live.values[pid.id])).font(.system(size: 56, weight: .bold)).monospacedDigit()
                Text(ctrl.unitLabel(pid)).font(.title3).foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 8)
            GlassCard { LineChart(values: h.map { ctrl.conv(pid, $0) }).frame(height: 240) }
            GlassCard {
                HStack {
                    stat("Mín", h.min())
                    Spacer()
                    stat("Media", h.isEmpty ? nil : h.reduce(0, +) / Double(h.count))
                    Spacer()
                    stat("Máx", h.max())
                }
            }
            Text("Últimas \(h.count) lecturas. Se reinician al reconectar.")
                .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8)
        }
        .navigationTitle(pid.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func stat(_ l: String, _ v: Double?) -> some View {
        VStack(spacing: 2) {
            Text(l).font(.footnote).foregroundStyle(.secondary)
            Text(ctrl.show(pid, v)).font(.title2.weight(.semibold)).monospacedDigit()
        }
    }
}
