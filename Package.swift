// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "NoSleep",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "NoSleepAgent", targets: ["NoSleepAgent"]),
        .executable(name: "NoSleepDaemon", targets: ["NoSleepDaemon"])
    ],
    targets: [
        .target(name: "NoSleepCore"),
        .target(name: "VirtualDisplay", cSettings: [.unsafeFlags(["-fobjc-arc"])]),
        .executableTarget(name: "NoSleepAgent", dependencies: ["NoSleepCore", "VirtualDisplay"]),
        .executableTarget(name: "NoSleepDaemon", dependencies: ["NoSleepCore"]),
        .testTarget(name: "NoSleepCoreTests", dependencies: ["NoSleepCore"])
    ]
)
