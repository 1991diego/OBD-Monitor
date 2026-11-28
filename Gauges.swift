import SwiftUI
import UIKit

/// Rango del anillo de cada indicador, en las unidades base del indicador.
func gaugeRange(_ id: String) -> ClosedRange<Double> {
    switch id {
    case "rpm": return 0...5000
    case "vel": return 0...240
    case "ref": return 40...120
    case "car": return 0...100
    case "adm": return 0...100
    case "tur": return 0...300     // kPa
    case "maf": return 0...60
    case "ace": return 0...100
    case "rai": return 0...2000    // bar
    case "vol": return 10...16
    case "amb": return -10...50
    case "bar": return 80...110
    case "ped": return 0...100
    case "run": return 0...120
    case "dra": return 0...2000
    case "dbo": return 0...300
    case "de1", "de2", "de3": return 0...800
    case "ddp": return 0...30
    case "egc", "ega": return 0...100
    case "la1", "la2": return 0...3
    default: return 0...100
    }
}

func gaugeFraction(_ id: String, _ v: Double?) -> Double {
    guard let v = v, !v.isNaN else { return 0 }
    let r = gaugeRange(id)
    return min(max((v - r.lowerBound) / (r.upperBound - r.lowerBound), 0), 1)
}

/// Anillo de 270 grados con el progreso.
struct Ring: View {
    let fraction: Double
    var line: CGFloat = 9
    init(fraction: Double, line: CGFloat = 9) { self.fraction = fraction; self.line = line }
    var body: some View {
        ZStack {
            Circle().trim(from: 0, to: 0.75)
                .stroke(Color.secondary.opacity(0.25), style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(135))
            Circle().trim(from: 0, to: 0.75 * max(fraction, 0.001))
                .stroke(Color.blue, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(135))
                .animation(.easeOut(duration: 0.3), value: fraction)
        }
        .padding(line / 2)
    }
}

/// Icono representativo de cada indicador.
struct PidIcon: View {
    let id: String
    var size: CGFloat = 40
    init(id: String, size: CGFloat = 40) { self.id = id; self.size = size }

    private func sym(_ names: [String]) -> String {
        names.first { UIImage(systemName: $0) != nil } ?? "circle.dashed"
    }

    var body: some View {
        Group {
            switch id {
            case "tur", "adm":
                PolyIcon(paths: id == "tur" ? turboPaths : manifoldPaths)
                    .stroke(Color.blue, style: StrokeStyle(lineWidth: max(2, size * 0.06), lineCap: .round, lineJoin: .round))
                    .frame(width: size, height: size)
            case "rai", "dra":
                PolyIcon(paths: railPaths)
                    .stroke(Color.blue, style: StrokeStyle(lineWidth: max(2, size * 0.06), lineCap: .round, lineJoin: .round))
                    .frame(width: size, height: size)
            case "vel":
                PolyIcon(paths: speedPaths)
                    .stroke(Color.blue, style: StrokeStyle(lineWidth: max(2, size * 0.05), lineCap: .round, lineJoin: .round))
                    .frame(width: size, height: size)
                    .overlay(
                        Text("KM/H")
                            .font(.system(size: size * 0.13, weight: .heavy))
                            .foregroundStyle(.blue)
                            .offset(y: size * 0.14)
                    )
            case "ref":
                // termometro con ondas (como el testigo del cuadro)
                VStack(spacing: -size * 0.12) {
                    Image(systemName: sym(["thermometer.medium", "thermometer"])).font(.system(size: size * 0.7))
                    Image(systemName: sym(["water.waves", "waveform"])).font(.system(size: size * 0.42))
                }
                .foregroundStyle(.blue)
                .frame(width: size, height: size)
            default:
                Image(systemName: sym(names(id))).font(.system(size: size * 0.8))
                    .foregroundStyle(.blue)
                    .frame(width: size, height: size)
            }
        }
    }

    private func names(_ id: String) -> [String] {
        switch id {
        case "rpm": return ["gauge.with.dots.needle.67percent", "gauge"]
        case "vel": return ["speedometer"]
        case "car": return ["engine.combustion", "gearshape.2"]
        case "adm": return ["thermometer.snowflake", "thermometer"]
        case "maf": return ["wind"]
        case "ace": return ["pedal.accelerator", "arrow.down.right.circle"]
        case "rai": return ["drop.fill", "drop"]
        case "vol": return ["minus.plus.batteryblock", "battery.100", "bolt.fill"]
        case "amb": return ["thermometer.sun", "thermometer"]
        case "bar": return ["barometer", "gauge"]
        case "ped": return ["pedal.accelerator", "arrow.down.right.circle"]
        case "run": return ["timer", "clock"]
        case "dbo": return ["wind", "gauge"]
        case "de1", "de2", "de3": return ["flame", "thermometer.high"]
        case "ddp": return ["line.3.horizontal.decrease.circle", "gauge"]
        case "egc", "ega": return ["arrow.triangle.2.circlepath", "arrow.2.circlepath"]
        case "la1", "la2": return ["lines.measurement.horizontal", "waveform.path.ecg"]
        default: return ["circle.dashed"]
        }
    }
}

/// Tarjeta cuadrada de cristal.
struct SquareCard<Content: View>: View {
    @EnvironmentObject private var ctrl: Ctrl
    private let content: Content
    init(@ViewBuilder _ content: () -> Content) { self.content = content() }
    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay(content.padding(12))
            .glassBackground(ctrl.glass)
    }
}

/// Estilo Esfera: anillo con el valor en el centro, nombre debajo.
struct RingTile: View {
    @EnvironmentObject private var ctrl: Ctrl
    @EnvironmentObject private var live: LiveData
    let pid: Pid
    @ScaledMetric(relativeTo: .title) private var big: CGFloat = 30
    init(pid: Pid) { self.pid = pid }

    var body: some View {
        SquareCard {
            VStack(spacing: 4) {
                ZStack {
                    Ring(fraction: gaugeFraction(pid.id, live.values[pid.id]))
                    VStack(spacing: 0) {
                        Text(ctrl.show(pid, live.values[pid.id]))
                            .font(.system(size: big, weight: .bold)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.5)
                        Text(ctrl.unitLabel(pid)).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 14)
                }
                Text(pid.name).font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
    }
}

/// Estilo Icono: icono representativo y valor.
struct IconTile: View {
    @EnvironmentObject private var ctrl: Ctrl
    @EnvironmentObject private var live: LiveData
    let pid: Pid
    @ScaledMetric(relativeTo: .title) private var big: CGFloat = 32
    init(pid: Pid) { self.pid = pid }

    var body: some View {
        SquareCard {
            VStack(spacing: 6) {
                Spacer(minLength: 0)
                PidIcon(id: pid.id, size: 46)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(ctrl.show(pid, live.values[pid.id]))
                        .font(.system(size: big, weight: .bold)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.5)
                    Text(ctrl.unitLabel(pid)).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                }
                Text(pid.name).font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
        }
    }
}
