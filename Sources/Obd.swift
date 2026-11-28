import Foundation

struct ObdError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

struct Pid: Identifiable {
    let id: String
    let name: String
    let unit: String
    let cmd: String
    let decimals: Int
    let f: ([Int]) -> Double
    /// Si es falso, el indicador no depende del mapa de PIDs del coche: se pide igual y muestra NO DATA si no responde.
    let gated: Bool
    /// Bytes de datos de respuestas largas (varias tramas). 0 = respuesta corta de siempre.
    let len: Int
    let fallbacks: [Pid]
    init(_ id: String, _ name: String, _ unit: String, _ cmd: String, decimals: Int = 0, gated: Bool = true, len: Int = 0, fallbacks: [Pid] = [], _ f: @escaping ([Int]) -> Double) {
        self.id = id; self.name = name; self.unit = unit; self.cmd = cmd; self.decimals = decimals
        self.gated = gated; self.len = len; self.fallbacks = fallbacks; self.f = f
    }
    var pidHex: String { String(cmd.dropFirst(2)) }
}

private func w(_ b: [Int]) -> Double { Double(b[0] * 256 + b[1]) }

let allPids: [Pid] = [
    Pid("rpm", "RPM", "rpm", "010C") { w($0) / 4 },
    Pid("vel", "Velocidad", "km/h", "010D") { Double($0[0]) },
    Pid("ref", "Refrigerante", "°C", "0105") { Double($0[0]) - 40 },
    Pid("car", "Carga motor", "%", "0104") { Double($0[0]) * 100 / 255 },
    Pid("adm", "Admisión", "°C", "010F") { Double($0[0]) - 40 },
    Pid("tur", "Turbo", "kPa", "010B") { Double($0[0]) },
    Pid("maf", "Caudal de aire", "g/s", "0110", decimals: 1) { w($0) / 100 },
    Pid("ace", "Acelerador", "%", "0111") { Double($0[0]) * 100 / 255 },
    Pid("rai", "Presión raíl", "bar", "0123") { w($0) * 10 / 100 },
    Pid("vol", "Voltaje", "V", "0142", decimals: 1) { w($0) / 1000 },
    // Nuevos en 2.8 (desactivados por defecto)
    Pid("amb", "Temp. exterior", "°C", "0146") { Double($0[0]) - 40 },
    Pid("bar", "Presión barométrica", "kPa", "0133") { Double($0[0]) },
    Pid("ped", "Pedal acelerador", "%", "0149") { Double($0[0]) * 100 / 255 },
    Pid("run", "Tiempo en marcha", "min", "011F", decimals: 1) { w($0) / 60 },
    // Diésel (fórmulas SAE J1979 sin verificar en coche)
    Pid("dra", "Raíl diésel", "bar", "0123", gated: false,
        fallbacks: [Pid("dra2", "", "bar", "016D", len: 5) { Double($0[3] * 256 + $0[4]) * 10 / 100 },
                    Pid("dra3", "", "bar", "0159") { w($0) * 10 / 100 }]) { w($0) * 10 / 100 },
    Pid("dbo", "Sobrealimentación", "kPa", "0170", decimals: 1, gated: false, len: 5) { Double($0[3] * 256 + $0[4]) / 32 },
    Pid("de1", "Escape 1", "°C", "0178", decimals: 1, gated: false, len: 7) { Double($0[1] * 256 + $0[2]) / 10 - 40 },
    Pid("de2", "Escape 2", "°C", "0178", decimals: 1, gated: false, len: 7) { Double($0[3] * 256 + $0[4]) / 10 - 40 },
    Pid("de3", "Escape 3", "°C", "0178", decimals: 1, gated: false, len: 7) { Double($0[5] * 256 + $0[6]) / 10 - 40 },
    Pid("ddp", "DPF presión dif.", "kPa", "017A", decimals: 2, gated: false, len: 3) {
        let v = $0[1] * 256 + $0[2]
        return Double(v >= 32768 ? v - 65536 : v) / 100
    },
    Pid("egc", "EGR ordenada", "%", "012C", gated: false,
        fallbacks: [Pid("egc2", "", "%", "0169", len: 3) { Double($0[1]) * 100 / 255 }]) { Double($0[0]) * 100 / 255 },
    Pid("ega", "EGR real", "%", "0169", gated: false, len: 3) { Double($0[2]) * 100 / 255 },
    Pid("la1", "Lambda B1S1", "λ", "0124", decimals: 2, gated: false) { w($0) * 2 / 65536 },
    Pid("la2", "Lambda B1S2", "λ", "0125", decimals: 2, gated: false) { w($0) * 2 / 65536 },
]

/// Indicadores activados de serie (los de antes de 2.8).
let defaultEnabledIds: Set<String> = ["rpm", "vel", "ref", "car", "adm", "tur", "maf", "ace", "rai", "vol"]

func pidById(_ id: String) -> Pid { allPids.first { $0.id == id } ?? allPids[0] }

struct Probe {
    let did: String
    let name: String
    let unit: String
    let div: Double
}

let probes: [Probe] = [
    Probe(did: "4205", name: "Presión de turbo (DME)", unit: "kPa", div: 128),
    Probe(did: "4AB0", name: "Presión de turbo objetivo", unit: "kPa", div: 256),
    Probe(did: "4408", name: "Temperatura de aceite", unit: "°C", div: 10),
    Probe(did: "56D7", name: "Presión raíl (DME)", unit: "bar", div: 50),
]

private let hexChars = Set("0123456789ABCDEF")

private func hex2(_ v: Int) -> String {
    let s = String(v, radix: 16, uppercase: true)
    return s.count < 2 ? "0" + s : s
}

private func lines(_ raw: String) -> [String] {
    raw.components(separatedBy: CharacterSet(charactersIn: "\r\n")).filter { !$0.isEmpty }
}

/// Nombres estándar OBD-II (modo 01) de códigos que la app no muestra como indicador.
let stdPidNames: [String: String] = [
    "0100": "PIDs soportados 01-20",
    "0101": "Estado del monitor (testigo MIL y nº de fallos)",
    "0102": "Fallo que provocó el congelado de datos",
    "0103": "Estado del sistema de combustible",
    "0106": "Ajuste de combustible a corto plazo, banco 1",
    "0107": "Ajuste de combustible a largo plazo, banco 1",
    "0108": "Ajuste de combustible a corto plazo, banco 2",
    "0109": "Ajuste de combustible a largo plazo, banco 2",
    "010A": "Presión de combustible",
    "010E": "Avance del encendido",
    "0112": "Aire secundario",
    "0113": "Sensores de oxígeno presentes",
    "011C": "Norma OBD del vehículo",
    "011F": "Tiempo desde el arranque",
    "0120": "PIDs soportados 21-40",
    "0121": "Distancia recorrida con el testigo MIL encendido",
    "0122": "Presión del raíl relativa al colector",
    "0123": "Presión del raíl (diésel)",
    "012C": "EGR ordenada",
    "012D": "Error de EGR",
    "012E": "Purga del depósito de vapores",
    "012F": "Nivel de combustible",
    "0130": "Arranques desde el borrado de fallos",
    "0131": "Distancia desde el borrado de fallos",
    "0132": "Presión de vapor del depósito",
    "0133": "Presión barométrica",
    "013C": "Temperatura del catalizador B1S1",
    "013D": "Temperatura del catalizador B2S1",
    "013E": "Temperatura del catalizador B1S2",
    "013F": "Temperatura del catalizador B2S2",
    "0140": "PIDs soportados 41-60",
    "0141": "Estado del monitor en este ciclo",
    "0143": "Carga absoluta del motor",
    "0144": "Relación aire/combustible ordenada",
    "0145": "Posición relativa del acelerador",
    "0146": "Temperatura ambiente",
    "0147": "Posición del acelerador B",
    "0149": "Posición del pedal D",
    "014A": "Posición del pedal E",
    "014C": "Mando del acelerador",
    "014D": "Tiempo con el testigo MIL encendido",
    "014E": "Tiempo desde el borrado de fallos",
    "0151": "Tipo de combustible",
    "015C": "Temperatura del aceite",
    "015D": "Avance de la inyección",
    "015E": "Consumo de combustible",
    "0159": "Presión absoluta del raíl",
    "0160": "PIDs soportados 61-80",
    "0161": "Par motor pedido por el conductor",
    "0162": "Par motor real",
    "0163": "Par de referencia del motor",
    "0164": "Datos del par motor",
    "0169": "Control de EGR (diésel)",
    "016D": "Control de presión del raíl",
    "016E": "Control de presión de inyección",
    "0170": "Control de presión de sobrealimentación",
    "0174": "Sensor de posición del turbo",
    "0178": "Temperatura de escape banco 1",
    "017A": "Filtro de partículas DPF banco 1",
    "017B": "Filtro de partículas DPF banco 2",
    "017C": "Temperatura del DPF banco 1",
    "0183": "Sensor de NOx",
    "0124": "Lambda B1S1 (banda ancha)",
    "0125": "Lambda B1S2 (banda ancha)",
    "0180": "PIDs soportados 81-A0",
    "01A0": "PIDs soportados A1-C0",
    "01C0": "PIDs soportados C1-E0",
]

/// Nombre del coche por el código de tipo BMW (posiciones 4-7 del VIN). Solo se nombran códigos comprobados.
let bmwTypeNames: [String: String] = [
    "VU31": "Serie 3",   // E91, VIN de Diego
    "1S51": "Serie 1",   // F20, VIN de la novia de Diego
]

func carNameFor(vin: String) -> String {
    guard vin.count == 17 else { return "" }
    if vin.hasPrefix("WB") {
        let t = String(vin.dropFirst(3).prefix(4))
        return bmwTypeNames[t] ?? "BMW (tipo \(t))"
    }
    return "Coche (VIN …\(vin.suffix(6)))"
}

struct AdapterInfo {
    var version = "sin respuesta"
    var description = "sin respuesta"
    var protocolName = "sin respuesta"
    var voltage = "sin respuesta"
    var pids: [String] = []
}

/// Cliente ELM327. Todo corre en el hilo principal; los comandos se encadenan en orden.
@MainActor
final class ObdClient {
    let ble: Ble
    var can = false
    private var last: Task<String, Error>?

    init(ble: Ble) { self.ble = ble }

    func send(_ cmd: String, timeout: Int = 2000) async throws -> String {
        let prev = last
        let t = Task { () -> String in
            _ = try? await prev?.value
            return try await withCheckedThrowingContinuation { (c: CheckedContinuation<String, Error>) in
                self.ble.send(cmd, timeout: timeout) { r in c.resume(with: r) }
            }
        }
        last = t
        return try await t.value
    }

    func initAdapter() async throws {
        _ = try await send("ATZ", timeout: 3000)
        for c in ["ATE0", "ATL0", "ATS0", "ATH0", "ATSP0"] { _ = try await send(c) }
    }

    func bytes(_ raw: String, _ prefix: String) -> [Int]? {
        for l in lines(raw) {
            if l.contains("SEARCH") { continue }
            let h = String(l.uppercased().filter { hexChars.contains($0) })
            if let r = h.range(of: prefix) {
                let d = Array(h[r.upperBound...])
                var out: [Int] = []
                var k = 0
                while k + 1 < d.count {
                    if let v = Int(String(d[k...k + 1]), radix: 16) { out.append(v) }
                    k += 2
                }
                return out
            }
        }
        return nil
    }

    /// Une las tramas de una respuesta larga ("0: ...", "1: ...") y devuelve los datos tras el prefijo.
    func payload(_ raw: String, _ prefix: String, len: Int) -> [Int]? {
        var joined = ""
        for l0 in lines(raw) {
            let l = l0.trimmingCharacters(in: .whitespaces).uppercased()
            if l.isEmpty || l.contains("SEARCH") || l.contains("NO DATA") || l.contains("STOPPED") || l.contains("?") || l.contains("ERROR") { continue }
            var t = l
            if t.count >= 2, t[t.index(t.startIndex, offsetBy: 1)] == ":" { t.removeFirst(2) }
            else if !t.contains(" ") && t.count <= 3 { continue }
            joined += t.filter { hexChars.contains($0) }
        }
        guard let r = joined.range(of: prefix) else { return nil }
        let d = Array(joined[r.upperBound...])
        var out: [Int] = []
        var k = 0
        while k + 1 < d.count {
            if let v = Int(String(d[k...k + 1]), radix: 16) { out.append(v) }
            k += 2
        }
        if len > 0 && out.count > len { out = Array(out[0..<len]) }
        return out
    }

    private var rawCache: [String: (Date, String)] = [:]

    func supported() async -> Set<String> {
        var s = Set<String>()
        for base in [0x00, 0x20, 0x40, 0x60, 0x80, 0xA0, 0xC0] {
            let cmd = "01" + hex2(base)
            guard let r = try? await send(cmd, timeout: 8000) else { break }
            guard let b = bytes(r, "41" + hex2(base)), b.count >= 4 else { break }
            for i in 0..<32 {
                if (b[i / 8] >> (7 - i % 8)) & 1 == 1 { s.insert("01" + hex2(base + i + 1)) }
            }
            if !s.contains("01" + hex2(base + 0x20)) { break }
        }
        if let p = try? await send("ATDPN") {
            var d = String(p.filter { hexChars.contains($0) })
            if d.hasPrefix("A") { d.removeFirst() }
            if let f = d.first, let v = Int(String(f), radix: 16) { can = v >= 6 }
        }
        return s
    }

    /// Solo lectura: pregunta al adaptador quien es y que protocolo usa.
    func adapterInfo() async -> AdapterInfo {
        func clean(_ r: String) -> String {
            let t = lines(r).filter { !$0.contains("SEARCHING") }
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .joined(separator: " ")
            return t.isEmpty ? "sin respuesta" : (t == "?" ? "no lo entiende (?)" : t)
        }
        var i = AdapterInfo()
        if let r = try? await send("ATI") { i.version = clean(r) }
        if let r = try? await send("AT@1") { i.description = clean(r) }
        if let r = try? await send("ATDP") { i.protocolName = clean(r) }
        if let r = try? await send("ATRV") { i.voltage = clean(r) }
        i.pids = Array(await supported()).sorted()
        return i
    }

    func benchmark(_ pids: [Pid], seconds: Double) async -> (reads: Int, secs: Double) {
        guard !pids.isEmpty else { return (0, 0) }
        let t0 = Date()
        var n = 0
        while Date().timeIntervalSince(t0) < seconds {
            for p in pids {
                if (try? await read(p)) != nil { n += 1 }
            }
        }
        return (n, Date().timeIntervalSince(t0))
    }

    func read(_ p: Pid) async throws -> Double? {
        if let v = try await readOne(p) { return v }
        for fb in p.fallbacks {
            if let v = try await readOne(fb) { return v }
        }
        return nil
    }

    /// Pide varios PIDs sin interpretar y devuelve la respuesta tal cual (solo lectura).
    func probe(_ cmds: [String]) async -> [(cmd: String, raw: String)] {
        var out: [(cmd: String, raw: String)] = []
        for c in cmds {
            let r = (try? await send(c, timeout: 3000)) ?? ""
            let t = lines(r).filter { !$0.contains("SEARCHING") }
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .joined(separator: " | ")
            out.append((c, t.isEmpty || t.contains("NO DATA") || t.contains("?") ? "NO DATA" : t))
        }
        return out
    }

    private func readOne(_ p: Pid) async throws -> Double? {
        let r: String
        if p.len > 0, let c = rawCache[p.cmd], Date().timeIntervalSince(c.0) < 0.3 {
            r = c.1
        } else {
            r = try await send(p.cmd)
            if p.len > 0 { rawCache[p.cmd] = (Date(), r) }
        }
        let b: [Int]? = p.len > 0 ? payload(r, "41" + p.pidHex, len: p.len) : bytes(r, "41" + p.pidHex)
        if let b = b, !b.isEmpty {
            if p.len > 0 && b.count < p.len { return nil }
            return p.f(b + [0, 0, 0, 0])
        }
        if p.id == "vol" {
            let v = try await send("ATRV")
            if let rg = v.range(of: "[0-9]+\\.?[0-9]*", options: .regularExpression) { return Double(v[rg]) }
        }
        return nil
    }

    /// VIN (modo 09 PID 02). Solo lectura. Vacío si el coche no lo da.
    func readVin() async -> String {
        guard let r = try? await send("0902", timeout: 4000),
              let b = payload(r, "4902", len: 0), b.count > 1 else { return "" }
        let chars = b.dropFirst().prefix(17).filter { $0 >= 48 && $0 <= 90 }.map { Character(UnicodeScalar(UInt8($0))) }
        return chars.count == 17 ? String(chars) : ""
    }

    func readDtc() async throws -> [String] {
        parseDtc(try await send("03", timeout: 6000), can: can)
    }

    func clearDtc() async throws {
        _ = try await send("04", timeout: 6000)
    }

    /// Experimental: consultas UDS BMW a la centralita (cabecera 6F1).
    func extended() async -> [String: String] {
        var out: [String: String] = [:]
        do {
            _ = try await send("ATSH6F1")
            _ = try await send("ATCRA612")
            for p in probes {
                let r = try await send("22" + p.did, timeout: 2500)
                if let b = bytes(r, "62" + p.did), b.count >= 2 {
                    out[p.did] = String(format: "%.1f", Double(b[0] * 256 + b[1]) / p.div)
                } else {
                    out[p.did] = ""
                }
            }
        } catch {}
        for c in ["ATAR", "ATD", "ATE0", "ATL0", "ATS0", "ATH0", "ATSP0"] { _ = try? await send(c) }
        return out
    }
}

func parseDtc(_ raw: String, can: Bool) -> [String] {
    var codes: [String] = []
    var cat = ""
    for l0 in lines(raw) {
        let l = l0.trimmingCharacters(in: .whitespaces)
        if l.isEmpty || l.contains("NO DATA") || l.contains("SEARCH") || l.contains("?") { continue }
        let noPrefix = l.replacingOccurrences(of: "^[0-9A-F]:", with: "", options: .regularExpression)
        var h = String(noPrefix.uppercased().filter { hexChars.contains($0) })
        if !l.contains(" ") && h.count <= 3 && !l.contains(":") { continue }
        if h.hasPrefix("43") {
            h.removeFirst(2)
            if can && h.count >= 2 { h.removeFirst(2) }
        }
        cat += h
    }
    let s = Array(cat)
    var i = 0
    while i + 3 < s.count {
        if let v = Int(String(s[i...i + 3]), radix: 16), v != 0 {
            let t = ["P", "C", "B", "U"]
            var tail = String(v & 0xFFF, radix: 16, uppercase: true)
            while tail.count < 3 { tail = "0" + tail }
            let code = t[(v >> 14) & 3] + String((v >> 12) & 3) + tail
            if !codes.contains(code) { codes.append(code) }
        }
        i += 4
    }
    return codes
}

final class Demo {
    let t0 = Date()
    func value(_ id: String) -> Double {
        let t = Date().timeIntervalSince(t0)
        let w = (sin(t / 4) + 1) / 2
        let w2 = (sin(t / 2.3 + 1) + 1) / 2
        let n = Double.random(in: -0.5...0.5)
        switch id {
        case "rpm": return (800 + 2200 * w + 40 * n).rounded()
        case "vel": return (20 + 90 * w).rounded()
        case "ref": return 82 + 8 * w2
        case "car": return 20 + 60 * w2
        case "adm": return 28 + 10 * w
        case "tur": return 100 + 120 * w2 * w
        case "maf": return 5 + 40 * w2 + n
        case "ace": return 10 + 70 * w2
        case "rai": return 300 + 900 * w
        case "vol": return 13.8 + 0.4 * n
        case "amb": return 14 + 0.3 * n
        case "bar": return 101
        case "ped": return 8 + 60 * w2
        case "run": return 12 + t / 60
        case "dra": return 3000 + 12000 * w
        case "dbo": return 100 + 90 * w2 * w
        case "de1": return 110 + 40 * w
        case "de2": return 100 + 30 * w
        case "de3": return 70 + 20 * w
        case "ddp": return 0.2 + 0.3 * w2
        case "egc": return 10 + 25 * w2
        case "ega": return 9 + 24 * w2
        case "la1": return 1.4 + 0.5 * w
        case "la2": return 1.6 + 0.3 * w2
        default: return 0
        }
    }
    func ext() -> [String: String] {
        let sec = Double(Calendar.current.component(.second, from: Date()))
        return ["4205": String(format: "%.1f", 100 + 100 * (sin(sec / 9) + 1) / 2), "4AB0": "180.0", "4408": "96.4", "56D7": "420.0"]
    }
    func dtcs() -> [String] { ["P0087", "P0299", "P0420", "P1234", "P2002"] }
}
