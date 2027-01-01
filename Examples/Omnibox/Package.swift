// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Omnibox",
    dependencies: [
        .package(url: "https://github.com/manavo-o/swift-search-router.git", from: "0.2.0")
    ],
    targets: [
        .executableTarget(name: "Omnibox", dependencies: [
            .product(name: "SearchRouter", package: "swift-search-router")
        ], path: "Sources")
    ]
)
