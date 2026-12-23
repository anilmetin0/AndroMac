// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// Where a pointer on a track's line points to, and how far the line gives when it is pulled past an end.
public struct Scrub: Equatable, Sendable {
    /// 0...1 along the line.
    public let fraction: Double
    /// Points the line stretches: negative past the start, positive past the end, never over `give`.
    public let stretch: Double

    /// With the swelling it still ends inside the card's 12 pt margin.
    public static let give = 4.0

    public init(x: Double, width: Double) {
        guard width > 0 else { (fraction, stretch) = (0, 0); return }
        fraction = min(max(x / width, 0), 1)
        let past = x < 0 ? x : max(0, x - width)
        // Less for every further point, as a scroll view at its edge.
        stretch = Self.give * (1 - exp(-abs(past) / 40)) * (past < 0 ? -1 : 1)
    }
}
