import SwiftUI

func tripTitle(_ u: URL) -> String {
    let n = u.deletingPathExtension().lastPathComponent
    let parts = n.components(separatedBy: "_")
    guard parts.count >= 2 else { return n }
    let d = parts[0].components(separatedBy: "-")
    let t = parts[1].components(separatedBy: "-")
    guard d.count == 3, t.count >= 2 else { return n }
    return "\(d[2])/\(d[1])/\(d[0])  \(t[0]):\(t[1])" + (parts.count > 2 && parts[2] == "demo" ? "  (demo)" : "")
}

struct TripsView: View {
    @EnvironmentObject private var ctrl: Ctrl
    @EnvironmentObject private var live: LiveData
    @State private var files: [URL] = []

    var body: some View {
        let connected = ctrl.conn == .on
        let secs = ctrl.recording ? Int(Date().timeIntervalSince(ctrl.recStart)) : 0
        NavigationStack {
            Page {
                PageTitle("Trayectos")
                GlassCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(ctrl.recording
                             ? "Grabando: \(ctrl.recCount) lecturas, \(secs / 60):\(String(format: "%02d", secs % 60))"
                             : "Graba todos los indicadores visibles y guárdalos para revisarlos o exportarlos a CSV.")
                        Button {
                            if ctrl.recording {
                                ctrl.stopRecording()
                                files = ctrl.trips()
                            } else {
                                ctrl.startRecording()
                            }
                        } label: {
                            Label(ctrl.recording ? "Detener y guardar" : "Empezar grabación",
                                  systemImage: ctrl.recording ? "stop.fill" : "circle.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(ctrl.recording ? .red : .blue)
                        .disabled(!connected)
                        if !connected {
                            Text("Conecta primero (o usa el modo demo).").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                if files.isEmpty {
                    Text("Aún no hay trayectos guardados.").foregroundStyle(.secondary).padding(24)
                }
                ForEach(files, id: \.self) { f in
                    NavigationLink {
                        TripDetail(url: f)
                    } label: {
                        GlassCard {
                            HStack(spacing: 12) {
                                Image(systemName: "map").foregroundStyle(.blue)
                                Text(tripTitle(f)).fontWeight(.medium)
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.secondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { files = ctrl.trips() }
        }
    }
}

struct TripDetail: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @State private var cols: [String] = []
    @State private var data: [[Double]] = []
    @State private var dur = 0.0
    @State private var sel = 0

    private func parse() {
        guard let s = try? String(contentsOf: url, encoding: .utf8) else { return }
        let lines = s.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n")
        guard let first = lines.first else { return }
        cols = Array(first.components(separatedBy: ",").dropFirst())
        var d = Array(repeating: [Double](), count: cols.count)
        for l in lines.dropFirst() {
            let c = l.components(separatedBy: ",")
            dur = Double(c[0]) ?? dur
            for i in 0..<cols.count where i + 1 < c.count {
                if let v = Double(c[i + 1]) { d[i].append(v) }
            }
        }
        data = d
    }

    private func avg(_ a: [Double]) -> Double { a.reduce(0, +) / Double(a.count) }

    var body: some View {
        Page {
            if !cols.isEmpty {
                GlassCard {
                    Text("Duración \(Int(dur) / 60) min \(Int(dur.rounded()) % 60) s, \(data.first?.count ?? 0) lecturas").fontWeight(.semibold)
                }
                GlassCard {
                    VStack(spacing: 10) {
                        LineChart(values: data[min(sel, data.count - 1)]).frame(height: 180)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(0..<cols.count, id: \.self) { i in
                                    Button(cols[i].components(separatedBy: " (")[0]) { sel = i }
                                        .buttonStyle(.bordered)
                                        .tint(sel == i ? .blue : .gray)
                                }
                            }
                        }
                    }
                }
                ForEach(0..<cols.count, id: \.self) { i in
                    if !data[i].isEmpty {
                        GlassCard {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(cols[i]).font(.subheadline.weight(.semibold))
                                Text("mín \(fmt(data[i].min(), 1))  media \(fmt(avg(data[i]), 1))  máx \(fmt(data[i].max(), 1))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                ShareLink(item: url) {
                    Label("Compartir CSV", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .navigationTitle("Trayecto")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(role: .destructive) {
                    try? FileManager.default.removeItem(at: url)
                    dismiss()
                } label: { Image(systemName: "trash") }
            }
        }
        .onAppear { parse() }
    }
}
