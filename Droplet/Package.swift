// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PullrDroplet",
    platforms: [.macOS(.v14)],
    products: [.library(name: "PullrDroplet", type: .dynamic, targets: ["PullrDroplet"])],
    dependencies: [
        .package(url: "https://gitlab.com/droppyformac1/droppykit.git", from: "1.30.0")
    ],
    targets: [
        .target(name: "PullrDroplet", dependencies: [.product(name: "DroppyKit", package: "droppykit")]),
        .executableTarget(name: "PullrDropletHarness", dependencies: [
            "PullrDroplet", .product(name: "DroppyKitHarness", package: "droppykit")
        ])
    ],
    swiftLanguageModes: [.v5]
)
