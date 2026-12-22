// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

extension String {
    package func limited(to limit: Int) -> String {
        // Each Character occupies at least one UTF-8 byte. Only ambiguous cases need a walk.
        utf8.count <= limit ? self : String(prefix(limit))
    }
}
