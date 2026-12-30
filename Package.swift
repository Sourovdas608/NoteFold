// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NotefoldPackages",
    platforms: [
        .iOS(.v18),
        .macOS(.v15),
    ],
    products: [
        .library(name: "NotefoldCore", targets: ["NotefoldCore"]),
        .library(name: "SecurityKit", targets: ["SecurityKit"]),
        .library(name: "InkEngine", targets: ["InkEngine"]),
        .library(name: "DocumentStore", targets: ["DocumentStore"]),
        .library(name: "PDFEngine", targets: ["PDFEngine"]),
        .library(name: "TypedDocEngine", targets: ["TypedDocEngine"]),
        .library(name: "StudyTools", targets: ["StudyTools"]),
        .library(name: "AIAgentCore", targets: ["AIAgentCore"]),
        .library(name: "SyncEngine", targets: ["SyncEngine"]),
    ],
    targets: [
        .target(
            name: "NotefoldCore",
            path: "Packages/NotefoldCore/Sources"
        ),
        .target(
            name: "SecurityKit",
            dependencies: ["NotefoldCore"],
            path: "Packages/SecurityKit/Sources"
        ),
        .target(
            name: "InkEngine",
            dependencies: ["NotefoldCore"],
            path: "Packages/InkEngine/Sources",
            resources: [
                .process("Metal/Shaders")
            ]
        ),
        .target(
            name: "DocumentStore",
            dependencies: ["NotefoldCore", "SecurityKit", "InkEngine"],
            path: "Packages/DocumentStore/Sources",
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        ),
        .target(
            name: "PDFEngine",
            dependencies: ["NotefoldCore", "DocumentStore", "SecurityKit"],
            path: "Packages/PDFEngine/Sources"
        ),
        .target(
            name: "TypedDocEngine",
            dependencies: ["NotefoldCore"],
            path: "Packages/TypedDocEngine/Sources"
        ),
        .target(
            name: "StudyTools",
            dependencies: ["NotefoldCore", "TypedDocEngine"],
            path: "Packages/StudyTools/Sources"
        ),
        .target(
            name: "AIAgentCore",
            dependencies: ["NotefoldCore", "SecurityKit", "DocumentStore", "TypedDocEngine"],
            path: "Packages/AIAgentCore/Sources"
        ),
        .target(
            name: "SyncEngine",
            dependencies: ["NotefoldCore", "SecurityKit", "DocumentStore"],
            path: "Packages/SyncEngine/Sources"
        ),
        .testTarget(
            name: "NotefoldTests",
            dependencies: [
                "NotefoldCore",
                "SecurityKit",
                "InkEngine",
                "DocumentStore",
                "PDFEngine",
                "TypedDocEngine",
                "StudyTools",
                "AIAgentCore",
                "SyncEngine",
            ],
            path: "Tests/PackageTests"
        ),
    ],
    swiftLanguageModes: [.v6]
)
