// swift-tools-version: 6.0
// All logic of the nutri iPhone app without its interface. Foundation only, so it builds and is tested on Linux too:
//   docker run --rm -v "<this folder>:/src" -v nutrikit-build:/build -w /src swift:6.0 swift test --scratch-path /build
// The package itself is in Swift 6 mode; an app target in Swift 5 mode imports it as usual (the language mode is per module).
import PackageDescription

let package = Package(
    name: "NutriKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "NutriKit", targets: ["NutriKit"])],
    targets: [
        .target(name: "NutriKit"),
        .testTarget(name: "NutriKitTests", dependencies: ["NutriKit"], resources: [.copy("Fixtures")]),
    ],
    swiftLanguageModes: [.v6]
)
