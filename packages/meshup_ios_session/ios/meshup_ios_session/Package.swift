// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "meshup_ios_session",
  platforms: [.iOS(.v15)],
  products: [.library(name: "meshup-ios-session", targets: ["meshup_ios_session"])],
  dependencies: [.package(name: "FlutterFramework", path: "../FlutterFramework")],
  targets: [.target(name: "meshup_ios_session",
                    dependencies: [.product(name: "FlutterFramework", package: "FlutterFramework")],
                    linkerSettings: [.linkedFramework("Security")])]
)
