// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import Foundation
import UserNotifications

/// Finds the newest AndroMac release on GitHub.
///
/// Scheduled checks share their interval with scrcpy. Each project has its own GitHub
/// request and failure handling. Manual checks work even when the schedule is disabled.
/// Release.isNewer in AndroMacKit decides which AndroMac builds to offer.
@MainActor
final class UpdateCheck: ObservableObject {

    static let shared = UpdateCheck()

    /// Once a day is plenty, and stays far below GitHub's unauthenticated rate limit.
    static var interval: TimeInterval { Double(Store.shared.updateDays) * 24 * 60 * 60 }

    /// The version this build reports, or 0.0.0 if Info.plist is somehow unreadable.
    nonisolated static let current: AppVersion = {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        return AppVersion.find(in: short) ?? AppVersion(0, 0, 0)
    }()

    /// The CI run that built this copy; 1 for local builds, 0 if unreadable.
    nonisolated static let currentBuild: Int =
        Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0

    nonisolated static var fromBetaCask: Bool { Updater.fromBetaCask }

    /// The commit this build was made from; "local" (or absent) for builds outside CI.
    nonisolated static let currentCommit: String? = Bundle.main.infoDictionary?["AndroMacCommit"] as? String

    /// The newest known release, only while it is still newer than what is running.
    @Published private(set) var available: Release?
    @Published private(set) var lastChecked: Date?
    @Published private(set) var checking = false
    /// Not persisted: a flaky network at one launch should not show a warning at the next.
    @Published private(set) var lastError: String?

    private init() {
        lastChecked = Store.shared.updateLastCheck
        available = Store.shared.updateFound.flatMap(Self.stillNewer)
        if DemoMode.isOn, ProcessInfo.processInfo.environment["ANDROMAC_DEMO_UPDATE"] != nil {
            available = UpdateWindow.demoRelease
            lastChecked = Date()
        }
    }

    /// The automatic check: on, and due. Cheap to call often.
    ///
    /// Opening the panel is also the moment a downloaded update that was waiting for the Mac to
    /// be idle gets another go, due or not.
    ///
    /// `announce`: the scheduled run, with no panel open; a release that will not install itself
    /// is then said in one notification (`announceAvailable`).
    func checkIfDue(announce: Bool = false) {
        guard !DemoMode.isOn else { return }
        Updater.shared.installIfWaiting()
        guard Store.shared.updateCheck else { return }
        if let lastChecked, !Scrcpy.checkDue(last: lastChecked, now: Date(), interval: Self.interval) { return }
        Task {
            await checkNow()
            if announce { announceAvailable() }
        }
    }

    /// A menu bar app runs for weeks and its panel may stay closed: about once an hour the
    /// check gets a chance too (`checkIfDue` still asks GitHub only when it is due), and a prepared
    /// update another go at installing while idle. The system scheduler picks the moment, and
    /// holds it back on battery saver or under thermal pressure.
    func keepChecking() {
        guard !scheduled, !DemoMode.isOn else { return }
        scheduled = true
        Self.scheduler.schedule { done in
            Task { @MainActor in
                UpdateCheck.shared.checkIfDue(announce: true)
                done(.finished)
            }
        }
    }

    private var scheduled = false

    private static let scheduler: NSBackgroundActivityScheduler = {
        let scheduler = NSBackgroundActivityScheduler(identifier: "dev.andromac.update-check")
        scheduler.repeats = true
        scheduler.interval = 3600
        scheduler.tolerance = 600
        scheduler.qualityOfService = .utility
        return scheduler
    }()

    /// A release found in the background that is neither installing itself nor skipped: one
    /// notification per run, and its click opens the update window (`NotificationMirror`).
    private func announceAvailable() {
        guard let release = available, !offered, release.label != Store.shared.updateSkipped,
              !Updater.installsItself(release) else { return }
        offered = true
        let content = UNMutableNotificationContent()
        content.title = String(localized: "AndroMac \(release.displayName) is available")
        content.userInfo = ["updateAvailable": true]
        let request = UNNotificationRequest(identifier: "andromac.update-available", content: content, trigger: nil)
        Task {
            do { try await UNUserNotificationCenter.current().add(request) } catch {
                Journal.note("could not post the update notification: \(Journal.why(error))")
            }
        }
    }

    /// The check at launch, plus the offer that follows it.
    ///
    /// A release the user skipped is never raised again, and neither is one they have already been
    /// asked about in this run: the prompt is an offer, not a nag.
    func checkAtLaunch() async {
        guard !DemoMode.isOn else { return }
        announceIfUpdated()
        guard Store.shared.updateCheck else { return }
        let due = lastChecked.map { Scrcpy.checkDue(last: $0, now: Date(), interval: Self.interval) } ?? true
        // A release restored from disk carries only its version, commit and page: no asset list,
        // build or notes. A pending offer is worth one request even before it is due.
        let pending = Store.shared.updateFound != nil && available?.assets.isEmpty != false
        if due || pending { await checkNow() }
        offerIfAvailable()
    }

    /// The update window: notes, then Install now, Later, or Skip this version. Not while the
    /// automatic install is going to take care of it anyway.
    func offerIfAvailable() {
        guard let release = available, !offered else { return }
        guard release.label != Store.shared.updateSkipped else { return }
        if Updater.installsItself(release) { return }
        offered = true
        UpdateWindow.show(release)
    }

    /// Asked once per launch, whatever else opens the panel afterwards.
    private var offered = false

    /// Counts the times a phone moved the channel, so an open Settings page redraws its switch.
    @Published private(set) var followedChannel = 0

    /// A phone's Beta versions switch moved (PROTOCOL §5): this Mac follows the same channel.
    func follow(beta: Bool) {
        guard Store.shared.updateBeta != beta else { return }
        Store.shared.updateBeta = beta
        followedChannel += 1
        channelChanged()
    }

    /// The Beta switch moved. On, the beta channel is asked at once, the switch being the
    /// consent: a newer beta is downloaded to install when idle, or offered in the update window.
    /// Off, stable answers again, and never with a lower build than the one running (`isNewer`),
    /// so switching back is never a downgrade.
    func channelChanged() {
        // What was found or prepared on the old channel is no answer for this one.
        Updater.shared.cancelWaiting()
        available = nil
        Store.shared.updateFound = nil
        guard Store.shared.updateBeta || Store.shared.updateCheck, !DemoMode.isOn else { return }
        offered = false
        offerAfterCheck = true
        Task { await checkNow() }
    }

    /// Set by `channelChanged`: the check that is running, or the next one, ends with the offer.
    private var offerAfterCheck = false

    /// "Check now" works even while the automatic check is off: an explicit click is consent to
    /// ask, not to install. A manual check that finds a release shows it in the update window,
    /// automatic install or not; only the scheduled check hands it to the automatic install.
    func checkNow(manual: Bool = false) async {
        // A demo sends nothing beyond this Mac; its update window has its own invented release.
        guard !checking, !DemoMode.isOn else { return }
        checking = true
        Task { await ScrcpyUpdate.shared.check(manual: manual) }
        defer {
            checking = false
            if offerAfterCheck { offerAfterCheck = false; offerIfAvailable() }
        }
        do {
            // The Beta switch may move while the request is out: then the answer is for the
            // other channel, and the one now selected is asked instead.
            var beta: Bool
            var release: Release?
            repeat {
                beta = Store.shared.updateBeta
                release = try await Self.newest(beta: beta)
            } while beta != Store.shared.updateBeta
            available = release
            lastError = nil
            lastChecked = Date()
            Store.shared.updateLastCheck = lastChecked
            Store.shared.updateFound = release.map { ($0.version.description, $0.commit, $0.url.absoluteString) }
            if let release, manual {
                // The user asked, so the user decides: nothing installs behind the window.
                Updater.shared.cancelWaiting()
                offered = true
                UpdateWindow.show(release)
            } else if let release, release.label != Store.shared.updateSkipped, Updater.installsItself(release) {
                Updater.shared.installWhenIdle(release)
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    // MARK: after an update

    nonisolated static var currentLabel: String {
        currentBuild > 0 ? "\(current) (\(currentBuild))" : current.description
    }

    /// This build in one string: version, CI run and commit.
    nonisolated static let runningBuild = "\(current) \(currentBuild) \(currentCommit ?? "")"

    /// The notes of the build that is running, when an update put it here.
    static let news: Release? = Store.shared.updateNews.flatMap {
        $0.matches(shortVersion: current.description, bundleVersion: String(currentBuild)) ? $0 : nil
    }

    /// The first launch of a different build than last time says so, once.
    private func announceIfUpdated() {
        let last = Store.shared.updateLastRun
        Store.shared.updateLastRun = Self.runningBuild
        guard !last.isEmpty, last != Self.runningBuild else { return }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "AndroMac was updated to \(Self.currentLabel)")
        if Self.news != nil { content.body = String(localized: "See what’s new") }
        content.userInfo = ["updated": true]     // a click shows the notes, or Settings › Updates (NotificationMirror)
        let request = UNNotificationRequest(identifier: "andromac.updated", content: content, trigger: nil)
        Task {
            do { try await UNUserNotificationCenter.current().add(request) } catch {
                Journal.note("could not post the update notification: \(Journal.why(error))")
            }
        }
    }

    // MARK: lookup (nonisolated: plain data in, plain data out)

    /// The release to offer, if it is newer than the running build (`Release.isNewer`); `nil` =
    /// up to date. Stable reads `releases/latest`, which never returns a prerelease; beta reads
    /// the last ten releases and takes the highest build.
    nonisolated static func newest(beta: Bool) async throws -> Release? {
        let release: Release?
        if beta {
            release = try await api("\(Release.repo)/releases?per_page=10").flatMap { Release.newestBuild(Release.parseList($0)) }
        } else {
            release = try await api("\(Release.repo)/releases/latest").flatMap(Release.parse)
        }
        guard let release, Release.isNewer(release, than: current, build: currentBuild, commit: currentCommit, beta: beta)
                || !Updater.signedByApple && Release.isSameSignedByApple(release, as: current, build: currentBuild, commit: currentCommit)
        else { return nil }
        return release
    }

    /// Until then GitHub is asked nothing, by hand or on schedule, for AndroMac or for scrcpy.
    private static var pausedUntil = Date.distantPast

    /// The response body, `nil` for 404, throws for anything else. Bounded: 1 MiB is far more
    /// than ten release objects need.
    static func api(_ path: String) async throws -> Data? {
        let busy = URLError(.badServerResponse, userInfo: [
            NSLocalizedDescriptionKey: String(localized: "Too many requests from this network. Try again in an hour."),
        ])
        // Further away than an hour, the clock was set back.
        if (0...3600).contains(pausedUntil.timeIntervalSinceNow) { throw busy }
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(path)")!)
        request.timeoutInterval = 10
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("AndroMac/\(current)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        let http = response as? HTTPURLResponse
        let code = http?.statusCode ?? 0
        if let pause = GitHubLimit.pause(status: code, remaining: http?.value(forHTTPHeaderField: "x-ratelimit-remaining"),
                                         reset: http?.value(forHTTPHeaderField: "x-ratelimit-reset"),
                                         retryAfter: http?.value(forHTTPHeaderField: "retry-after"), now: Date()) {
            pausedUntil = Date(timeIntervalSinceNow: pause)
            throw busy
        }
        switch code {
        case 404: return nil
        case 200: return data.count <= 1024 * 1024 ? data : nil
        default: throw URLError(.badServerResponse, userInfo: [NSLocalizedDescriptionKey: "HTTP \(code)"])
        }
    }

    /// The persisted result, re-judged against this build: after an upgrade it is no longer news.
    /// It has no build number, so only a greater version survives until the launch check refreshes it.
    private static func stillNewer(_ found: (version: String, commit: String?, url: String)) -> Release? {
        guard let v = AppVersion.find(in: found.version), let u = URL(string: found.url) else { return nil }
        let release = Release(version: v, commit: found.commit, url: u)
        return Release.isNewer(release, than: current, build: currentBuild, commit: currentCommit) ? release : nil
    }
}
