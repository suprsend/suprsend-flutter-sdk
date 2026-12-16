// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

// Used by Flutter when Swift Package Manager is enabled (the default from Flutter 3.44).
// Older Flutter versions, or apps that opt out of SwiftPM, use ../suprsend_flutter_sdk.podspec.
//
// FlutterFramework is intentionally not declared as a dependency: it only
// resolves on Flutter 3.41+/3.44+ and would break SwiftPM builds on older
// Flutter versions, which this plugin still supports (see pubspec.yaml).
let package = Package(
    name: "suprsend_flutter_sdk",
    platforms: [
        .iOS("15.0")
    ],
    products: [
        .library(name: "suprsend-flutter-sdk", targets: ["suprsend_flutter_sdk"])
    ],
    dependencies: [
        .package(url: "https://github.com/suprsend/suprsend-swift-sdk.git", from: "2.1.3")
    ],
    targets: [
        .target(
            name: "suprsend_flutter_sdk",
            dependencies: [
                // `SuprSendSwift` re-exports the `SuprSend` module under the name
                // CocoaPods uses, so `import SuprSendSwift` works with both.
                .product(name: "SuprSendSwift", package: "suprsend-swift-sdk")
            ],
            resources: [
                // The plugin's own privacy manifest; SuprSendSwift ships its own.
                .process("PrivacyInfo.xcprivacy")
            ],
            swiftSettings: [
                // SwiftPM always resolves SuprSendSwift 2.1.3+, so the plugin enables the
                // features CocoaPods' 2.0.0 lacks (preferences, changeTenant's pushTokenAction).
                // The podspec doesn't define it.
                .define("SUPRSEND_SPM")
            ]
        )
    ]
)
