// swift-tools-version: 6.0.0
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
  name: "logic-business",
  platforms: [.iOS(.v17)],
  products: [
    .library(
      name: "logic-business",
      targets: ["logic-business"]
    )
  ],
  dependencies: [
    .package(
      url: "https://github.com/kishikawakatsumi/KeychainAccess.git",
      from: "3.0.0"
    ),
    .package(
      url: "https://github.com/nsagora/peppermint",
      from: "1.2.0"
    ),
    .package(url: "https://github.com/apple/swift-log.git", from: "1.17.0"),
    .package(url: "https://github.com/apple/swift-log-oslog.git", exact: "0.1.0"),
    .package(
      name: "logic-resources",
      path: "../logic-resources"
    ),
    .package(
      url: "https://github.com/rhummelmose/BluetoothKit.git",
      branch: "master"
    ),
    .package(
      url: "https://github.com/Swinject/Swinject.git",
      from: "2.8.4"
    ),
    .package(
      url: "https://github.com/eu-digital-identity-wallet/SwiftCopyableMacro.git",
      from: "0.0.4"
    ),
    .package(
      url: "https://github.com/german-national-wallet/de-eudi-lib-ios-wallet-kit.git",
      revision: "ea43ff2c1dcd65af119ef95fb8e9ada519792bce"
    ),
    .package(name: "logic-test", path: "../logic-test")
  ],
  targets: [
    .target(
      name: "logic-business",
      dependencies: [
        "logic-resources",
        "KeychainAccess",
        "BluetoothKit",
        "Swinject",
        .product(
          name: "Peppermint",
          package: "peppermint"
        ),
        .product(
          name: "Copyable",
          package: "SwiftCopyableMacro"
        ),
        .product(
          name: "Logging",
          package: "swift-log"
        ),
        .product(
          name: "SensitivityAttribute",
          package: "swift-log-oslog"
        ),
        .product(
          name: "EudiWalletKit",
          package: "de-eudi-lib-ios-wallet-kit"
        )
      ],
      path: "./Sources"
    ),
    .testTarget(
      name: "logic-business-tests",
      dependencies: [
        "logic-business",
        "logic-test",
        .product(
          name: "SensitivityAttribute",
          package: "swift-log-oslog"
        )
      ],
      path: "./Tests"
    )
  ]
)
