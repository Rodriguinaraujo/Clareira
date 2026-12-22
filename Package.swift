// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Clareira",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.0")
    ],
    targets: [
        .executableTarget(name: "Clareira", resources: [.copy("English.strings")]),
        .executableTarget(
            name: "ClareiraUpdate",
            dependencies: ["Sparkle"],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../../../../Frameworks"])]
        )
    ]
)
