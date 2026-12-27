// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PocoCallRecorder",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        .executableTarget(
            name: "PocoCallRecorder",
            path: "Sources/PocoCallRecorder"
        )
    ]
)
