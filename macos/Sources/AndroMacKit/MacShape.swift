// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Darwin
import UniformTypeIdentifiers

/// What this Mac looks like, for the picture on the phone. macOS knows the shape of every model it runs on.
public enum MacShape: String, Sendable {
    /// MacBook Pro with a Dynamic Island and with a notch, MacBook Air with one, MacBook Neo, the 13-inch MacBook Pro
    /// and the MacBook Air that grows thinner to the front.
    case island, notch, air, neo, laptop, wedge
    /// iMac, Mac mini as it is now and as it was until 2024, Mac Studio, Mac Pro, and any other.
    case imac, mini, flat, studio, tower, display

    /// The SF Symbol that looks like it.
    public var symbol: String {
        switch self {
        case .island, .notch, .air, .neo, .laptop, .wedge: "laptopcomputer"
        case .mini, .flat: "macmini"
        case .studio: "macstudio"
        case .tower: "macpro.gen3"
        case .imac, .display: "desktopcomputer"
        }
    }

    /// "Mac17,9"
    public static let model: String = {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var model = [UInt8](repeating: 0, count: size)
        sysctlbyname("hw.model", &model, &size, nil, 0)
        return String(decoding: model.prefix { $0 != 0 }, as: UTF8.self)
    }()

    public static let current = MacShape(model: model)

    public init(model: String) {
        let type = UTType(tag: model, tagClass: UTTagClass(rawValue: "com.apple.device-model-code"), conformingTo: nil)
        let known: [(String, MacShape)] = [
            // A newer one counts as the older ones it follows too, so the closest comes first.
            ("com.apple.mac.dynamic-island-laptop", .island), ("com.apple.macbookair.notched", .air), ("com.apple.mac.notched-laptop", .notch),
            ("com.apple.macbookneo", .neo), ("com.apple.macbookair", .wedge), ("com.apple.mac.laptop", .laptop),
            ("com.apple.imac", .imac), ("com.apple.macmini-2024", .mini), ("com.apple.macmini", .flat),
            ("com.apple.macstudio", .studio), ("com.apple.mac.tower", .tower),
        ]
        self = known.first { name, _ in UTType(name).map { type?.conforms(to: $0) == true } == true }?.1 ?? .display
    }
}
