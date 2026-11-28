import Foundation
import SwiftUI

enum Conn { case off, connecting, on, error }

let freqMs = [300, 800, 2000]

func fmt(_ v: Double?, _ d: Int) -> String {
    guard let v = v else { return "—" }
    return String(format: "%.\(d)f", v).replacingOccurrences(of: ".", with: ",")
}

/// Datos en vivo (valores e historial). Va aparte de Ctrl para que solo se redibujen
/// las pantallas que los muestran, y se avisa una sola vez por ciclo de lectura.
@MainActor
final class LiveData: ObservableObject {
    var values: [String: Double] = [:]
    var history: [String: [Double]] = [:]

    func commit(_ v: [String: Double], _ h: [String: [Double]]) {
        values = v
        history = h
        objectWillChange.send()
    }

    func reset() {
        values = [:]
        history = [:]
        objectWillChange.send()
    }
}

@MainActor
final class Ctrl: ObservableObject {
    let ble = Ble()
    lazy var client = ObdClient(ble: ble)
    let demo = Demo()
    let live = LiveData()

    @Published var conn: Conn = .off { didSet { applyIdle() } }
    @Published var status = "Sin conectar"
    @Published var isDemo = false
    @Published var theme = 0          // 0 sistema, 1 claro, 2 oscuro
    @Published var freq = 1
    @Published var glass = 0.5        // 0 muy claro .. 1 tintado
    @Published var darkStyle = 0      // 0 oscuro (negro), 1 tenue (azul oscuro)
    @Published var imperial = false
    @Published var keepAwake = true   // pantalla siempre encendida mientras esta conectado
    @Published var indicatorStyle = 2 // 0 numeros, 1 esfera, 2 iconos (por defecto)
    @Published var pressure = 0       // 0 bar, 1 psi, 2 kPa
    @Published var fontSize = 1       // 0 mas pequeño, 1 por defecto, 2 mas grande
    @Published var order: [String] = allPids.map { $0.id }
    @Published var enabled: Set<String> = defaultEnabledIds
    @Published var supported: Set<String> = []
    @Published var carName = ""
    @Published var extValues: [String: String] = [:]
    @Published var recording = false
    var lastDevice: String?
    var recStart = Date()
    var recCols: [String] = []
    var recCount = 0
    var recURL: URL?
    var recHandle: FileHandle?
    var onDataTab = true      // la pestaña Datos esta visible
    var inCycle = false       // hay un ciclo de lectura en curso
    static let fastIds: Set<String> = ["rpm", "vel", "tur", "ace"]

    var foreground = true
    var busy = false
    var generation = 0

    let dir: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    var tripsDir: URL { dir.appendingPathComponent("trips") }

    var scheme: ColorScheme? { [nil, .light, .dark][min(max(theme, 0), 2)] }

    var units: Units { Units(imperial: imperial, pressure: pressure) }
    var rowColor: Color { darkStyle == 1 ? Color(hex: 0x222D40) : Color(hex: 0x1C1C1E) }

    /// Valor de un indicador en las unidades elegidas, ya formateado.
    func show(_ p: Pid, _ v: Double?) -> String {
        guard let v = v else { return "—" }
        if v.isNaN { return "NO DATA" }
        let c = units.convert(v, unit: p.unit, decimals: p.decimals)
        return fmt(c.value, c.decimals)
    }
    func conv(_ p: Pid, _ v: Double) -> Double { units.convert(v, unit: p.unit, decimals: p.decimals).value }
    func unitLabel(_ p: Pid) -> String { units.convert(0, unit: p.unit, decimals: p.decimals).unit }

    var shown: [Pid] {
        order.filter { enabled.contains($0) && (isDemo || !pidById($0).gated || supported.contains($0)) }.map { pidById($0) }
    }

    // MARK: Ajustes (mismo formato settings.json que la versión Flutter)
    func load() async {
        let f = dir.appendingPathComponent("settings.json")
        guard let data = try? Data(contentsOf: f),
              let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        theme = j["theme"] as? Int ?? 0
        freq = min(max(j["freq"] as? Int ?? 1, 0), 2)
        glass = min(max((j["glass"] as? NSNumber)?.doubleValue ?? 0.5, 0), 1)
        darkStyle = min(max(j["darkStyle"] as? Int ?? 0, 0), 1)
        imperial = j["imperial"] as? Bool ?? false
        keepAwake = j["keepAwake"] as? Bool ?? true
        applyIdle()
        indicatorStyle = min(max(j["indicatorStyle"] as? Int ?? 2, 0), 2)
        pressure = min(max(j["pressure"] as? Int ?? 0, 0), 2)
        fontSize = min(max(j["fontSize"] as? Int ?? 1, 0), 2)
        if let o = j["order"] as? [String] { order = o.filter { id in allPids.contains { $0.id == id } } }
        for p in allPids where !order.contains(p.id) { order.append(p.id) }
        if let e = j["enabled"] as? [String] { enabled = Set(e) }
        lastDevice = j["last"] as? String
    }

    func applyIdle() {
        UIApplication.shared.isIdleTimerDisabled = keepAwake && conn == .on
    }

    func save() {
        var j: [String: Any] = ["theme": theme, "freq": freq, "glass": glass, "darkStyle": darkStyle, "imperial": imperial, "indicatorStyle": indicatorStyle, "keepAwake": keepAwake, "pressure": pressure, "fontSize": fontSize, "order": order, "enabled": Array(enabled)]
        if let l = lastDevice { j["last"] = l }
        if let data = try? JSONSerialization.data(withJSONObject: j) {
            try? data.write(to: dir.appendingPathComponent("settings.json"))
        }
    }

    // MARK: Conexión
    func startDemo() {
        generation += 1
        isDemo = true
        carName = ""
        conn = .on
        status = "Modo demo"
        supported = Set(allPids.map { $0.id })
        live.reset()
        let gen = generation
        Task { await loop(gen) }
    }

    func connect(address: String, name: String) async {
        generation += 1
        let gen = generation
        isDemo = false
        conn = .connecting
        status = "Conectando a \(name)…"
        do {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                ble.connect(address) { r in c.resume(with: r) }
            }
            status = "Iniciando adaptador…"
            try await client.initAdapter()
            status = "Detectando indicadores…"
            let s = await client.supported()
            if s.isEmpty {
                conn = .error
                status = "El adaptador conecta, pero el coche no responde. ¿Contacto puesto?"
                return
            }
            supported = Set(allPids.filter { s.contains($0.cmd) || $0.id == "vol" }.map { $0.id })
            carName = carNameFor(vin: await client.readVin())
            lastDevice = address
            save()
            conn = .on
            status = "Conectado a \(name)"
            live.reset()
            Task { await loop(gen) }
        } catch {
            conn = .error
            status = "No se pudo conectar: \(error.localizedDescription)"
        }
    }

    func disconnect() async {
        generation += 1
        if recording { _ = stopRecording() }
        ble.close()
        isDemo = false
        carName = ""
        conn = .off
        status = "Sin conectar"
    }

    private func loop(_ gen: Int) async {
        var cycle = 0
        while gen == generation {
            if !foreground || busy || !(onDataTab || recording) {
                try? await Task.sleep(nanoseconds: 300_000_000)
                continue
            }
            inCycle = true
            let list = shown
            // Prioridad: RPM, velocidad, turbo y acelerador en cada ciclo; el resto cada 4.
            let due = list.filter { cycle % 4 == 0 || Ctrl.fastIds.contains($0.id) }
            var fresh: [String: Double] = [:]
            do {
                for p in due {
                    if gen != generation { inCycle = false; return }
                    var v: Double?
                    if isDemo { v = demo.value(p.id) } else { v = try await client.read(p) }
                    if let v = v { fresh[p.id] = v }
                    else if !p.gated { fresh[p.id] = Double.nan }
                }
            } catch {
                inCycle = false
                if gen != generation { return }
                conn = .error
                status = "Conexión perdida: \(error.localizedDescription)"
                return
            }
            inCycle = false
            if gen != generation { return }
            var vals = live.values
            var hist = live.history
            for p in due {
                if let v = fresh[p.id] {
                    vals[p.id] = v
                    if !v.isNaN {
                        var h = hist[p.id] ?? []
                        h.append(v)
                        if h.count > 120 { h.removeFirst() }
                        hist[p.id] = h
                    }
                } else {
                    vals.removeValue(forKey: p.id)
                }
            }
            live.commit(vals, hist)
            if recording { writeRow(vals) }
            cycle += 1
            let wait = isDemo ? 400 : freqMs[freq]
            try? await Task.sleep(nanoseconds: UInt64(wait) * 1_000_000)
        }
    }

    // MARK: Grabación (se escribe al archivo fila a fila)
    func startRecording() {
        recCols = shown.map { $0.id }
        recStart = Date()
        recCount = 0
        try? FileManager.default.createDirectory(at: tripsDir, withIntermediateDirectories: true)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let name = f.string(from: recStart) + (isDemo ? "_demo" : "") + ".csv"
        let head = (["tiempo_s"] + recCols.map { "\(pidById($0).name) (\(pidById($0).unit))" }).joined(separator: ",")
        let u = tripsDir.appendingPathComponent(name)
        if FileManager.default.createFile(atPath: u.path, contents: Data((head + "\n").utf8)) {
            recHandle = try? FileHandle(forWritingTo: u)
            _ = try? recHandle?.seekToEnd()
            recURL = u
        }
        recording = true
    }

    private func writeRow(_ vals: [String: Double]) {
        guard let h = recHandle else { return }
        let t = Date().timeIntervalSince(recStart)
        let cols = recCols.map { id -> String in
            guard let v = vals[id], !v.isNaN else { return "" }
            return String(format: "%.\(pidById(id).decimals + 1)f", v)
        }
        let line = ([String(format: "%.1f", t)] + cols).joined(separator: ",") + "\n"
        try? h.write(contentsOf: Data(line.utf8))
        recCount += 1
    }

    @discardableResult
    func stopRecording() -> URL? {
        recording = false
        try? recHandle?.close()
        recHandle = nil
        let u = recURL
        recURL = nil
        if let u = u, recCount <= 1 {
            try? FileManager.default.removeItem(at: u)
            return nil
        }
        return u
    }

    func trips() -> [URL] {
        let l = (try? FileManager.default.contentsOfDirectory(at: tripsDir, includingPropertiesForKeys: nil)) ?? []
        return l.filter { $0.pathExtension == "csv" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    // MARK: Fallos y datos extendidos
    func readDtcs() async throws -> [String] {
        if isDemo { return demo.dtcs() }
        busy = true
        defer { busy = false }
        try? await Task.sleep(nanoseconds: 500_000_000)
        return try await client.readDtc()
    }

    func clearDtcs() async throws {
        if isDemo { return }
        busy = true
        defer { busy = false }
        try? await Task.sleep(nanoseconds: 500_000_000)
        try await client.clearDtc()
    }

    func readAdapterInfo() async -> AdapterInfo {
        busy = true
        defer { busy = false }
        try? await Task.sleep(nanoseconds: 500_000_000)
        return await client.adapterInfo()
    }

    /// Sondeo de PIDs diésel: respuesta cruda, solo lectura.
    func probeDiesel() async -> [(cmd: String, raw: String)] {
        busy = true
        defer { busy = false }
        var w = 0
        while inCycle && w < 30 {
            try? await Task.sleep(nanoseconds: 100_000_000)
            w += 1
        }
        let cmds = ["0123", "0124", "0125", "012C", "012D", "0159", "0169", "016D", "016E", "0170", "0178", "017A", "017B", "017C", "0183"]
        return await client.probe(cmds)
    }

    /// Mide cuantas lecturas completa el adaptador en unos segundos (solo lee).
    func benchmark() async -> (reads: Int, secs: Double) {
        busy = true
        defer { busy = false }
        var w = 0
        while inCycle && w < 30 {
            try? await Task.sleep(nanoseconds: 100_000_000)
            w += 1
        }
        let list = shown.isEmpty ? allPids.filter { supported.contains($0.id) } : shown
        return await client.benchmark(list, seconds: 5)
    }

    func readExtended() async {
        busy = !isDemo
        defer { busy = false }
        try? await Task.sleep(nanoseconds: 400_000_000)
        extValues = isDemo ? demo.ext() : await client.extended()
    }
}
