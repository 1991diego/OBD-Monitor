import CoreBluetooth
import Foundation

/// BLE con CoreBluetooth hacia adaptadores ELM327. Se usa solo desde el hilo principal
/// (la cola del CBCentralManager es la principal).
final class Ble: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    private var central: CBCentralManager!
    private var found: [String: CBPeripheral] = [:]
    private var foundNames: [String: String] = [:]
    private var peripheral: CBPeripheral?
    private var notifyChar: CBCharacteristic?
    private var writeChar: CBCharacteristic?
    private var buffer = [UInt8]()

    private var connectDone: ((Result<Void, Error>) -> Void)?
    private var connectTimer: DispatchWorkItem?
    private var pendingServices = 0
    private var pendingNotify: CBCharacteristic?

    private var sendDone: ((Result<String, Error>) -> Void)?
    private var sendTimer: DispatchWorkItem?

    private let known: [(String, String, String)] = [
        ("FFF0", "FFF1", "FFF2"),
        ("FFE0", "FFE1", "FFE1"),
        ("18F0", "2AF0", "2AF1"),
        ("E7810A71-73AE-499D-8C15-FAA9AEF0C3F2", "BEF8D6C9-9C21-4C9E-B632-BD58C1009F9F", "BEF8D6C9-9C21-4C9E-B632-BD58C1009F9F"),
        ("6E400001-B5A3-F393-8E12-0000B0F1AA01", "6E400003-B5A3-F393-8E12-0000B0F1AA01", "6E400002-B5A3-F393-8E12-0000B0F1AA01"),
    ]
    private let skipServices: Set<String> = ["1800", "1801", "180A", "180F"]

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: nil)
    }

    var isOn: Bool { central.state == .poweredOn }

    func centralManagerDidUpdateState(_ c: CBCentralManager) {}

    // MARK: Escaneo
    func scan(secs: Int, completion: @escaping (Result<[(name: String, address: String)], Error>) -> Void) {
        guard isOn else {
            completion(.failure(ObdError(message: "Bluetooth apagado o sin permiso")))
            return
        }
        found.removeAll()
        foundNames.removeAll()
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(secs)) { [weak self] in
            guard let self = self else { return }
            self.central.stopScan()
            let list = self.found.keys.map { (name: self.foundNames[$0] ?? "", address: $0) }
            completion(.success(list))
        }
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let id = p.identifier.uuidString
        let name = p.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? ""
        found[id] = p
        if !name.isEmpty || foundNames[id] == nil { foundNames[id] = name }
    }

    // MARK: Conexión
    private func fail(_ msg: String) {
        connectTimer?.cancel(); connectTimer = nil
        let r = connectDone; connectDone = nil
        if let p = peripheral { central.cancelPeripheralConnection(p) }
        peripheral = nil; notifyChar = nil; writeChar = nil
        r?(.failure(ObdError(message: msg)))
    }

    func connect(_ addr: String, completion: @escaping (Result<Void, Error>) -> Void) {
        close()
        guard isOn else { completion(.failure(ObdError(message: "Bluetooth apagado o sin permiso"))); return }
        var p = found[addr]
        if p == nil, let uuid = UUID(uuidString: addr) { p = central.retrievePeripherals(withIdentifiers: [uuid]).first }
        guard let dev = p else { completion(.failure(ObdError(message: "Dispositivo no encontrado: busca de nuevo"))); return }
        peripheral = dev
        dev.delegate = self
        connectDone = completion
        buffer.removeAll()
        let t = DispatchWorkItem { [weak self] in self?.fail("no conecta por BLE (tiempo agotado)") }
        connectTimer = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: t)
        central.connect(dev, options: nil)
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        p.discoverServices(nil)
    }

    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        fail("no conecta por BLE")
    }

    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        if connectDone != nil { fail("BLE desconectado") }
        if sendDone != nil { finishSend(.failure(ObdError(message: "conexión cerrada"))) }
        if p == peripheral { peripheral = nil; notifyChar = nil; writeChar = nil }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil, let services = p.services, !services.isEmpty else { fail("BLE: sin servicios"); return }
        pendingServices = services.count
        for s in services { p.discoverCharacteristics(nil, for: s) }
    }

    private func short(_ u: CBUUID) -> String { u.uuidString.uppercased() }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        pendingServices -= 1
        if pendingServices > 0 { return }
        guard connectDone != nil, let services = p.services else { return }
        var notif: CBCharacteristic?
        var write: CBCharacteristic?
        for (sv, nc, wc) in known {
            guard let svc = services.first(where: { short($0.uuid) == sv }) else { continue }
            let n = svc.characteristics?.first { short($0.uuid) == nc }
            let wr = svc.characteristics?.first { short($0.uuid) == wc }
            if let n = n, let wr = wr { notif = n; write = wr; break }
        }
        if notif == nil || write == nil {
            for svc in services {
                if skipServices.contains(short(svc.uuid)) { continue }
                let n = svc.characteristics?.first { $0.properties.contains(.notify) || $0.properties.contains(.indicate) }
                let wr = svc.characteristics?.first { $0.properties.contains(.write) || $0.properties.contains(.writeWithoutResponse) }
                if let n = n, let wr = wr { notif = n; write = wr; break }
            }
        }
        guard let n = notif, let wr = write else { fail("BLE: no encuentro el canal serie del adaptador"); return }
        notifyChar = n
        writeChar = wr
        pendingNotify = n
        p.setNotifyValue(true, for: n)
    }

    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard characteristic == pendingNotify, let r = connectDone else { return }
        pendingNotify = nil
        if let e = error { fail("BLE: no activa notificaciones (\(e.localizedDescription))"); return }
        connectTimer?.cancel(); connectTimer = nil
        connectDone = nil
        r(.success(()))
    }

    // MARK: Datos
    func peripheral(_ p: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard characteristic == notifyChar, let d = characteristic.value else { return }
        buffer.append(contentsOf: [UInt8](d))
        if let i = buffer.firstIndex(of: 0x3E), sendDone != nil {  // '>'
            let text = String(decoding: buffer[0..<i], as: UTF8.self)
            buffer.removeAll()
            finishSend(.success(text))
        }
    }

    private func finishSend(_ r: Result<String, Error>) {
        sendTimer?.cancel(); sendTimer = nil
        let done = sendDone
        sendDone = nil
        done?(r)
    }

    func send(_ cmd: String, timeout: Int, completion: @escaping (Result<String, Error>) -> Void) {
        guard let p = peripheral, let wc = writeChar, p.state == .connected else {
            completion(.failure(ObdError(message: "sin conexión")))
            return
        }
        buffer.removeAll()
        sendDone = completion
        let data = Array((cmd + "\r").utf8)
        let type: CBCharacteristicWriteType = wc.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        let chunk = max(20, min(p.maximumWriteValueLength(for: type), 180))
        var i = 0
        while i < data.count {
            let end = min(i + chunk, data.count)
            p.writeValue(Data(data[i..<end]), for: wc, type: type)
            i = end
        }
        let t = DispatchWorkItem { [weak self] in
            guard let self = self, self.sendDone != nil else { return }
            // Como en Android: al agotarse el tiempo se devuelve lo recibido hasta ahora.
            let text = String(decoding: self.buffer, as: UTF8.self)
            self.buffer.removeAll()
            self.finishSend(.success(text))
        }
        sendTimer = t
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(timeout), execute: t)
    }

    func close() {
        sendTimer?.cancel(); sendTimer = nil
        connectTimer?.cancel(); connectTimer = nil
        let sd = sendDone
        let cd = connectDone
        sendDone = nil
        connectDone = nil
        if let p = peripheral { central.cancelPeripheralConnection(p) }
        peripheral = nil; notifyChar = nil; writeChar = nil
        buffer.removeAll()
        sd?(.failure(ObdError(message: "conexión cerrada")))
        cd?(.failure(ObdError(message: "conexión cerrada")))
    }
}
