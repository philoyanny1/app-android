// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "app-android",
  defaultLocalization: "de",
  platforms: [.iOS(.v16)],
  products: [
    .library(name: "BibelApp", targets: ["BibelApp"])
  ],
  dependencies: [
    .package(url: "https://source.skip.tools/skip.git", from: "1.6.0"),
    .package(url: "https://source.skip.tools/skip-ui.git", "0.0.0"..<"2.0.0"),
    .package(url: "https://source.skip.tools/skip-foundation.git", "0.0.0"..<"2.0.0"),
    .package(url: "https://source.skip.tools/skip-model.git", "0.0.0"..<"2.0.0"),
    .package(url: "https://source.skip.tools/skip-firebase.git", exact: "0.12.1")
  ],
  targets: [
    .target(
      name: "BibelApp",
      dependencies: [
        .product(name: "SkipUI", package: "skip-ui"),
        .product(name: "SkipFoundation", package: "skip-foundation"),
        .product(name: "SkipModel", package: "skip-model"),
        .product(name: "SkipFirebaseAuth", package: "skip-firebase"),
        .product(name: "SkipFirebaseFirestore", package: "skip-firebase"),
        .product(name: "SkipFirebaseMessaging", package: "skip-firebase"),
        .product(name: "SkipFirebaseStorage", package: "skip-firebase")
      ],
      exclude: [
        "GoogleService-Info.plist",
        "Info.plist",
        "CertificateSigningRequest.certSigningRequest",
        "BibelApp.entitlements"
      ],
      resources: [
        .process("Resources"),
        .process("PaschaReading.json")
      ],
      plugins: [
        .plugin(name: "skipstone", package: "skip")
      ]
    ),
    .testTarget(
      name: "BibelAppTests",
      dependencies: ["BibelApp"],
      exclude: [
        "Skip"
      ],
      resources: [
        .process("Resources")
      ]
    )
  ]
)
