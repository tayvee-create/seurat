// swift-tools-version: 5.10
import PackageDescription

// The drawing engine: pixel buffer, tools and file formats. No UI code, so it is
// shared unchanged by the Mac and iPad apps and fully unit-testable.
let package = Package(
    name: "SeuratEngine",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "SeuratEngine", targets: ["SeuratEngine"]),
    ],
    targets: [
        .target(
            name: "SeuratEngine",
            // Pixel loops are 10-50x slower unoptimised, which makes Debug builds of
            // the app feel laggy, so the engine is always built optimised.
            swiftSettings: [.unsafeFlags(["-O"], .when(configuration: .debug))]
        ),
        .testTarget(name: "SeuratEngineTests", dependencies: ["SeuratEngine"]),
    ]
)
