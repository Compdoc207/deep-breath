// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DeepBreath",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "DeepBreath",
            path: "Sources/DeepBreath"
        )
    ]
)
