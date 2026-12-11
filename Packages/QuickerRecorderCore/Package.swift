// swift-tools-version: 5.9
//
// QuickerRecorder's pure logic: no windows, views or capture, so it can be unit tested
// with `swift test` on any Mac, including GitHub's runners. The app links it.

import PackageDescription

let package = Package(
    name: "QuickerRecorderCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "QuickerRecorderCore", targets: ["QuickerRecorderCore"]),
    ],
    targets: [
        .target(name: "QuickerRecorderCore"),
        .testTarget(name: "QuickerRecorderCoreTests", dependencies: ["QuickerRecorderCore"]),
    ]
)
