// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WAMUVFXStudio",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "WAMUVFXStudio",
            targets: ["WAMUVFXStudio"]
        )
    ],
    targets: [
        .executableTarget(
            name: "WAMUVFXStudio",
            path: "Sources/WAMUVFXStudio"
        )
    ]
)
