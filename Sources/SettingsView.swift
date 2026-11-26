import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var ctrl: Ctrl

    var body: some View {
        NavigationStack {
            List {
                Section("Tema") {
                    Picker("Tema", selection: Binding(get: { ctrl.theme }, set: { ctrl.theme = $0; ctrl.save() })) {
                        Text("Sistema").tag(0)
                        Text("Claro").tag(1)
                        Text("Oscuro").tag(2)
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    Picker("Frecuencia", selection: Binding(get: { ctrl.freq }, set: { ctrl.freq = $0; ctrl.save() })) {
                        Text("0,3 s").tag(0)
                        Text("0,8 s").tag(1)
                        Text("2 s").tag(2)
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Frecuencia de lectura")
                } footer: {
                    Text("Más rápido refresca más, pero algunos adaptadores baratos se saturan.")
                }
                Section {
                    VStack(spacing: 4) {
                        Slider(value: $ctrl.glass, in: 0...1) { editing in
                            if !editing { ctrl.save() }
                        }
                        HStack {
                            Text("Muy claro").font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Text("Tintado").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("Transparencia del cristal")
                }
                Section {
                    NavigationLink("Indicadores") { IndicatorsView() }
                }
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Toggle("Reducir movimiento", isOn: Binding(get: { ctrl.reduceMotion }, set: { ctrl.reduceMotion = $0; ctrl.save() }))
                        Text("Limita la cantidad de animaciones en la app").font(.caption).foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Tamaño de letra")
                        Picker("Tamaño de letra", selection: Binding(get: { ctrl.fontSize }, set: { ctrl.fontSize = $0; ctrl.save() })) {
                            Text("Más pequeño").tag(0)
                            Text("Por defecto").tag(1)
                            Text("Más grande").tag(2)
                        }
                        .pickerStyle(.segmented)
                    }
                } header: {
                    Text("Accesibilidad")
                }
                Section {
                    Text("OBD Monitor 2.1.0 (Swift)").font(.caption).foregroundStyle(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle("Ajustes")
        }
    }
}

struct IndicatorsView: View {
    @EnvironmentObject private var ctrl: Ctrl

    var body: some View {
        List {
            Section {
                ForEach(ctrl.order, id: \.self) { id in
                    Toggle(isOn: Binding(
                        get: { ctrl.enabled.contains(id) },
                        set: { on in
                            if on { ctrl.enabled.insert(id) } else { ctrl.enabled.remove(id) }
                            ctrl.save()
                        })) {
                        VStack(alignment: .leading) {
                            Text(pidById(id).name)
                            if !ctrl.isDemo && ctrl.conn == .on && !ctrl.supported.contains(id) {
                                Text("Tu coche no lo soporta").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .onMove { from, to in
                    ctrl.order.move(fromOffsets: from, toOffset: to)
                    ctrl.save()
                }
            } header: {
                Text("Marca y arrastra para ordenar")
            }
        }
        .environment(\.editMode, .constant(.active))
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle("Indicadores")
        .navigationBarTitleDisplayMode(.inline)
    }
}
