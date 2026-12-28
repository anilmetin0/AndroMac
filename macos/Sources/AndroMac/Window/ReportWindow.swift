// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import SwiftUI

/// Reporting a problem in three steps: save a report without personal data, open the form, drop the
/// file into it. Nothing is sent from here; the user sees the file and the form first.
@MainActor
enum ReportWindow {

    private static var window: NSWindow?

    static func close() { window?.close() }

    @discardableResult
    static func show() -> NSWindow {
        NotificationCenter.default.post(name: AppState.closePanel, object: nil)
        window?.close()
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = String(localized: "Report a problem")
        window.isReleasedWhenClosed = false
        let host = NSHostingController(rootView: ReportView().themed())
        window.contentViewController = host
        window.setContentSize(host.view.fittingSize)
        window.center()
        self.window = window
        AppState.bringForward(window)
        return window
    }

    /// The file is dragged from here into the browser, which comes up over it.
    static func stayInFront() { window?.level = .floating }

    /// Writes the report into Downloads.
    static func save() async throws -> URL {
        let state = AppState.shared, phones = Store.shared.pairedDevices
        let names = [NSUserName(), NSFullUserName(), Store.computerName ?? "", ProcessInfo.processInfo.hostName]
            + phones.map(\.name) + state.devices.map(\.name)
        let link = switch state.status {
        case .stopped: "stopped"
        case .listening: "listening"
        case .connected: "connected"
        case .failed: "failed"
        }
        let grants = SystemPermissions.Kind.allCases.map { "\($0.rawValue) \(SystemPermissions.shared.grant($0))" }
        func switches(_ on: Bool) -> String {
            SharedSetting.allCases.filter { SharedSettings.shared[$0] == on }.map(\.rawValue).joined(separator: ", ")
        }
        let head = [
            "# AndroMac problem report",
            "Nothing here says who you are: names, addresses, links and file names are taken out.",
            "",
            "## Mac",
            "AndroMac for Mac \(UpdateCheck.currentLabel)",
            system,
            "Link: \(link), \(phones.count) paired",
        ] + state.devices.map { "Phone: AndroMac \($0.appVersion?.description ?? "older than 1.4")\($0.remote ? ", from outside" : "")" } + [
            "On: \(switches(true))",
            "Off: \(switches(false))",
            "Permissions: \(grants.joined(separator: ", "))",
            "",
        ]
        // Both halves in one file: a problem on one side often shows on the other.
        var phoneParts: [String] = []
        for phone in state.devices where phone.caps.contains("report") {
            phoneParts.append(await Server.shared.phoneReport(phone.id) ?? "## Phone\ndid not answer")
        }
        return try await Task.detached { [phoneParts] in
            let journal = Journal.text
            let text = ProblemReport.redacted((head + ["## Mac: crashes", crashes, "", "## Mac: log (UTC)", journal.isEmpty ? "empty" : journal] + phoneParts)
                .joined(separator: "\n"), names: names)
            let day = Date.now.formatted(.verbatim("\(year: .defaultDigits)\(month: .twoDigits)\(day: .twoDigits)-\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))\(minute: .twoDigits)\(second: .twoDigits)",
                                                   locale: Locale(identifier: "en_US_POSIX"), timeZone: .current, calendar: .init(identifier: .gregorian)))
            let file = try FileManager.default.url(for: .downloadsDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
                .appendingPathComponent("AndroMac-\(UpdateCheck.current)-macOS-report-\(day).txt")
            try Data((text + "\n").utf8).write(to: file, options: .atomic)
            return file
        }.value
    }

    /// The last three of this month that macOS wrote down for AndroMac.
    private nonisolated static var crashes: String {
        let folder = URL.libraryDirectory.appending(path: "Logs/DiagnosticReports")
        let files = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("AndroMac-") && $0.pathExtension == "ips" }
        let dated: [(file: URL, date: Date)] = files.map { ($0, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
        let recent = dated.filter { $0.date > .now.addingTimeInterval(-30 * 86_400) }.sorted { $0.date > $1.date }
        let found = recent.lazy.compactMap { report -> String? in
            guard let text = try? String(contentsOf: report.file, encoding: .utf8) else { return nil }
            return CrashReport.summary(text, of: Bundle.main.bundleIdentifier ?? "")
        }
        let last = Array(found.prefix(3))
        return last.isEmpty ? "none" : last.joined(separator: "\n")
    }

    /// "macOS 27.3, Mac15,3"
    private static var system: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let patch = version.patchVersion > 0 ? ".\(version.patchVersion)" : ""
        return "macOS \(version.majorVersion).\(version.minorVersion)\(patch), \(MacShape.model)"
    }

    static var form: URL {
        var fields = [("mac-version", UpdateCheck.currentLabel), ("macos", system)]
        if let phone = AppState.shared.focusedDevice?.appVersion { fields.append(("android-version", phone.description)) }
        return ProblemReport.formURL(fields)
    }
}

private struct ReportView: View {
    @State private var file: URL?
    @State private var failed = false
    @State private var saving = false
    @State private var opened = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.large) {
            step(1, done: file != nil, String(localized: "Save the report"),
                 String(localized: "A text file in Downloads with the versions, the settings, recent crashes and AndroMac’s own log, from this Mac and the connected phone. Names, addresses, links and file names are taken out. Messages, notifications and copied text are never in it.")) {
                if let file {
                    HStack(spacing: Theme.Space.medium) {
                        fileLabel(file)
                        Button("Read it") { NSWorkspace.shared.open(file) }
                        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
                    }
                } else {
                    HStack(spacing: Theme.Space.small) {
                        Button("Save") {
                            saving = true
                            Task {
                                do { file = try await ReportWindow.save(); failed = false } catch { failed = true }
                                saving = false
                            }
                        }
                        .disabled(saving)
                        if saving { ProgressView().controlSize(.small) }
                    }
                    if failed { Text("The report could not be saved.").font(Theme.Font.label).foregroundStyle(.red) }
                }
            }
            step(2, done: opened, String(localized: "Open the form on GitHub"),
                 String(localized: "What AndroMac knows is filled in, the rest is for you to add. You need a free GitHub account, and everyone can read what you send.")) {
                Button("Open the form") {
                    opened = NSWorkspace.shared.open(ReportWindow.form)
                    if opened { ReportWindow.stayInFront() }
                }
            }
            step(3, done: false, String(localized: "Drop the file into the form"),
                 String(localized: "Drag it to the Report box, write what you did and what happened, then press Create. If the phone is not connected, add its report too: Settings → Report a problem on the phone.")) {
                if let file { fileLabel(file) }
            }
            Divider()
            Link("Found a security problem? Report it privately", destination: Release.repositoryURL.appending(path: "security/advisories/new"))
                .font(Theme.Font.label)
        }
        .padding(Theme.Space.xxlarge)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .onEscape { ReportWindow.close() }
    }

    private func fileLabel(_ file: URL) -> some View {
        Label(file.lastPathComponent, systemImage: "doc.text")
            .lineLimit(1).truncationMode(.middle)
            .draggable(file)
            .help("Drag this into the form")
    }

    private func step(_ number: Int, done: Bool, _ title: String, _ detail: String, @ViewBuilder _ action: () -> some View) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.medium) {
            Image(systemName: done ? "checkmark.circle.fill" : "\(number).circle")
                .font(.title2).foregroundStyle(done ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                .accessibilityLabel(done ? Text("Done") : Text(verbatim: "\(number)"))
            VStack(alignment: .leading, spacing: Theme.Space.small) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                action()
            }
        }
    }
}
