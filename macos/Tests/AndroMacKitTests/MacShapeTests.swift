// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Testing
@testable import AndroMacKit

struct MacShapeTests {
    @Test(arguments: [
        ("MacBookPro18,3", MacShape.notch), ("Mac17,9", .notch), ("Mac14,2", .air), ("Mac15,13", .air), ("Mac16,12", .air),
        ("MacBookAir10,1", .wedge), ("MacBookPro17,1", .laptop), ("Mac14,7", .laptop),
        ("iMac21,1", .imac), ("Mac15,4", .imac), ("Macmini9,1", .flat), ("Mac14,3", .flat), ("Mac16,10", .mini),
        ("Mac14,13", .studio), ("Mac14,8", .tower), ("VirtualMac2,1", .display), ("", .display),
    ])
    func shapeOfModel(model: String, shape: MacShape) {
        #expect(MacShape(model: model) == shape)
    }
}
