// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Restpad",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "RestpadCore", targets: ["RestpadCore"]),
        .executable(name: "Restpad", targets: ["Restpad"]),
    ],
    targets: [
        .target(
            name: "RestpadCore",
            path: "Sources/RestpadCore",
            linkerSettings: [
                .linkedFramework("GameController"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("IOKit"),
                .linkedFramework("IOBluetooth"),
            ]
        ),
        .executableTarget(
            name: "Restpad",
            dependencies: ["RestpadCore"],
            path: "Sources/Restpad"
        ),
        .executableTarget(
            name: "RestpadChecks",
            dependencies: ["RestpadCore"],
            path: "Tests/RestpadChecks"
        ),
    ]
)
