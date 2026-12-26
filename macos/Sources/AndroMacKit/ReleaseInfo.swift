// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// GitHub answers 60 unsigned requests an hour for one address, which everybody behind the same
/// router or mobile carrier shares.
public enum GitHubLimit {

    /// How long to ask nothing more after an answer, or nil when it was no refusal. GitHub names the
    /// moment in `Retry-After` or `X-RateLimit-Reset`, else a minute is the least it asks for. Never
    /// past the hour the limit counts in, which a wrong clock here could make of the second one.
    public static func pause(status: Int, remaining: String?, reset: String?, retryAfter: String?,
                             now: Date) -> TimeInterval? {
        guard status == 403 || status == 429 else { return nil }
        let seconds = retryAfter.flatMap { Int($0) }.map(TimeInterval.init)
            ?? (remaining == "0" ? reset.flatMap { Int($0) }.map { TimeInterval($0) - now.timeIntervalSince1970 } : nil)
        return min(max(seconds ?? 60, 60), 3600)
    }
}

/// One GitHub release of AndroMac and the rules that decide whether it beats the running build.
///
/// Two kinds of release. A stable one per version (tag `v1.0.0`, title `AndroMac 1.0.0`), marked
/// latest, published when the version changes. A nightly on every other push (tag `nightly`, re-created each time,
/// title `AndroMac Nightly · 25 Sep 2026`), a prerelease that is never latest. Every body ends
/// with the install line and a hidden `<!-- Build 212 · commit fd7d47a -->`, where the build number is read. Pure data,
/// so it can be unit-tested; the network side lives in `UpdateCheck.swift` of the app.
public struct Release: Equatable, Sendable {

    /// One published file of a release: what the in-app updater downloads.
    public struct Asset: Equatable, Sendable {
        public let name: String
        public let url: URL
        public let size: Int

        public init(name: String, url: URL, size: Int) {
            self.name = name
            self.url = url
            self.size = size
        }
    }

    public let version: AppVersion
    /// The commit the release was built from: the tag's target, or the one an older release
    /// named in its title. `nil` when neither is known.
    public let commit: String?
    public let url: URL
    public let assets: [Asset]
    /// The CI run number that built the release, from the footer of its notes or a `beta-N-sha`
    /// tag. `nil` when neither says.
    public let build: Int?
    /// A beta: published on every push, never marked latest.
    public let prerelease: Bool
    /// The release body as published, cut at `maxNotes` characters. `notes(language:)` cleans it.
    public let body: String

    public init(version: AppVersion, commit: String?, url: URL, assets: [Asset] = [],
                build: Int? = nil, prerelease: Bool = false, body: String = "") {
        self.version = version
        self.commit = commit
        self.url = url
        self.assets = assets
        self.build = build
        self.prerelease = prerelease
        self.body = String(body.prefix(Self.maxNotes))
    }

    /// The macOS build of this release: `AndroMac-<version>-macOS-arm64.dmg` for a stable one,
    /// `AndroMac-nightly-macOS-arm64.dmg` for a nightly. Copies up to 1.12.0 look for that name
    /// and accept only the self-signed certificate, so a build signed with the Developer ID goes
    /// beside it as `AndroMac-<version>-macOS.dmg`, and that one comes first.
    public var macImage: Asset? {
        ["-macOS.dmg", "-macOS-arm64.dmg"].lazy.compactMap { suffix in
            assets.first { $0.name.hasPrefix("AndroMac-") && $0.name.hasSuffix(suffix) }
        }.first
    }

    /// The checksum file every release publishes. The updater refuses to install without it.
    public var checksums: Asset? { assets.first { $0.name == "SHA256SUMS.txt" } }

    /// `1.0.0 (fd7d47a)`, `nightly 212 (fd7d47a)` for a nightly, or just `1.0.0` when no commit is
    /// known. A nightly is built after its version, so the version is not part of its name.
    public var label: String {
        let base = prerelease ? "nightly \(build.map(String.init) ?? "?")" : version.description
        return commit.map { "\(base) (\($0))" } ?? base
    }

    /// Keep label (including the commit) for skip and installation identity.
    public var displayName: String {
        if prerelease, let build { return "Nightly \(build)" }
        return version.description
    }

    public static let repo = "anilmetin0/AndroMac"

    /// What a published build is signed with: the "AndroMac Self-Signed" certificate (build.yml),
    /// pinned by its SHA-1, or a Developer ID Application certificate of the project's own team.
    /// Copies up to 1.12.0 accept only the first, so a release has to carry it once more before
    /// the switch to Developer ID. A copy signed another way (a local Apple Development build)
    /// still accepts a release that meets this.
    public static let signerRequirement = #"""
        identifier "dev.andromac" and (certificate leaf = H"d0abf67f22ff18ba19ff5c4a04ee1c5d5ab18b8c" \#
        or (anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists \#
        and certificate leaf[subject.OU] = "4FHPU4QAXA"))
        """#

    /// What the Mac's QR codes open on the phone: the project's own page, which starts the download of
    /// the current APK. The release page left finding the right file to the user.
    public static let phoneAppURL = URL(string: "https://andromac.dev/apk/")!

    /// The page that always points at the current stable build, whatever the version is.
    public static let latestURL = URL(string: "https://github.com/\(repo)/releases/latest")!
    public static let ideaURL = URL(string: "https://github.com/\(repo)/issues/new?template=feature_request.yml")!
    /// The site's page and the changelog in the app's language, or in English when that language has none.
    /// One that gets a page or a CHANGELOG.<code>.md is added here.
    public static func privacyURL(language: String) -> URL {
        URL(string: "https://andromac.dev/\(["tr": "gizlilik"][language] ?? "privacy")/")!
    }
    public static let repositoryURL = URL(string: "https://github.com/\(repo)")!
    public static func changelogURL(language: String) -> URL {
        repositoryURL.appending(path: "blob/main/CHANGELOG\(["tr"].contains(language) ? ".\(language)" : "").md")
    }
    /// How Android itself keeps the phone open near this Mac (Extend Unlock).
    public static func stayOpenURL(language: String) -> URL {
        URL(string: "\(repositoryURL)/blob/main/docs/" + (language == "tr" ? "GUIDE.tr.md#telefonu-mac-yanındayken-açık-tutma" : "GUIDE.md#keep-the-phone-open-near-the-mac"),
            encodingInvalidCharacters: true)!
    }
    /// A stable version's own page, with its notes.
    public static func pageURL(_ version: AppVersion) -> URL { repositoryURL.appending(path: "releases/tag/v\(version)") }

    /// A GitHub release object → `Release`; `nil` when it carries no version or points elsewhere.
    public static func parse(_ json: Data) -> Release? {
        ((try? JSONSerialization.jsonObject(with: json)) as? [String: Any]).flatMap(parse(object:))
    }

    /// The array `releases?per_page=N` returns, keeping the entries `parse` accepts.
    public static func parseList(_ json: Data) -> [Release] {
        ((try? JSONSerialization.jsonObject(with: json)) as? [[String: Any]] ?? []).compactMap(parse(object:))
    }

    private static func parse(object o: [String: Any]) -> Release? {
        // The link is opened in the browser: only ever a page of this repository, whatever the response says.
        guard let link = o["html_url"] as? String, link.hasPrefix("https://github.com/\(repo)/"),
              let url = URL(string: link) else { return nil }
        let name = o["name"] as? String ?? ""
        let tag = o["tag_name"] as? String ?? ""
        let body = o["body"] as? String ?? ""
        // A nightly's title has no version; the hidden line at the end of its body carries the
        // version it builds on (`<!-- Build 67 · commit 0964ea0 · version 1.2.0 -->`).
        guard let version = AppVersion.find(in: tag) ?? AppVersion.find(in: name) ?? baseVersion(body: body)
        else { return nil }
        return Release(
            version: version, commit: commit(target: o["target_commitish"] as? String) ?? commit(in: name),
            url: url, assets: assets(in: o), build: build(body: body, tag: tag),
            prerelease: o["prerelease"] as? Bool ?? false, body: body
        )
    }

    /// The downloadable files, keeping only what GitHub itself serves: an asset URL that points
    /// anywhere else is not something this app will fetch, whatever the response says.
    private static func assets(in object: [String: Any]) -> [Asset] {
        (object["assets"] as? [[String: Any]] ?? []).compactMap { raw in
            guard let name = raw["name"] as? String, !name.isEmpty, !name.contains("/"),
                  let link = raw["browser_download_url"] as? String,
                  link.hasPrefix("https://github.com/\(repo)/releases/download/"),
                  let url = URL(string: link) else { return nil }
            return Asset(name: name, url: url, size: raw["size"] as? Int ?? 0)
        }
    }

    /// The build number: the footer every body ends with (`Build 212 · commit fd7d47a`), else the
    /// `beta-212-fd7d47a` tag of the older builds. Only the tail of the body is searched, and at most 9 digits.
    public static func build(body: String, tag: String) -> Int? {
        let footer = String(body.suffix(2000)).matches(of: /Build (\d{1,9}) · commit/).last.flatMap { Int($0.1) }
        return footer ?? tag.firstMatch(of: /^beta-(\d{1,9})-/).flatMap { Int($0.1) }
    }

    /// The version a nightly builds on, from the hidden line its body ends with.
    public static func baseVersion(body: String) -> AppVersion? {
        String(body.suffix(2000)).matches(of: /· version (\d{1,6}\.\d{1,6}\.\d{1,6}) -->/).last
            .flatMap { AppVersion.find(in: String($0.1)) }
    }

    /// The short form of the tag's target, when it is a commit hash rather than a branch name.
    public static func commit(target: String?) -> String? {
        guard let target, target.count >= 7, target.allSatisfy(\.isHexDigit) else { return nil }
        return String(target.prefix(7)).lowercased()
    }

    /// The `(fd7d47a)` part of a release title.
    public static func commit(in name: String) -> String? {
        name.firstMatch(of: /\(([0-9a-f]{7,40})\)/.ignoresCase()).map { String($0.1) }
    }

    /// Whether `release` should replace the running build.
    ///
    /// Stable: a greater version, or the same version with a greater build. Never a lower build,
    /// so a beta user who switches back to stable is not "updated" to an older build of the same
    /// version. Beta: a greater build whose version is not lower. A build whose commit is unknown
    /// ("local", empty) was not made by CI and its build number means nothing, so only a greater
    /// version counts for it; the same goes for a release without a build number.
    public static func isNewer(_ release: Release, than version: AppVersion, build: Int, commit: String?,
                               beta: Bool = false) -> Bool {
        let local = commit == nil || commit == "" || commit == "local"
        guard !local, let theirs = release.build else { return release.version > version }
        if beta { return theirs > build && release.version >= version }
        return release.version > version || (release.version == version && theirs > build)
    }

    /// Whether `release` is the running build in Apple's signature: 1.12.0 could only fetch the self-signed
    /// copy of 2.0.0, which has no widget and cannot show an app's own icon on a banner.
    public static func isSameSignedByApple(_ release: Release, as version: AppVersion, build: Int, commit: String?) -> Bool {
        guard let commit, commit != "", commit != "local" else { return false }
        return release.version == version && release.build == build && release.macImage?.name.hasSuffix("-macOS.dmg") == true
    }

    /// The SHA-256 that `SHA256SUMS.txt` lists for `name`, lowercased; nil when the file has no
    /// line for it or the line is not a hash. `*name` is sha256sum's binary-mode marker. The name
    /// must match exactly: a suffix match would take the hash of `evil-AndroMac-….dmg` for ours.
    public static func checksum(for name: String, in sums: String) -> String? {
        for line in sums.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            guard parts.count >= 2, String(parts[parts.count - 1].drop { $0 == "*" }) == name else { continue }
            let hash = parts[0].lowercased()
            return hash.count == 64 && hash.allSatisfy(\.isHexDigit) ? hash : nil
        }
        return nil
    }

    /// Whether an unpacked app's Info.plist is this release: the same version and, when the
    /// release names a build, the same `CFBundleVersion`.
    public func matches(shortVersion: String, bundleVersion: String) -> Bool {
        guard AppVersion.find(in: shortVersion) == version else { return false }
        guard let build else { return true }
        return Int(bundleVersion) == build
    }

    /// The beta channel's pick from `releases?per_page=10`: the highest build, beta or stable.
    public static func newestBuild(_ releases: [Release]) -> Release? {
        releases.max { ($0.build ?? -1) < ($1.build ?? -1) }.flatMap { $0.build == nil ? nil : $0 }
    }

    // MARK: notes

    /// 40 000 characters: the 2.0 changelog is 10 000, and a release carries it in two languages.
    public static let maxNotes = 40_000

    /// The body as the update window shows it: Markdown, without the HTML the release page uses
    /// (`<details>`, `<summary>`, the `<sub>` footer) or the install links.
    ///
    /// The body has the English notes, those of another language folded in `<details>` under its own
    /// name ("Türkçe"), then "Changes in this build". English drops the folded blocks; a language
    /// drops what comes before its own, and falls back to English when it has none.
    public func notes(language: String) -> String {
        let name = Locale(identifier: language).localizedString(forLanguageCode: language) ?? language
        var english: [String] = [], folded: [String] = []
        var inside = false, own = false, seen = false
        for raw in body.split(separator: "\n", omittingEmptySubsequences: false) {
            let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.hasPrefix("<details") { inside = true; own = false }
            if inside, t.contains("<summary"), t.range(of: name, options: .caseInsensitive) != nil { own = true; seen = true }
            if t.hasPrefix("</details") { inside = false; continue }
            if t.hasPrefix("<details") || t.hasPrefix("<summary") || (t.hasPrefix("<sub>") && !t.hasPrefix("<sub>![")) || t.hasPrefix("**Install:**")
                || t.hasPrefix("**Kurulum:**") { continue }
            let line = t.isEmpty ? "" : String(raw).trimmingCharacters(in: .newlines)
                .replacing(/<\/?[a-zA-Z][^<>]{0,40}>/, with: "")
            if !inside { english.append(line) }
            if seen && (own || !inside) { folded.append(line) }
        }
        // Defer headings so an Android-only section leaves no empty title.
        var out: [String] = [], headings: [String] = []
        var blank = false
        for line in (seen ? folded : english) {
            if line.isEmpty { blank = true; continue }
            if line.hasPrefix("#") {
                let level = line.prefix { $0 == "#" }.count
                headings.removeAll { $0.prefix { $0 == "#" }.count >= level }
                headings.append(line)
                continue
            }
            let text = line.replacing(/\s+\([0-9a-fA-F]{7,40}\)\s*$/, with: "")
            if text.contains(/^\s*([-*] +)?(\*\*)?Android:/) { continue }
            let note = text.replacing(/^(\s*(?:[-*] +)?)(\*\*)?Mac:(\*\*)? +/) { String($0.1) }
            for item in headings + [note] {
                if blank && !out.isEmpty { out.append("") }
                out.append(item)
            }
            headings.removeAll()
            blank = false
        }
        return out.joined(separator: "\n")
    }
}
