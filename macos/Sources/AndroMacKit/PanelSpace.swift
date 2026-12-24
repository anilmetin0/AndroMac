// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics

/// How the menu bar panel shares the screen's height: the phone, the clipboard under it, and the
/// notifications under both or, side by side, next to them. All in points.
public struct PanelSpace: Equatable, Sendable {
    /// The screen's height without the menu bar and the Dock.
    public var visible: CGFloat
    /// What stands above the columns: a call, an update, a warning.
    public var above: CGFloat
    public var device: CGFloat
    /// Between the phone and the clipboard's title.
    public var gap: CGFloat
    public var wide: Bool
    public var clipsGrown: Bool
    public var notesGrown: Bool
    /// A card or a clip is open to be read.
    public var cardOpen: Bool
    public var clipOpen: Bool

    public init(visible: CGFloat, above: CGFloat, device: CGFloat, gap: CGFloat, wide: Bool,
                clipsGrown: Bool, notesGrown: Bool, cardOpen: Bool, clipOpen: Bool) {
        self.visible = visible
        self.above = above
        self.device = device
        self.gap = gap
        self.wide = wide
        self.clipsGrown = clipsGrown
        self.notesGrown = notesGrown
        self.cardOpen = cardOpen
        self.clipOpen = clipOpen
    }

    public static let inset: CGFloat = 12
    /// A section's title and the space under it.
    public static let title: CGFloat = 28
    public static let clipRow: CGFloat = 26
    /// A notification of one line and the gap after it.
    public static let card: CGFloat = 64
    /// The hairline between the two lists and the space around it.
    static let rule: CGFloat = 17
    /// The least the notifications get beside a phone with little to show.
    static let beside: CGFloat = 380

    public struct Share: Equatable, Sendable {
        /// The panel's greatest height.
        public var height: CGFloat
        public var clips: CGFloat
        public var notes: CGFloat
        /// Too much for the screen even with both lists at their least: the whole panel scrolls.
        public var overflows: Bool
    }

    /// Everything in the column but its lists.
    private var fixed: CGFloat {
        2 * Self.inset + above + device + gap + Self.title + (wide ? 0 : Self.rule + Self.title)
    }

    private var most: CGFloat { visible * 0.97 }

    /// Three quarters of the screen at rest, well short of its bottom, as Control Center's menus stop.
    /// A grown list or something open to be read takes the panel further down.
    private var usual: CGFloat {
        visible * (clipsGrown || notesGrown || cardOpen || clipOpen ? (wide ? 0.9 : 0.97) : 0.75)
    }

    /// An open clip's text: what is left beside a row or two and, in one column, a notification.
    public var clipText: CGFloat { min(max(usual - fixed - 2 * Self.clipRow - (wide ? 0 : 80), 120), 320) }

    /// An open card, title to buttons. Side by side it has the column to itself, down to the next card.
    public var cardText: CGFloat {
        let column = usual - 2 * Self.inset - above - Self.title
        return wide ? max(column - 84, 160) : min(max(usual - fixed - 4 * Self.clipRow, 160), 420)
    }

    /// The lists' own heights in, their shares out.
    public func share(clips: CGFloat, openClip: CGFloat?, notes: CGFloat) -> Share {
        let leastClips = min(clips, max(3 * Self.clipRow, openClip.map { $0 + Self.clipRow } ?? 0))
        let leastNotes = wide ? 0 : min(notes, (cardOpen ? 3 : 2) * Self.card)
        // Folded lists are short and are shown whole when the screen has the height.
        let whole = fixed + (clipsGrown || clipOpen ? leastClips : clips) + (wide ? 0 : notesGrown || cardOpen ? leastNotes : notes)
        let height = min(most, max(usual, whole))
        let budget = height - fixed
        let overflows = budget < leastClips + leastNotes

        if wide {
            let clipList = overflows ? leastClips : min(clips, budget)
            // Folded, both columns end together, so nothing is left empty under the clipboard.
            // A card opened to be read grows both to the whole height, as the title's chevron does.
            let level = device + gap + clipList
            let column = notesGrown || cardOpen ? max(height - 2 * Self.inset - above - Self.title, level)
                : overflows ? level : min(max(level, Self.beside), height - 2 * Self.inset - above - Self.title)
            return Share(height: height, clips: clipList, notes: min(notes, column), overflows: overflows)
        }
        if overflows { return Share(height: height, clips: leastClips, notes: leastNotes, overflows: true) }
        // Cards are three times a row's height and carry more, so the clipboard keeps a quarter of
        // the room when it is grown and the notifications the rest; either takes what the other leaves.
        let clipList = min(clips, max(leastClips, clipsGrown ? budget / 4 : 0, budget - notes), budget - leastNotes)
        return Share(height: height, clips: clipList, notes: min(notes, budget - clipList), overflows: false)
    }

    /// How tall the panel's content is with these shares.
    public func content(_ share: Share) -> CGFloat {
        let left = fixed + share.clips
        return wide ? max(left, 2 * Self.inset + above + Self.title + share.notes) : left + share.notes
    }
}
