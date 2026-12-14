// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "zigu",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "ZiguEngine", targets: ["ZiguEngine"]),
        .library(name: "ZiguUI", targets: ["ZiguUI"]),
        .executable(name: "ZiguSandbox", targets: ["ZiguSandbox"]),
        .executable(name: "ZiguIME", targets: ["ZiguIME"])
    ],
    targets: [
        .target(
            name: "ZiguEngine",
            resources: [
                .process("Resources")
            ]
        ),
        .target(
            name: "ZiguUI",
            dependencies: ["ZiguEngine"]
        ),
        .executableTarget(
            name: "ZiguSandbox",
            dependencies: ["ZiguEngine", "ZiguUI"]
        ),
        .executableTarget(
            name: "ZiguIME",
            dependencies: ["ZiguEngine", "ZiguUI"],
            exclude: ["Info.plist"],
            linkerSettings: [
                .linkedFramework("InputMethodKit"),
                .linkedFramework("AppKit")
            ]
        ),
        .testTarget(
            name: "ZiguEngineTests",
            dependencies: ["ZiguEngine"]
        )
    ]
)
