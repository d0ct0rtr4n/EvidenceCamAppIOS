// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "EvidenceCam",
    platforms: [
        .iOS(.v15)
    ],
    products: [
        .library(
            name: "EvidenceCam",
            targets: ["EvidenceCam"]),
    ],
    dependencies: [
        // Dropbox SDK for Swift
        .package(url: "https://github.com/dropbox/SwiftyDropbox.git", from: "10.0.0")
    ],
    targets: [
        .target(
            name: "EvidenceCam",
            dependencies: ["SwiftyDropbox"]),
    ]
)
