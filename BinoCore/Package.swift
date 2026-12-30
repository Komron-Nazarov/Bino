// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "BinoCore",
    platforms: [.iOS(.v26), .macOS(.v14)],
    products: [
        .library(name: "BinoCore", targets: ["BinoCore"])
    ],
    targets: [
        .target(name: "BinoCore"),
        .testTarget(name: "BinoCoreTests", dependencies: ["BinoCore"])
    ],
    swiftLanguageModes: [.v6]
)
