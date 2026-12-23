// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "Nenpi",
  platforms: [.macOS(.v14)],
  products: [.executable(name: "Nenpi", targets: ["Nenpi"])],
  targets: [
    .target(name: "NenpiCore"),
    .executableTarget(name: "Nenpi", dependencies: ["NenpiCore"]),
    .testTarget(name: "NenpiCoreTests", dependencies: ["NenpiCore"])
  ]
)
