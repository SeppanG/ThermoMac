// swift-tools-version:5.7
import PackageDescription

let package = Package(
    name: "ThermoMac",
    platforms: [.macOS(.v13)],
    targets: [
        // Sensori, curva e protezioni: senza interfaccia, coperti dai test.
        .target(name: "ThermoCore"),
        // L'app nella barra dei menu (gira come utente normale, legge soltanto).
        .executableTarget(name: "ThermoMac", dependencies: ["ThermoCore"]),
        // Il servizio di sistema (gira come root, è l'unico che comanda le ventole).
        .executableTarget(name: "ThermoMacHelper", dependencies: ["ThermoCore"]),
        .testTarget(name: "ThermoCoreTests", dependencies: ["ThermoCore"]),
    ]
)
