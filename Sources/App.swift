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
            SettingsView().tabItem { Label("Ajustes", systemImage: "slider.horizontal.3") }
        }
    }
}
