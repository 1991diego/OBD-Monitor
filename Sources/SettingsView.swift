import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var ctrl: Ctrl

    var body: some View {
        NavigationStack {
            List {
                PageTitle("Ajustes")
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 0, trailing: 0))
                Section("Tema") {
                    Picker("Tema", selection: Binding(get: { ctrl.theme }, set: { ctrl.theme = $0; ctrl.save() })) {
                        Text("Sistema").tag(0)
                        Text("Claro").tag(1)
                        Text("Oscuro").tag(2)
                    }
                    .pickerStyle(.segmented)
                }
                .rowBG()
                if ctrl.theme == 2 {
                    Section {
                        Picker("Tema oscuro", selection: Binding(get: { ctrl.darkStyle }, set: { ctrl.darkStyle = $0; ctrl.save() })) {
                            Text("Tenue").tag(1)
                            Text("Oscuro").tag(0)
                        }
                        .pickerStyle(.segmented)
                    } header: {
                        Text("Tema oscuro")
                    }
                    .rowBG()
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
                .rowBG()
                Section {
                    Picker("Sistema", selection: Binding(get: { ctrl.imperial ? 1 : 0 }, set: { ctrl.imperial = ($0 == 1); ctrl.save() })) {
                        Text("Métrico").tag(0)
                        Text("Imperial").tag(1)
                    }
                    .pickerStyle(.segmented)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Presión")
                        Picker("Presión", selection: Binding(get: { ctrl.pressure }, set: { ctrl.pressure = $0; ctrl.save() })) {
                            Text("bar").tag(0)
                            Text("psi").tag(1)
                            Text("kPa").tag(2)
                        }
                        .pickerStyle(.segmented)
                    }
                } header: {
                    Text("Unidades")
                } footer: {
                    Text("Métrico: km/h, °C, g/s. Imperial: mph, °F, lb/min. La presión (turbo y raíl) se elige aparte.")
                }
                .rowBG()
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Transparencia del cristal")
                        Slider(value: $ctrl.glass, in: 0...1) { editing in
                            if !editing { ctrl.save() }
                        }
                        HStack {
                            Text("Muy claro").font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Text("Tintado").font(.caption).foregroundStyle(.secondary)
                        }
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
                .rowBG()
                Section {
                    Toggle("Pantalla siempre encendida", isOn: Binding(get: { ctrl.keepAwake }, set: { ctrl.keepAwake = $0; ctrl.applyIdle(); ctrl.save() }))
                } header: {
                    Text("Pantalla")
                } footer: {
                    Text("Mientras estás conectado al coche, la pantalla no se apaga. Gasta más batería.")
                }
                .rowBG()
                IconPickerSection()
                Section {
                    NavigationLink("Info del adaptador") { AdapterInfoView() }
                } footer: {
                    Text("Solo lee: pregunta al adaptador quién es y qué protocolo usa.")
                }
                .rowBG()
                Section {
                    Text("OBD Monitor 2.7.1 (Swift)").font(.caption).foregroundStyle(.secondary)
                }
                .rowBG()
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}

struct IndicatorsView: View {
    @EnvironmentObject private var ctrl: Ctrl

    var body: some View {
        List {
            Section {
                Picker("Estilo de indicador", selection: Binding(get: { ctrl.indicatorStyle }, set: { ctrl.indicatorStyle = $0; ctrl.save() })) {
                    Text("Iconos").tag(2)
                    Text("Esfera").tag(1)
                    Text("Números").tag(0)
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Estilo de indicador")
            } footer: {
                Text("Iconos: tarjetas cuadradas con el icono de cada dato. Esfera: tarjetas cuadradas con anillo. Números: tarjetas anchas, con acceso a la gráfica.")
            }
            .rowBG()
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
            .rowBG()
        }
        .environment(\.editMode, .constant(.active))
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle("Indicadores")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Selector del icono de la app (iconos alternativos de iOS).
struct IconPickerSection: View {
    @State private var current: String? = UIApplication.shared.alternateIconName
    @State private var err: String?

    private let options: [(name: String?, title: String, image: String)] = [
        (nil, "Llanta dorada", "IconoLlanta"),
        ("AppIconVelocimetro", "Velocímetro", "IconoVelocimetro"),
    ]

    private func pick(_ n: String?) {
        guard n != current, UIApplication.shared.supportsAlternateIcons else { return }
        err = nil
        UIApplication.shared.setAlternateIconName(n) { e in
            DispatchQueue.main.async {
                if let e = e { err = "No se pudo cambiar el icono: \(e.localizedDescription)" }
                else { current = n }
            }
        }
    }

    var body: some View {
        Section {
            ForEach(options, id: \.title) { o in
                Button { pick(o.name) } label: {
                    HStack(spacing: 14) {
                        Image(o.image)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 52, height: 52)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        Text(o.title).foregroundStyle(.primary)
                        Spacer()
                        if current == o.name { Image(systemName: "checkmark").foregroundStyle(.blue) }
                    }
                }
            }
            if let e = err { Text(e).font(.caption).foregroundStyle(.red) }
        } header: {
            Text("Icono de la app")
        } footer: {
            if UIApplication.shared.supportsAlternateIcons {
                Text("iOS enseña un aviso al cambiar el icono. Es normal.")
            } else {
                Text("Esta instalación no trae el icono alternativo, así que el cambio no está disponible. Avisa a quien mantiene la app.")
            }
        }
        .rowBG()
    }
}
