// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SoftTouch",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "SoftTouch", targets: ["SoftTouch"])
    ],
    targets: [
        .executableTarget(
            name: "SoftTouch",
            path: "Sources/SoftTouch",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("ApplicationServices")
            ]
        )
    ]
)
