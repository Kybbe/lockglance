// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "LockGlance",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(
            name: "LockGlance",
            path: "Sources/LockGlance",
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("EventKit"),
                .linkedFramework("Photos"),
                .linkedFramework("ServiceManagement"),
            ]
        )
    ]
)
