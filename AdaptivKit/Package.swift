// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AdaptivKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "AdaptivKit", targets: ["AdaptivKit"])
    ],
    targets: [
        .target(name: "AdaptivKit"),
        .testTarget(name: "AdaptivKitTests", dependencies: ["AdaptivKit"]),
    ],
    swiftLanguageModes: [.v6]
)
