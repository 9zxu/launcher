// swift-tools-version:5.9
import PackageDescription

// Each feature is a library that another app can depend on (`.package(path: "../launcher")`).
// Cores hold the logic and own no global state (hotkeys, timers, windows); providers adapt a core to the
// launcher's search list; the Launcher executable only composes them.
let package = Package(
    name: "Launcher",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "LauncherCore", targets: ["LauncherCore"]),
        .library(name: "CalcCore", targets: ["CalcCore"]),
        .library(name: "WindowCore", targets: ["WindowCore"]),
        .library(name: "ClipboardCore", targets: ["ClipboardCore"]),
        .library(name: "HotkeyKit", targets: ["HotkeyKit"]),
        .library(name: "AppsProvider", targets: ["AppsProvider"]),
        .library(name: "CalcProvider", targets: ["CalcProvider"]),
        .library(name: "WindowProvider", targets: ["WindowProvider"]),
        .library(name: "ClipboardProvider", targets: ["ClipboardProvider"]),
        .executable(name: "Launcher", targets: ["Launcher"]),
    ],
    targets: [
        .target(name: "LauncherCore"),
        .target(name: "CalcCore"),
        .target(name: "WindowCore"),
        .target(name: "ClipboardCore"),
        .target(name: "HotkeyKit"),
        .target(name: "AppsProvider", dependencies: ["LauncherCore"]),
        .target(name: "CalcProvider", dependencies: ["LauncherCore", "CalcCore"]),
        .target(name: "WindowProvider", dependencies: ["LauncherCore", "WindowCore"]),
        .target(name: "ClipboardProvider", dependencies: ["LauncherCore", "ClipboardCore"]),
        .executableTarget(name: "Launcher", dependencies: [
            "LauncherCore", "HotkeyKit", "ClipboardCore",
            "AppsProvider", "CalcProvider", "WindowProvider", "ClipboardProvider",
        ]),
        .executableTarget(name: "launcher-selftest", dependencies: [
            "LauncherCore", "CalcCore", "WindowCore", "ClipboardCore",
            "AppsProvider", "CalcProvider", "WindowProvider", "ClipboardProvider",
        ]),
        .executableTarget(name: "launcher-bench", dependencies: [
            "LauncherCore", "CalcCore", "ClipboardCore", "AppsProvider", "CalcProvider", "ClipboardProvider",
        ]),
    ],
    swiftLanguageVersions: [.v5]
)
