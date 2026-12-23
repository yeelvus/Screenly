// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Screenly",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "Screenly", targets: ["Screenly"])
    ],
    targets: [
        .executableTarget(
            name: "Screenly",
            path: "Sources/DisplayLayoutSwitcher",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ImageIO"),
                .linkedFramework("ServiceManagement")
            ]
        )
    ]
)
