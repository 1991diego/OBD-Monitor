import SwiftUI

@main
struct LectorOBDApp: App {
    @StateObject private var ctrl = Ctrl()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(ctrl)
                .preferredColorScheme(ctrl.scheme)
                .modifier(AccessibilityStyle(fontSize: ctrl.fontSize, reduceMotion: ctrl.reduceMotion))
                .task { await ctrl.load() }
                .onChange(of: phase) { p in ctrl.foreground = (p == .active) }
        }
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            DataView().tabItem { Label("Datos", systemImage: "speedometer") }
            FaultsView().tabItem { Label("Fallos", systemImage: "exclamationmark.triangle") }
            TripsView().tabItem { Label("Trayectos", systemImage: "map") }
            SettingsView().tabItem { Label("Ajustes", systemImage: "gearshape") }
        }
    }
}

/// Aplica los ajustes de Accesibilidad a toda la app.
struct AccessibilityStyle: ViewModifier {
    let fontSize: Int
    let reduceMotion: Bool
    @Environment(\.dynamicTypeSize) private var system

    private var size: DynamicTypeSize {
        let all = DynamicTypeSize.allCases
        guard let i = all.firstIndex(of: system) else { return system }
        let shift = [-2, 0, 2][min(max(fontSize, 0), 2)]
        return all[min(max(i + shift, 0), all.count - 1)]
    }

    func body(content: Content) -> some View {
        content
            .dynamicTypeSize(size)
            .transaction { t in
                if reduceMotion { t.animation = nil }
            }
    }
}
