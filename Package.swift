// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "swift-search-router",
    products: [
        .library(name: "SearchRouter", targets: ["SearchRouter"]),
        .executable(name: "router-bench", targets: ["Benchmark"])
    ],
    targets: [
        .target(name: "SearchRouter"),
        .executableTarget(name: "Benchmark", dependencies: ["SearchRouter"]),
        .testTarget(name: "SearchRouterTests", dependencies: ["SearchRouter"])
    ]
)
