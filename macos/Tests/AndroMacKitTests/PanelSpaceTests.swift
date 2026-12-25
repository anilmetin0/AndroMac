// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import AndroMacKit
import CoreGraphics
import Testing

/// Every state of the panel against every screen: nothing is cut off, whatever is open.
@Suite struct PanelSpaceTests {
    private static let flags = [false, true]

    private func each(_ body: (PanelSpace, _ clips: CGFloat, _ open: CGFloat?, _ notes: CGFloat, PanelSpace.Share) -> Void) {
        for visible in [650.0, 740, 800, 867, 949, 1055, 1300, 1800] { for above in [0.0, 44, 130] {
        // A bare row, the actions, apps, a player, Sound opened, all of it.
        for device in [60.0, 130, 230, 313, 440, 560, 731, 900] { for gap in [8.0, 17] {
        for wide in Self.flags { for clipsGrown in Self.flags { for notesGrown in Self.flags { for cardOpen in Self.flags {
        for open in [nil, 90, 340] as [CGFloat?] {
            let space = PanelSpace(visible: visible, above: above, device: device, gap: gap, wide: wide,
                                   clipsGrown: clipsGrown, notesGrown: notesGrown, cardOpen: cardOpen, clipOpen: open != nil)
            for rows in [1.0, 3, clipsGrown || wide ? 5 : 3, clipsGrown ? 20 : 3] {
                let clips = (rows - 1) * PanelSpace.clipRow + (open ?? PanelSpace.clipRow)
                for notes in [26.0, 62, 230, notesGrown || wide ? 900 : 230, notesGrown ? 9000 : 230] {
                    body(space, clips, open, notes, space.share(clips: clips, openClip: open, notes: notes))
                }
            }
        } } } } } } } } }
    }

    @Test func nothingIsCutOff() {
        each { space, clips, open, notes, share in
            #expect(share.height <= space.visible * 0.97 + 0.01)
            // Either all of it fits or the panel scrolls.
            #expect(share.overflows || space.content(share) <= share.height + 0.01, "\(space) \(share)")
            #expect(share.clips <= clips && share.notes <= notes)
        }
    }

    @Test func eachListKeepsAFewRows() {
        each { space, clips, open, notes, share in
            #expect(share.clips >= min(clips, 3 * PanelSpace.clipRow) - 0.01, "\(space) \(share)")
            // An open clip is shown whole.
            if let open { #expect(share.clips >= min(clips, open) - 0.01) }
            #expect(share.notes >= min(notes, 2 * PanelSpace.card) - 0.01, "\(space) \(share)")
        }
    }

    @Test func aCutListUsesAllTheRoom() {
        each { space, clips, _, notes, share in
            guard !space.wide, !share.overflows, share.clips < clips - 0.01 || share.notes < notes - 0.01 else { return }
            #expect(abs(space.content(share) - share.height) < 0.01, "\(space) \(share)")
        }
    }

    /// A card is open beside the clipboard: growing, folding or reading in the clipboard never makes the panel shorter.
    @Test func theClipboardLeavesAnOpenCardItsHeight() {
        for visible in [740.0, 949, 1300] { for device in [130.0, 313, 440] {
            let states: [(Bool, CGFloat?, CGFloat)] = [(false, nil, 5), (true, nil, 20), (false, 90, 5), (true, 340, 20)]
            let heights = states.map { grown, open, rows -> CGFloat in
                let space = PanelSpace(visible: visible, above: 0, device: device, gap: 8, wide: true,
                                       clipsGrown: grown, notesGrown: false, cardOpen: true, clipOpen: open != nil)
                let clips = (rows - 1) * PanelSpace.clipRow + (open ?? PanelSpace.clipRow)
                return space.content(space.share(clips: clips, openClip: open, notes: 9000))
            }
            #expect(heights.allSatisfy { $0 >= heights[0] - 0.01 }, "\(visible) \(device) \(heights)")
        } }
    }

    @Test func foldedListsAreWholeWhereTheyFit() {
        let space = PanelSpace(visible: 949, above: 0, device: 440, gap: 8, wide: false, clipsGrown: false, notesGrown: false, cardOpen: false, clipOpen: false)
        let share = space.share(clips: 78, openClip: nil, notes: 230)
        #expect(share.clips == 78 && share.notes == 230)
    }

    /// Sound opened under a player, two columns, a 14-inch screen: the card was cut at the foot and the clipboard gone.
    @Test func soundOpenedBesideTheNotifications() {
        let space = PanelSpace(visible: 949, above: 0, device: 731, gap: 8, wide: true, clipsGrown: false, notesGrown: false, cardOpen: false, clipOpen: false)
        let share = space.share(clips: 130, openClip: nil, notes: 900)
        #expect(!share.overflows && share.clips >= 78)
        #expect(share.notes == 731 + 8 + share.clips)
    }
}
