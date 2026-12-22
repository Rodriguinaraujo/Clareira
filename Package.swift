// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Clareira",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "Clareira", resources: [.copy("English.strings")])]
)
