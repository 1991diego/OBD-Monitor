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
    default: return 0...100
    }
}

func gaugeFraction(_ id: String, _ v: Double?) -> Double {
    guard let v = v else { return 0 }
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

/// Icono de turbo (carcasa de caracol con salida), dibujado a mano porque SF Symbols no tiene.
struct TurboShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let s = min(r.width, r.height)
        let ox = r.midX - s / 2, oy = r.midY - s / 2
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }
        // carcasa
        p.addEllipse(in: CGRect(x: ox + 0.10 * s, y: oy + 0.28 * s, width: 0.62 * s, height: 0.62 * s))
        // eje
        p.addEllipse(in: CGRect(x: ox + 0.33 * s, y: oy + 0.51 * s, width: 0.16 * s, height: 0.16 * s))
        // salida de aire
        p.move(to: pt(0.41, 0.28))
        p.addLine(to: pt(0.41, 0.14))
        p.addLine(to: pt(0.90, 0.14))
        p.addLine(to: pt(0.90, 0.30))
        p.addLine(to: pt(0.689, 0.455))
        // aspas
        for a in [90.0, 210.0, 330.0] {
            let rad = a * .pi / 180
            p.move(to: pt(0.41 + 0.08 * CGFloat(cos(rad)), 0.59 - 0.08 * CGFloat(sin(rad))))
            p.addLine(to: pt(0.41 + 0.22 * CGFloat(cos(rad)), 0.59 - 0.22 * CGFloat(sin(rad))))
        }
        return p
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
            case "tur":
                TurboShape()
                    .stroke(Color.blue, style: StrokeStyle(lineWidth: size * 0.07, lineCap: .round, lineJoin: .round))
                    .frame(width: size, height: size)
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
    let pid: Pid
    @ScaledMetric(relativeTo: .title) private var big: CGFloat = 30
    init(pid: Pid) { self.pid = pid }

    var body: some View {
        SquareCard {
            VStack(spacing: 4) {
                ZStack {
                    Ring(fraction: gaugeFraction(pid.id, ctrl.values[pid.id]))
                    VStack(spacing: 0) {
                        Text(ctrl.show(pid, ctrl.values[pid.id]))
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
    let pid: Pid
    @ScaledMetric(relativeTo: .title) private var big: CGFloat = 32
    init(pid: Pid) { self.pid = pid }

    var body: some View {
        SquareCard {
            VStack(spacing: 6) {
                Spacer(minLength: 0)
                PidIcon(id: pid.id, size: 46)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(ctrl.show(pid, ctrl.values[pid.id]))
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
