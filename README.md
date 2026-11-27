# OBD Monitor (iPhone, Swift/SwiftUI)

App nativa para iPhone: lector OBD-II por Bluetooth LE (BMW E91). SwiftUI + CoreBluetooth.
El proyecto Xcode se genera con XcodeGen (project.yml) en GitHub Actions; no hay .xcodeproj en el repo.

- Ejecutar el workflow "Build iOS Swift (unsigned IPA)" y descargar el artefacto OBDMonitor-ipa.
- Si falla por Liquid Glass, quitar USE_LIQUID_GLASS de project.yml (usa material translucido).
