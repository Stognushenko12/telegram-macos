// swift-tools-version:5.9
import PackageDescription
let package = Package(
    name: "InstantPageRendering",
    platforms: [.macOS(.v10_13)],
    dependencies: [.package(name: "Loom", path: "LOOM_PATH")],
    targets: [
        .target(name: "Postbox"),
        .target(name: "InstantPageRendering", dependencies: ["Postbox", .product(name: "LoomUI", package: "Loom")]),
        .testTarget(name: "InstantPageRenderingTests", dependencies: ["InstantPageRendering"]),
    ]
)
