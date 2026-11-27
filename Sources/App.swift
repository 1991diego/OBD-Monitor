import SwiftUI

@main
struct OBDMonitorApp: App {
    @StateObject private var ctrl = Ctrl()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(ctrl)
                .environmentObject(ctrl.live)
                .preferredColorScheme(ctrl.scheme)
                .modifier(AccessibilityStyle(fontSize: ctrl.fontSize))
                .task { await ctrl.load() }
                .onChange(of: phase) { p in ctrl.foreground = (p == .active) }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var ctrl: Ctrl
    @State private var tab = 0

    var body: some View {
        TabView(selection: $tab) {
            DataView().tabItem { Label("Datos", systemImage: "speedometer") }.tag(0)
            FaultsView().tabItem { Label("Fallos", systemImage: "exclamationmark.triangle") }.tag(1)
            TripsView().tabItem { Label("Trayectos", systemImage: "map") }.tag(2)
            SettingsView().tabItem { Label("Ajustes", systemImage: "gearshape") }.tag(3)
        }
        .onChange(of: tab) { t in ctrl.onDataTab = (t == 0) }
    }
}

/// Aplica los ajustes de Accesibilidad a toda la app.
struct AccessibilityStyle: ViewModifier {
    let fontSize: Int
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
    }
}
