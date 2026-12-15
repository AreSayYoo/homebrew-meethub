// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "MeetHub",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "MeetHub", targets: ["MeetHub"])],
    targets: [
        .target(name: "MeetHubCore"),
        .executableTarget(name: "MeetHub", dependencies: ["MeetHubCore"]),
        .testTarget(name: "MeetHubTests", dependencies: ["MeetHubCore"])
    ]
)
