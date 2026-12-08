// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SandboxBriefKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "SandboxBriefKit", targets: ["SandboxBriefKit"]),
        .library(name: "SandboxBriefUI", targets: ["SandboxBriefUI"])
    ],
    targets: [
        .target(name: "SandboxBriefKit"),
        .target(name: "SandboxBriefUI", dependencies: ["SandboxBriefKit"]),
        .testTarget(name: "SandboxBriefKitTests", dependencies: ["SandboxBriefKit"])
    ]
)
