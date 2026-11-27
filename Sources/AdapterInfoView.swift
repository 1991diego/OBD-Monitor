import SwiftUI

struct AdapterInfoView: View {
    @EnvironmentObject private var ctrl: Ctrl
    @State private var info: AdapterInfo?
    @State private var loading = false

    private var ready: Bool { ctrl.conn == .on && !ctrl.isDemo }

    private func load() async {
        loading = true
        info = await ctrl.readAdapterInfo()
        loading = false
    }

    private func pidName(_ cmd: String) -> String {
        allPids.first { $0.cmd == cmd }?.name ?? ""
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
