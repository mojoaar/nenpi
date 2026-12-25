// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "Nenpi",
  platforms: [.macOS(.v14)],
  products: [
    .executable(name: "Nenpi", targets: ["Nenpi"]),
    .executable(name: "NenpiWidget", targets: ["NenpiWidget"])
  ],
  targets: [
    .target(name: "NenpiCore"),
    .executableTarget(name: "Nenpi", dependencies: ["NenpiCore"]),
    .executableTarget(
      name: "NenpiWidget",
      dependencies: ["NenpiCore"],
      linkerSettings: [
        .unsafeFlags(["-Xlinker", "-e", "-Xlinker", "_NSExtensionMain"])
      ]
    ),
    .testTarget(name: "NenpiCoreTests", dependencies: ["NenpiCore"])
  ]
)
