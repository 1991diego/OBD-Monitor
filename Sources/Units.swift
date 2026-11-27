import Foundation

/// Conversion de unidades segun Ajustes > Unidades.
/// Los valores se guardan siempre en unidades base (km/h, °C, g/s, kPa o bar segun el indicador).
struct Units {
    var imperial: Bool
    var pressure: Int   // 0 bar, 1 psi, 2 kPa

    func convert(_ v: Double, unit: String, decimals: Int) -> (value: Double, unit: String, decimals: Int) {
        switch unit {
        case "km/h":
            return imperial ? (v * 0.621371, "mph", 0) : (v, unit, decimals)
        case "°C":
            return imperial ? (v * 9 / 5 + 32, "°F", 0) : (v, unit, decimals)
        case "g/s":
            return imperial ? (v * 0.132277, "lb/min", 2) : (v, unit, decimals)
        case "kPa", "bar":
            let kpa = unit == "bar" ? v * 100 : v
            let fromBar = unit == "bar"
            switch pressure {
            case 1:
                return (kpa * 0.1450377, "psi", fromBar ? 0 : 1)
            case 2:
                return (kpa, "kPa", 0)
            default:
                return (kpa / 100, "bar", fromBar ? 0 : 2)
            }
        default:
            return (v, unit, decimals)
        }
    }
}
