import SwiftUI

struct DevicesView: View {
    @EnvironmentObject private var ctrl: Ctrl
    @Environment(\.dismiss) private var dismiss
    @State private var devs: [(name: String, address: String)] = []
    @State private var scanning = false
    @State private var scanned = false
    @State private var err: String?
    @State private var off = false

    private let likely = try? NSRegularExpression(pattern: "obd|elm|vlink|vgate|allstric|veepeak|konnwei|carista|icar|viecar|scan|bluedriver", options: .caseInsensitive)

    private func isLikely(_ n: String) -> Bool {
        likely?.firstMatch(in: n, range: NSRange(n.startIndex..., in: n)) != nil
    }

    private func scan() async {
        scanning = true
        err = nil
        try? await Task.sleep(nanoseconds: 600_000_000)
        if !ctrl.ble.isOn {
            off = true
            scanning = false
            return
        }
        off = false
        let r: Result<[(name: String, address: String)], Error> = await withCheckedContinuation { c in
            ctrl.ble.scan(secs: 7) { c.resume(returning: $0) }
        }
        switch r {
        case .success(let list):
            devs = list.filter { !$0.name.isEmpty }.sorted {
                let la = isLikely($0.name) ? 0 : 1, lb = isLikely($1.name) ? 0 : 1
                return la != lb ? la < lb : $0.name < $1.name
            }
        case .failure(let e):
            err = "No se pudo buscar por BLE: \(e.localizedDescription)"
        }
        scanning = false
        scanned = true
    }

    var body: some View {
        NavigationStack {
            List {
                if off {
                    Text("El Bluetooth está apagado o sin permiso. Enciéndelo (o permite Bluetooth en Ajustes) y vuelve a buscar.")
                }
                if let e = err { Text(e) }
                Section {
                    Button {
                        ctrl.startDemo()
                        dismiss()
                    } label: {
                        Label("Modo demo (sin coche)", systemImage: "play.circle")
                    }
                } header: { Text("Probar la app") } footer: { Text("Datos simulados, para ver cómo funciona sin el adaptador.") }
                Section {
                    Button {
                        Task { await scan() }
                    } label: {
                        HStack {
                            Label(scanning ? "Buscando…" : "Buscar adaptadores BLE", systemImage: "magnifyingglass")
                            Spacer()
                            if scanning { ProgressView() }
                        }
                    }
                    .disabled(scanning)
                } header: { Text("Bluetooth LE") }
                if scanned && devs.isEmpty && !scanning && !off {
                    Text("No se ha encontrado ningún adaptador BLE. Con el coche en contacto, acércalo e inténtalo otra vez.")
                        .foregroundStyle(.secondary)
                }
                ForEach(devs, id: \.address) { d in
                    Button {
                        let a = d.address, n = d.name
                        Task { await ctrl.connect(address: a, name: n) }
                        dismiss()
                    } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(d.name).fontWeight(.semibold)
                                Text(d.address).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if isLikely(d.name) { Text("OBD").font(.caption).foregroundStyle(.secondary) }
                            if d.address == ctrl.lastDevice { Text("Último").font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                    .foregroundStyle(.primary)
                }
            }
            .navigationTitle("Conectar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) { Button("Cerrar") { dismiss() } }
            }
            .task { await scan() }
        }
    }
}
