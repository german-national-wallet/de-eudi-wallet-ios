// swift-tools-version: 5.9

import Foundation
import PackageDescription

// The RASP vendor's SDK is not in git. `scripts/fetch-rasp-sdk.sh` puts it
// into RASP/ in the repository root, which the RASP link in this package
// points to (see wiki/getting-started.md). With the SDK in place the package
// links it and Sources/SDK binds the attestation call to it. Without it,
// Sources/Stub stands in, so the package builds for anyone who can clone the
// repository; the stub behaves like the SDK does in an app that was not
// shielded. CI requires the real SDK for every build that gets shielded.
//
// Xcode evaluates this manifest once and caches the result. The script
// touches the manifest after installing the SDK; if Xcode still builds the
// stub, use File > Packages > Reset Package Caches.
let packageDirectory = URL(fileURLWithPath: Context.packageDirectory)
let sdkDirectory = packageDirectory.appendingPathComponent("RASP")
let sdkFramework = (try? FileManager.default.contentsOfDirectory(atPath: sdkDirectory.path))?
  .sorted()
  .first { $0.hasSuffix(".xcframework") }

// Sources/SDK binds to the SDK by module name, so the artifact in RASP/ has to
// be that module; otherwise the manifest would declare a binary target that
// nothing imports and the build fail on the import instead. The name comes
// from the source, so the manifest itself (which the OSS mirror publishes)
// names no vendor artifact. scripts/fetch-rasp-sdk.sh pins the same name.
if let sdkFramework {
  let binding = packageDirectory.appendingPathComponent("Sources/SDK/AttestationSDK.swift")
  let imported = (try? String(contentsOf: binding, encoding: .utf8))?
    .split(whereSeparator: \.isNewline)
    .compactMap { line -> String? in
      let words = line.split(separator: " ")
      guard words.count == 2, words[0] == "import", words[1] != "Foundation" else { return nil }
      return String(words[1])
    }
    .first
  if let imported, sdkFramework != "\(imported).xcframework" {
    fatalError("logic-rasp: RASP/ holds \(sdkFramework), but Sources/SDK imports \(imported). See scripts/fetch-rasp-sdk.sh.")
  }
}

var targets: [Target] = []
var sdkDependencies: [Target.Dependency] = []
var unusedSources: [String]

if let sdkFramework {
  let sdkName = String(sdkFramework.dropLast(".xcframework".count))
  targets.append(.binaryTarget(name: sdkName, path: "RASP/\(sdkFramework)"))
  sdkDependencies = [.target(name: sdkName)]
  unusedSources = ["Stub"]
} else {
  unusedSources = ["SDK"]
}
// An `exclude` entry that does not exist is a warning on every build, and the
// OSS mirror ships without Sources/SDK.
unusedSources = unusedSources.filter {
  FileManager.default.fileExists(atPath: packageDirectory.appendingPathComponent("Sources/\($0)").path)
}

targets += [
  .target(
    name: "logic_rasp",
    dependencies: sdkDependencies,
    path: "Sources",
    exclude: unusedSources,
    swiftSettings: [
      .enableUpcomingFeature("ApproachableConcurrency")
    ]
  ),
  .testTarget(
    name: "logic_raspTests",
    dependencies: ["logic_rasp"],
    swiftSettings: [
      .enableUpcomingFeature("ApproachableConcurrency")
    ]
  )
]

let package = Package(
  name: "logic-rasp",
  platforms: [.iOS(.v17)],
  products: [
    .library(
      name: "logic-rasp",
      targets: ["logic_rasp"]
    )
  ],
  targets: targets
)
