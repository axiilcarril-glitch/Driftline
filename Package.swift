// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Driftline",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Driftline", targets: ["Driftline"]),
    ],
    targets: [
        .target(name: "DriftlineCore"),
        .executableTarget(
            name: "Driftline",
            dependencies: ["DriftlineCore"],
            linkerSettings: [
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("IOKit"),
            ]
        ),
        .executableTarget(name: "checks", dependencies: ["DriftlineCore"]),
    ]
)
