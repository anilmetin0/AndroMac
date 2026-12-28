// swift-tools-version:6.4
// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import PackageDescription

/// The Mac App Store edition: what its sandbox and App Review do not allow stays out of the binary.
let appStore = Context.environment["ANDROMAC_APPSTORE"] == "1"
let notInAppStore = [
    "Control/AccessGuide.swift", "Control/CodeTyper.swift", "Notifications/AppBanners.swift", "PhoneScreen",
    "Updates",
]

let package = Package(
    name: "AndroMac",
    platforms: [.macOS(.v14)],
    targets: [
        // One dependency, iroh, for reaching the Mac from another network. Network.framework, CryptoKit,
        // AppKit and UserNotifications do the rest.
        .binaryTarget(
            name: "Iroh",
            url: "https://github.com/n0-computer/iroh-ffi/releases/download/v2.0.0/IrohLib.xcframework.zip",
            checksum: "7efda4522c6a8b527a3a9f98520b0dedadde132f601947aa9c7d2bf16acf17ad"
        ),
        // iroh's own Swift file, generated, from the same tag. Kept here because its package asks for
        // macOS 14.5 as a whole; the app runs from 14.0 and offers this one feature from 14.5.
        .target(
            name: "IrohLib", dependencies: ["Iroh"], path: "Sources/IrohLib", exclude: ["LICENSE-MIT"],
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [
                .linkedFramework("SystemConfiguration"), .linkedFramework("Network"),
                .linkedFramework("CoreWLAN"), .linkedLibrary("resolv"),
            ]
        ),
        // Crypto lives in its own target because both the app and the self-test binary use it.
        .target(name: "AndroMacKit", path: "Sources/AndroMacKit"),
        .executableTarget(
            name: "AndroMac", dependencies: ["AndroMacKit", "IrohLib"], path: "Sources/AndroMac",
            exclude: appStore ? notInAppStore : ["AppStore"], swiftSettings: appStore ? [.define("APPSTORE")] : []
        ),
        .executableTarget(name: "andromac-selftest", dependencies: ["AndroMacKit"], path: "Sources/SelfTest"),
        // `swift test`: the Android-free logic that has no vector to compare against.
        .testTarget(name: "AndroMacKitTests", dependencies: ["AndroMacKit"], path: "Tests/AndroMacKitTests"),
    ],
    swiftLanguageModes: [.v6]
)
