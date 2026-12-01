// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "FluentFlyoutMac",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "FluentFlyout", targets: ["FluentFlyout"])],
    targets: [.executableTarget(name: "FluentFlyout")]
)
