// swift-tools-version: 6.2
import Foundation
import PackageDescription

let packageRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent()

// Sibling checkouts win over the published packages so the dependencies can be developed
// side by side; everyone else resolves them from GitHub.
func siblingPackagePath(_ name: String) -> String? {
    [
        packageRoot.deletingLastPathComponent().appendingPathComponent(name),
        packageRoot.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent(name),
    ]
        .first { FileManager.default.fileExists(atPath: $0.appendingPathComponent("Package.swift").path) }
        .map(\.path)
}

func dependency(_ name: String, url: String) -> Package.Dependency {
    guard let path = siblingPackagePath(name) else { return .package(url: url, branch: "master") }
    return .package(path: path)
}

let packageDependencies: [Package.Dependency] = [
    dependency("CornucopiaCore", url: "https://github.com/Cornucopia-Swift/CornucopiaCore"),
    dependency("CompleteControl", url: "https://github.com/mickeyl/CompleteControl"),
]

let products: [Product] = [
    .library(name: "PaulincheCore", targets: ["PaulincheCore"]),
    .library(name: "PaulincheEngine", targets: ["PaulincheEngine"]),
    .library(name: "PaulincheIO", targets: ["PaulincheIO"]),
    .library(name: "PaulincheControl", targets: ["PaulincheControl"]),
    .executable(name: "PaulincheApp", targets: ["PaulincheApp"]),
    .executable(name: "paulinche", targets: ["PaulincheCLI"]),
    .library(name: "PaulincheCompleteControlAdapter", targets: ["PaulincheCompleteControlAdapter"]),
]

let appDependencies: [Target.Dependency] = [
    "PaulincheCore",
    "PaulincheEngine",
    "PaulincheIO",
    "PaulincheControl",
    "PaulincheCompleteControlAdapter",
    .product(name: "CornucopiaCore", package: "CornucopiaCore"),
]
let appSwiftSettings: [SwiftSetting] = [.define("HAS_COMPLETECONTROL")]

let targets: [Target] = [
        .target(
            name: "PaulincheCore",
            swiftSettings: [
                .unsafeFlags(["-O"], .when(configuration: .debug)),
            ]
        ),
        .target(
            name: "PaulincheEngine",
            dependencies: ["PaulincheCore"],
            swiftSettings: [
                .unsafeFlags(["-O"], .when(configuration: .debug)),
            ],
            linkerSettings: [
                .linkedFramework("AVFoundation"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("AppKit"),
                .linkedFramework("CoreAudioKit"),
            ]
        ),
        .target(
            name: "PaulincheIO",
            dependencies: ["PaulincheCore", "CLibXMP"],
            resources: [
                .process("Resources"),
            ],
            linkerSettings: [
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ImageIO"),
            ]
        ),
        .target(
            name: "PaulincheControl",
            dependencies: ["PaulincheCore"]
        ),
        .executableTarget(
            name: "PaulincheApp",
            dependencies: appDependencies,
            resources: [
                .process("Resources"),
            ],
            swiftSettings: appSwiftSettings,
            linkerSettings: [
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
            ]
        ),
        .executableTarget(
            name: "PaulincheCLI",
            dependencies: ["PaulincheCore", "PaulincheEngine", "PaulincheIO", "PaulincheControl"]
        ),
        .testTarget(
            name: "PaulincheCLITests",
            dependencies: ["PaulincheCLI"]
        ),
        .testTarget(
            name: "PaulincheAppTests",
            dependencies: ["PaulincheApp"],
            resources: [.copy("Fixtures")]
        ),
        .testTarget(
            name: "PaulincheCoreTests",
            dependencies: ["PaulincheCore"]
        ),
        .testTarget(
            name: "PaulincheEngineTests",
            dependencies: ["PaulincheEngine", "PaulincheIO"]
        ),
        .testTarget(
            name: "PaulincheControlTests",
            dependencies: ["PaulincheControl"]
        ),
        .testTarget(
            name: "PaulincheIOTests",
            dependencies: ["PaulincheIO", "PaulincheEngine"]
        ),
        .target(
            name: "PaulincheCompleteControlAdapter",
            dependencies: [
                "PaulincheCore",
                "PaulincheControl",
                .product(name: "CornucopiaCore", package: "CornucopiaCore"),
                .product(name: "KompleteKontrol", package: "CompleteControl"),
                .product(name: "KontrolSurfaceKit2", package: "CompleteControl"),
                .product(name: "PaulincheSurfaceKit", package: "CompleteControl"),
            ]
        ),
        .testTarget(
            name: "PaulincheCompleteControlAdapterTests",
            dependencies: ["PaulincheCompleteControlAdapter", "PaulincheCore", "PaulincheControl"]
        ),
        .systemLibrary(
            name: "CLibXMP",
            pkgConfig: "libxmp",
            providers: [
                .brew(["libxmp"]),
            ]
        ),
    ]

let package = Package(
    name: "CornucopiaSoundSystem",
    defaultLocalization: "en",
    platforms: [.macOS(.v26)],
    products: products,
    dependencies: packageDependencies,
    targets: targets
)
