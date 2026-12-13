extension String {
    package func limited(to limit: Int) -> String {
        // Each Character occupies at least one UTF-8 byte. Only ambiguous cases need a walk.
        utf8.count <= limit ? self : String(prefix(limit))
    }
}
