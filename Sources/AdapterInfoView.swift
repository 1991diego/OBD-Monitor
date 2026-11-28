import SwiftUI

struct AdapterInfoView: View {
    @EnvironmentObject private var ctrl: Ctrl
    @State private var info: AdapterInfo?
    @State private var loading = false
    @State private var benching = false
    @State private var bench: String?
    @State private var probing = false
    @State private var probeOut: [(cmd: String, raw: String)] = []

    private var ready: Bool { ctrl.conn == .on && !ctrl.isDemo }

    private func load() async {
        loading = true
        info = await ctrl.readAdapterInfo()
        loading = false
    }

    private func runBench() async {
        benching = true
        let r = await ctrl.benchmark()
        if r.reads == 0 || r.secs <= 0 {
            bench = "sin respuesta"
        } else {
            let rps = Double(r.reads) / r.secs
            bench = fmt(rps, 1) + " por segundo (" + fmt(1000 / rps, 0) + " ms cada una)"
        }
        benching = false
    }

    private func runProbe() async {
        probing = true
        probeOut = await ctrl.probeDiesel()
        probing = false
    }

    private func pidName(_ cmd: String) -> String {
        allPids.first { $0.cmd == cmd }?.name ?? stdPidNames[cmd.uppercased()] ?? "Sin nombre estándar"
    }

    var body: some View {
        List {
            if !ready {
                Section {
                    Text(ctrl.isDemo ? "No disponible en modo demo. Conecta el adaptador al coche." : "Conecta el adaptador para ver su información.")
                        .foregroundStyle(.secondary)
                }
                .rowBG()
            } else {
                Section {
                    Button {
                        Task { await load() }
                    } label: {
                        HStack {
                            Text(info == nil ? "Consultar adaptador" : "Consultar de nuevo")
                            Spacer()
                            if loading { ProgressView() }
                        }
                    }
                    .disabled(loading)
                } footer: {
                    Text("Solo lee. No escribe nada en el coche.")
                }
                .rowBG()
                Section {
                    Button {
                        Task { await runBench() }
                    } label: {
                        HStack {
                            Text(benching ? "Midiendo…" : "Medir velocidad de lectura (5 s)")
                            Spacer()
                            if benching { ProgressView() }
                        }
                    }
                    .disabled(benching || loading)
                    if let b = bench {
                        LabeledContent("Lecturas", value: b)
                    }
                } header: {
                    Text("Velocidad")
                } footer: {
                    Text("Pide los indicadores activos durante 5 segundos y cuenta cuántas lecturas completa. Solo lee.")
                }
                .rowBG()
                Section {
                    Button {
                        Task { await runProbe() }
                    } label: {
                        HStack {
                            Text(probing ? "Sondeando…" : "Sondear PIDs diésel")
                            Spacer()
                            if probing { ProgressView() }
                        }
                    }
                    .disabled(probing || loading || benching)
                    ForEach(probeOut, id: \.cmd) { r in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(r.cmd).font(.system(.body, design: .monospaced))
                                Spacer()
                                Text(stdPidNames[r.cmd] ?? "").font(.caption).foregroundStyle(.secondary)
                            }
                            Text(r.raw).font(.system(.caption, design: .monospaced))
                                .foregroundStyle(r.raw == "NO DATA" ? .secondary : .primary)
                        }
                    }
                } header: {
                    Text("Sondeo diésel")
                } footer: {
                    Text("Pregunta al coche por PIDs de diésel (raíl, EGR, escape, DPF, lambda) y enseña la respuesta cruda. Solo lee.")
                }
                .rowBG()
                if let i = info {
                    Section {
                        LabeledContent("Versión (ATI)", value: i.version)
                        LabeledContent("Descripción (AT@1)", value: i.description)
                        LabeledContent("Protocolo del coche", value: i.protocolName)
                        LabeledContent("Voltaje que ve", value: i.voltage)
                    } header: {
                        Text("Adaptador")
                    } footer: {
                        Text("Muchos adaptadores baratos dicen ser ELM327 v1.5 o v2.1 sin serlo. Si la descripción no responde, suele ser un clónico. Para lectura de motor sirve igual.")
                    }
                    .rowBG()
                    Section {
                        if i.pids.isEmpty {
                            Text("El coche no ha respondido.").foregroundStyle(.secondary)
                        }
                        ForEach(i.pids, id: \.self) { c in
                            HStack {
                                Text(c).font(.system(.body, design: .monospaced))
                                Spacer()
                                Text(pidName(c)).foregroundStyle(.secondary)
                            }
                        }
                    } header: {
                        Text("Datos que soporta tu coche (\(i.pids.count))")
                    }
                    .rowBG()
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle("Info del adaptador")
        .navigationBarTitleDisplayMode(.inline)
        .task { if ready && info == nil { await load() } }
    }
}
