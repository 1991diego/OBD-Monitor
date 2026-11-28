import SwiftUI

struct FaultsView: View {
    @EnvironmentObject private var ctrl: Ctrl
    @State private var codes: [String]?
    @State private var loading = false
    @State private var msg: String?
    @State private var confirmClear = false

    private func read() async {
        loading = true
        msg = nil
        do { codes = try await ctrl.readDtcs() } catch { msg = "No se pudo leer: \(error.localizedDescription)" }
        loading = false
    }

    private func clear() async {
        do {
            try await ctrl.clearDtcs()
            codes = []
            msg = "Fallos borrados."
        } catch {
            msg = "No se pudo borrar: \(error.localizedDescription)"
        }
    }

    var body: some View {
        let connected = ctrl.conn == .on
        NavigationStack {
            Page {
                PageTitle("Fallos del motor")
                GlassCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(connected ? "Lee los códigos de avería guardados en la centralita del motor." : "Conecta con el adaptador (o usa el modo demo) para leer fallos.")
                            .foregroundStyle(.secondary)
                        HStack(spacing: 10) {
                            Button(loading ? "Leyendo…" : "Leer fallos") { Task { await read() } }
                                .buttonStyle(.borderedProminent)
                                .disabled(!connected || loading)
                            Button("Borrar") { confirmClear = true }
                                .buttonStyle(.bordered)
                                .disabled(!connected || loading || codes == nil)
                        }
                    }
                }
                if let m = msg {
                    Text(m).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8)
                }
                if let c = codes, c.isEmpty, msg == nil {
                    GlassCard {
                        HStack(spacing: 12) {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            Text("Sin fallos guardados").fontWeight(.semibold)
                        }
                    }
                }
                ForEach(codes ?? [], id: \.self) { c in
                    GlassCard {
                        HStack(alignment: .top, spacing: 14) {
                            Text(c).font(.headline).foregroundStyle(.blue)
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(Color.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            Text(dtcEs[c] ?? "sin descripción")
                                .foregroundStyle(dtcEs[c] == nil ? Color.secondary : Color.primary)
                        }
                    }
                }
                if let c = codes, !c.isEmpty {
                    Text("Las descripciones son genéricas OBD-II. Los códigos del fabricante (por ejemplo P1xxx) pueden salir como \"sin descripción\".")
                        .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .alert("¿Borrar fallos?", isPresented: $confirmClear) {
                Button("Cancelar", role: .cancel) {}
                Button("Borrar", role: .destructive) { Task { await clear() } }
            } message: {
                Text("Se borran los códigos y los datos congelados de la centralita. Si el fallo persiste, volverá a aparecer.")
            }
        }
    }
}
