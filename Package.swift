// swift-tools-version:5.9
import PackageDescription

// The app is linked with Sparkle by build.sh. Settings and the entry point depend on
// that framework, so this package builds the rest of the sources and the unit tests.

let package = Package(
    name: "SpicyDog",
    platforms: [.macOS(.v13)],
    targets: [
        .target(
            name: "SpicyDog",
            path: "Sources",
            exclude: ["App.swift", "AppUpdate.swift", "Settings.swift", "RepositoryView.swift"]
        ),
        .testTarget(
            name: "SpicyDogTests",
            dependencies: ["SpicyDog"],
            path: "Tests",
            exclude: ["RepositoryTests.swift", "repository.sh"]
        )
    ]
)
