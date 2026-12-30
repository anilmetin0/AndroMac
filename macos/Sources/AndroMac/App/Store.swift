// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import CryptoKit
import Foundation
import Security
import ServiceManagement
import SystemConfiguration

/// Persistent identity + the paired phones + the user's toggles.
/// The static private key lives in the Keychain; the settings live in UserDefaults.
/// `@unchecked Sendable`: the only mutable fields are behind `lock`; everything else is UserDefaults
/// and the Keychain, both thread-safe.
final class Store: @unchecked Sendable {

    static let shared = Store()
    private let defaults = UserDefaults.standard
    private let keychainAccount = "static-key"
    private let secretAccount = "secret"
    private let keychainService = "dev.andromac"

    // MARK: identity

    /// The device list is read from the Server actor and from the MainActor; one short lock. No setting is
    /// written while it, or `mutation`, is held: SwiftUI hears of every write at once and waits for the main
    /// thread's update, which may itself be waiting here for the list. That froze the app for good.
    private let lock = NSLock()
    private var cachedDevices: [PairedDevice]?
    /// The identity has its own lock: a Keychain read can block on a system prompt, and the UI
    /// reads `pairedDevices` on the main thread. Sharing one lock froze the menu bar for as long
    /// as the prompt was up.
    private let keychainLock = NSLock()
    /// Guards the three fields below and is never held across a Keychain call, so the main
    /// thread reads the flags and the cached key without waiting on a prompt.
    private let flagLock = NSLock()
    private var cachedKey: P256.KeyAgreement.PrivateKey?
    /// 32 random bytes nobody else has: what is kept on this Mac is sealed with it, and what it shares with
    /// each phone comes from it. Loaded together with the key.
    private var cachedSecret: Data?
    private var deniedFlag = false
    private var lockedFlag = false

    private func flags<T>(_ body: () -> T) -> T {
        flagLock.lock(); defer { flagLock.unlock() }
        return body()
    }

    /// Keychain access was denied by the user. In that case NO NEW KEY IS GENERATED: generating one
    /// would silently break the existing pairing and the phone would raise a "key has changed" warning.
    /// Sticky for the session: the Keychain is not asked again until `retryKeychain()`.
    var keychainDenied: Bool { flags { deniedFlag } }

    /// The Keychain was still locked on the last read, so `identity()` handed out a throwaway key.
    /// The Server must not advertise with it either: every phone would see a changed key.
    var keychainLocked: Bool { flags { lockedFlag } }

    /// The Retry button: the next `identity()` asks the Keychain again.
    func retryKeychain() { flags { deniedFlag = false } }

    func identity() -> P256.KeyAgreement.PrivateKey {
        if let key = flags({ cachedKey }) { return key }
        keychainLock.lock(); defer { keychainLock.unlock() }
        if let key = flags({ cachedKey }) { return key }
        // Denied once, denied until Retry: asking again would raise the prompt on every start().
        if flags({ deniedFlag }) { return Crypto.generateKeyPair() }
        // A demo instance runs against a throwaway HOME with no login keychain: asking the
        // Keychain there raises a "Keychain Not Found" dialog and blocks this thread until it is
        // answered. The demo never pairs, so a key that lives only in this process is enough.
        if DemoMode.isOn {
            let key = Crypto.generateKeyPair()
            flags { cachedKey = key; lockedFlag = false }
            return key
        }

        guard let raw = stored(keychainAccount, new: { Crypto.generateKeyPair().rawRepresentation }),
              let secret = stored(secretAccount, new: { Crypto.randomBytes(32) }) else { return Crypto.generateKeyPair() }
        let key: P256.KeyAgreement.PrivateKey // gitleaks:allow
        if let kept = try? P256.KeyAgreement.PrivateKey(rawRepresentation: raw) {
            key = kept
        } else {
            Journal.note("the key in the Keychain is corrupt, generating a new one")
            key = Crypto.generateKeyPair()
            keychainWrite(key.rawRepresentation, keychainAccount)
        }
        flags { cachedKey = key; cachedSecret = secret; deniedFlag = false; lockedFlag = false }
        return key
    }

    /// What the Keychain holds under `account`, made now if there has never been one; nil when it cannot say.
    private func stored(_ account: String, new: () -> Data) -> Data? {
        switch keychainRead(account) {
        case .found(let data):
            return data
        case .missing:
            let data = new()
            keychainWrite(data, account)
            return data
        case .locked:
            // At login the Keychain may not be unlocked yet. We DO NOT CACHE the ephemeral key and
            // we do not call it "denied": the next call retries, and once the Keychain unlocks the
            // real key comes back. Caching it would make the phone say "key has changed".
            Journal.note("Keychain locked — ephemeral key for this round, will retry later")
            flags { lockedFlag = true }
        case .denied:
            flags { deniedFlag = true; lockedFlag = false }
            Journal.note("Keychain access denied — the listener will not start")
            // The ephemeral key IS NOT CACHED: after Retry the next start() asks again and, if the
            // user granted access, the real identity comes back. The Server stays off the air.
        }
        return nil
    }

    var publicKey: Data { Crypto.encodePublic(identity().publicKey) }

    /// The key the histories are sealed with (`SealedFile`), or nil until `identity()` has loaded
    /// the real key (Server.start does, off the main thread). It never reads the Keychain itself,
    /// so the main thread can call it. Sealing with a throwaway key would make the file unreadable
    /// once the real key is back, so nothing is read or written until then.
    var historyKey: HistoryKey? {
        guard let (secret, key) = flags({ cachedSecret.flatMap { secret in cachedKey.map { (secret, $0) } } }) else { return nil }
        return HistoryKey(secret: secret, identity: key.rawRepresentation)
    }

    /// Nil until `identity()` has loaded it.
    var secret: Data? { flags { cachedSecret } }

    /// Where the histories, pictures and app icons are: in the app group's folder, which macOS 15 and later keep
    /// other programs out of until the user lets them in. A build without the team's signature has no such folder
    /// and stays, like 1.x, in Application Support.
    static let folder: URL = {
        let old = URL.applicationSupportDirectory.appending(path: "AndroMac", directoryHint: .isDirectory)
        guard !DemoMode.isOn, let task = SecTaskCreateFromSelf(nil),
              let groups = SecTaskCopyValueForEntitlement(task, "com.apple.security.application-groups" as CFString, nil) as? [String],
              groups.contains(PhoneSnapshot.group),
              let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: PhoneSnapshot.group)
        else { return old }
        let folder = container.appending(path: "Library/Application Support/AndroMac", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // A rename, and only where nothing is yet, so it can be cut short or come twice. scrcpy stays: it is no secret.
        for name in ["history.json", "clipboard.json", "files.json", "images", "wallpapers", "icons"] {
            try? FileManager.default.moveItem(at: old.appending(path: name), to: folder.appending(path: name))
        }
        return folder
    }()

    // MARK: the other edition
    //
    // See `SettingsHandover`.

#if APPSTORE
    private static let edition = "appstore"
#else
    private static let edition = "github"
#endif
    private static let handover = folder.appending(path: "settings.plist")

    /// At launch, before anything reads a setting.
    static func takeOver() {
        guard !DemoMode.isOn, let id = Bundle.main.bundleIdentifier else { return }
        let now = UserDefaults.standard.persistentDomain(forName: id) ?? [:]
        guard let settings = SettingsHandover.read(handover, for: edition, now: now) else { return }
        UserDefaults.standard.setPersistentDomain(settings, forName: id)
        Journal.note("took over the settings of the other edition")
    }

    /// When a phone comes or goes, and at quit.
    static func handOver() {
        guard !DemoMode.isOn, let id = Bundle.main.bundleIdentifier,
              let settings = UserDefaults.standard.persistentDomain(forName: id) else { return }
        if SettingsHandover.hasPhone(settings) { UserDefaults.standard.set(true, forKey: SettingsHandover.hadPhone) }
        try? SettingsHandover.write(settings, edition: edition, to: handover)
    }

    // MARK: writing
    //
    // Every setting goes out through these two. A demo instance (ANDROMAC_DEMO=1) shares this
    // machine's preferences domain with the real app — the screenshots it seeds must not cost the
    // user a pairing or flip a setting behind their back — so in that mode nothing is written at
    // all and the values live only in this process.

    private func write(_ value: Any?, _ key: String) {
        guard !DemoMode.isOn else { return }
        defaults.set(value, forKey: key)
    }

    private func forget(_ key: String) {
        guard !DemoMode.isOn else { return }
        defaults.removeObject(forKey: key)
    }

    // MARK: paired phones

    /// Every trusted phone, keyed by its static public key (see `PairedDevice`).
    ///
    /// Stored as one JSON blob rather than a spray of defaults keys: the list is short, it is always
    /// read and written whole, and a single key makes the migration below a single decision.
    var pairedDevices: [PairedDevice] {
        get {
            lock.lock(); defer { lock.unlock() }
            if let cachedDevices { return cachedDevices }
            // A demo instance never reads the real list either: the screenshots show invented
            // devices, and the machine's own pairings are none of their business.
            let (devices, changed) = DemoMode.isOn ? ([], false) : loadDevices()
            cachedDevices = devices
            if changed { Task { @MainActor in savePairedDevices() } }
            return devices
        }
        set {
            let others = lock.withLock {
                defer { cachedDevices = newValue }
                return cachedDevices?.map(\.id) != newValue.map(\.id)
            }
            // Store is not an ObservableObject — it is read from the network actor as well as the
            // UI — so the views that show this list learn about a change through AppState. Without
            // this a per-device switch wrote its new value to disk and then redrew from the old
            // in-memory copy, which looked exactly like a switch that does not move.
            Task { @MainActor in
                savePairedDevices()
                if others { Self.handOver() }
                AppState.shared.pairedDevicesChanged += 1
            }
        }
    }

    /// The list as it is now, on disk. Also at quit, for a change made a moment before.
    @MainActor func savePairedDevices() {
        guard let devices = lock.withLock({ cachedDevices }) else { return }
        write(try? JSONEncoder().encode(devices), "pairedDevices")
        // The one phone of 1.x, now in the list.
        if defaults.object(forKey: "peerKey") != nil { forget("peerKey") }
        if defaults.object(forKey: "peerName") != nil { forget("peerName") }
    }

    /// Phones that were disconnected when this Mac last ran, once.
    private var pausedBefore: [String] = []
    func takePausedBefore() -> [String] {
        _ = pairedDevices
        lock.lock()
        defer { lock.unlock(); pausedBefore = [] }
        return pausedBefore
    }

    /// Reads the list, migrating the old single-phone keys on first run after the update.
    ///
    /// The v1 layout was one `peerKey` + one `peerName`. Anyone upgrading has a working pairing in
    /// those two defaults, and losing it would mean re-pairing by hand for no reason, so the first
    /// read folds them into a one-element list and removes the old keys. `pairedAt` is unknown for
    /// a migrated device, so it gets `.distantPast` — it sorts oldest, which is true.
    private func loadDevices() -> (devices: [PairedDevice], changed: Bool) {
        var (devices, changed) = PairedDevice.load(
            stored: defaults.data(forKey: "pairedDevices"),
            legacyKey: defaults.data(forKey: "peerKey"),
            legacyName: defaults.string(forKey: "peerName") ?? ""
        )
        if changed { Journal.note("migrated the single paired phone into the device list") }
        // A Disconnect lasts until this Mac or the app starts again.
        if devices.contains(where: \.paused) {
            pausedBefore = devices.filter(\.paused).map(\.id)
            for i in devices.indices { devices[i].paused = false }
            changed = true
        }
        return (devices, changed)
    }

    func device(forKey key: Data) -> PairedDevice? {
        pairedDevices.first { $0.key == key }
    }

    func device(id: String) -> PairedDevice? {
        pairedDevices.first { $0.id == id }
    }

    /// Held across every read-modify-write of the list. `lock` only guards one get or one set, so
    /// the Server's `lastSeen` write could otherwise land between the UI's read and write of
    /// `paused` and quietly let a disconnected phone back in.
    private let mutation = NSLock()

    /// Add a newly paired device, or refresh the name of one we already trust.
    func remember(_ device: PairedDevice) {
        mutation.lock(); defer { mutation.unlock() }
        var devices = pairedDevices
        if let index = devices.firstIndex(where: { $0.key == device.key }) {
            devices[index].name = device.name
            devices[index].proven = false       // paired anew, so it may not have the secret any more
        } else {
            devices.append(device)
        }
        pairedDevices = devices
    }

    /// Apply a change to one device in place. No-op if it is not paired.
    func updateDevice(id: String, _ change: (inout PairedDevice) -> Void) {
        mutation.lock(); defer { mutation.unlock() }
        var devices = pairedDevices
        guard let index = devices.firstIndex(where: { $0.id == id }) else { return }
        change(&devices[index])
        pairedDevices = devices
    }

    var isPaired: Bool { !pairedDevices.isEmpty }

    /// Forget one phone. The others stay.
    func unpair(id: String) {
        mutation.withLock { pairedDevices = pairedDevices.filter { $0.id != id } }
        forget("alerts." + id)
    }

    func unpairAll() {
        // A concurrent lastSeen update must not write the old list back after Forget All.
        let gone = mutation.withLock {
            defer { pairedDevices = [] }
            return pairedDevices
        }
        for device in gone { forget("alerts." + device.id) }
    }

    // MARK: user toggles

    private func flag(_ key: String, default def: Bool) -> Bool {
        defaults.object(forKey: key) as? Bool ?? def
    }

    /// With a second phone paired each keeps its own switches: one must not silence the other here.
    var sharesSettings: Bool { pairedDevices.count == 1 }

    var sharedSettings: [SharedSetting: SettingState] {
        Dictionary(uniqueKeysWithValues: SharedSetting.allCases.compactMap { setting in
            // This Mac cannot offer it, so it has no say in it either.
            if setting == .remote, #unavailable(macOS 14.5) { return nil }
            return (setting, state(of: setting))
        })
    }

    private func key(_ setting: SharedSetting) -> String {
        switch setting {
        case .files: "fileTransfer"
        case .remote: "remoteAccess"
        default: "sync" + setting.rawValue.capitalized
        }
    }

    /// How this Mac shows that phone's notifications: "history", "silent" or "off". One phone alone has the app's own settings.
    func alerts(from deviceID: String) -> String? {
        pairedDevices.count > 1 ? defaults.string(forKey: "alerts." + deviceID) : nil
    }

    private func state(of setting: SharedSetting) -> SettingState {
        let on = flag(key(setting), default: setting.byDefault)
        // Turned on before the phone had a switch for it: that was by hand too.
        return SettingState(on: on, changed: defaults.object(forKey: key(setting) + "Changed") as? Int64 ?? (setting == .remote && on ? 1 : 0))
    }

    /// Through `SharedSettings`, which also applies the change and tells the phone.
    func set(_ state: SettingState, for setting: SharedSetting) {
        write(state.on, key(setting))
        write(state.changed, key(setting) + "Changed")
    }

    // By their own keys and not through `state(of:)`: the clipboard's is read twice a second.
    var syncBattery: Bool { flag("syncBattery", default: true) }
    var syncClipboard: Bool { flag("syncClipboard", default: true) }
    /// Send automatically to the phone whenever something is copied on the Mac. When off, the
    /// clipboard flows only from the phone to the Mac; sending manually from the history still works.
    var clipboardAutoSend: Bool {
        get { flag("clipboardAutoSend", default: true) }
        set { write(newValue, "clipboardAutoSend") }
    }
    /// Never send a clipboard a password manager marked as concealed. The counterpart of the
    /// phone's `clipboardSkipSensitive` (`ClipDescription.EXTRA_IS_SENSITIVE`); PROTOCOL §5 promises
    /// the behaviour on both sides. On by default, and it applies to manual sends too.
    var clipboardSkipSensitive: Bool {
        get { flag("clipboardSkipSensitive", default: true) }
        set { write(newValue, "clipboardSkipSensitive") }
    }

    var syncNotifications: Bool { flag("syncNotifications", default: true) }

    var syncMedia: Bool { flag("syncMedia", default: true) }

    var liveInMenuBar: Bool {
        get { flag("liveInMenuBar", default: true) }
        set { write(newValue, "liveInMenuBar") }
    }

    var liveMusic: Bool {
        get { flag("liveMusic", default: true) }
        set { write(newValue, "liveMusic") }
    }

    /// The apps last opened from this Mac, newest first, as [package, name] by phone.
    var recentApps: [String: [[String]]] {
        get { defaults.dictionary(forKey: "recentApps") as? [String: [[String]]] ?? [:] }
        set { write(newValue, "recentApps") }
    }

    var liveApps: [String: String] {
        get { defaults.dictionary(forKey: "liveApps") as? [String: String] ?? [:] }
        set { write(newValue, "liveApps") }
    }

    var liveOff: Set<String> {
        get { Set(defaults.stringArray(forKey: "liveOff") ?? []) }
        set { write(Array(newValue), "liveOff") }
    }

    /// A link shared from the phone's share sheet opens in the browser, besides being copied.
    var openSharedLinks: Bool {
        get { flag("openSharedLinks", default: true) }
        set { write(newValue, "openSharedLinks") }
    }

    /// Off until asked for: it keeps a plugged-in Mac from sleeping by itself.
    var stayAwake: Bool {
        get { flag("stayAwake", default: false) }
        set { write(newValue, "stayAwake") }
    }

    /// Off until asked for: reaching this Mac from another network without a VPN. See `RemoteAccess`.
    var remoteAccess: Bool { flag("remoteAccess", default: false) }

    /// Do Not Disturb shared with the phones, and who turned it on where. See `DoNotDisturb`.
    var shareFocus: Bool {
        get { flag("shareFocus", default: false) }
        set { write(newValue, "shareFocus") }
    }
    var focusSync: FocusSync {
        get { defaults.data(forKey: "focusSync").flatMap { try? JSONDecoder().decode(FocusSync.self, from: $0) } ?? FocusSync() }
        set { write(try? JSONEncoder().encode(newValue), "focusSync") }
    }

    /// Silence the phones while an app on this Mac uses a microphone. See `MeetingQuiet`.
    var quietInMeetings: Bool {
        get { flag("quietInMeetings", default: false) }
        set { write(newValue, "quietInMeetings") }
    }

    /// The ringer each phone had before `MeetingQuiet` silenced it, until it is put back.
    var ringerBefore: [String: String] {
        get { defaults.dictionary(forKey: "ringerBefore") as? [String: String] ?? [:] }
        set { write(newValue, "ringerBefore") }
    }

    /// Paired phones may change this Mac's volume and turn its display off (PROTOCOL §5 `mac_control`).
    var macControl: Bool {
        get { flag("macControl", default: true) }
        set { write(newValue, "macControl") }
    }

    /// Paired phones may also move the pointer and type. Off until someone turns it on at the Mac.
    var macPointer: Bool {
        get { flag("macPointer", default: false) }
        set { write(newValue, "macPointer") }
    }

    /// Receive files from the phone (PROTOCOL §5 `file_offer`). Off → every offer is rejected
    /// with `disabled` before the user is asked.
    var fileTransfer: Bool { flag("fileTransfer", default: true) }

    /// Skip the consent window. On by default. Only the pinned phone can reach the offer, so this trusts one
    /// device, not the network.
    var fileAutoAccept: Bool {
        get { flag("fileAutoAccept", default: true) }
        set { write(newValue, "fileAutoAccept") }
    }

    /// Show a notification on the Mac when the phone drops to `lowBatteryThreshold`.
    var lowBatteryAlert: Bool {
        get { flag("lowBatteryAlert", default: true) }
        set { write(newValue, "lowBatteryAlert") }
    }

    /// Percent at or below which the low-battery alert fires. Clamped on read so a hand-edited
    /// default cannot silence the alert (0) or make it fire on every message (100).
    var lowBatteryThreshold: Int {
        get { min(50, max(5, defaults.object(forKey: "lowBatteryThreshold") as? Int ?? 20)) }
        set { write(min(50, max(5, newValue)), "lowBatteryThreshold") }
    }

    /// Apps whose notifications reach the Mac without a banner, and apps left out of the history,
    /// by package. The two are separate on purpose: a muted app's notifications still land in the
    /// history. Read once by `AppModes`, which owns the live copy.
    var bannerOffApps: Set<String> {
        get { Set(defaults.stringArray(forKey: "bannerOffApps") ?? []) }
        set { write(newValue.sorted(), "bannerOffApps") }
    }
    /// Apps muted for a while (package → end, seconds since 1970) and apps delivered quietly.
    var mutedApps: [String: Double] {
        get { defaults.dictionary(forKey: "mutedApps") as? [String: Double] ?? [:] }
        set { write(newValue, "mutedApps") }
    }
    var quietApps: Set<String> {
        get { Set(defaults.stringArray(forKey: "quietApps") ?? []) }
        set { write(newValue.sorted(), "quietApps") }
    }
    /// Sounds of single apps, by package (`AlertSound.name(for:)`).
    var appSounds: [String: String] {
        get { defaults.dictionary(forKey: "appSounds") as? [String: String] ?? [:] }
        set { write(newValue, "appSounds") }
    }
    var historyOffApps: Set<String> {
        get { Set(defaults.stringArray(forKey: "historyOffApps") ?? []) }
        set { write(newValue.sorted(), "historyOffApps") }
    }

    var quietWhileInUse: Bool {
        get { flag("quietWhileInUse", default: false) }
        set { write(newValue, "quietWhileInUse") }
    }

    /// Whether a mirrored notification plays the system sound. `silent` ones never do.
    var notificationSound: Bool {
        get { flag("notificationSound", default: true) }
        set { write(newValue, "notificationSound") }
    }

    /// Each phone app's notifications under its own name (AppBanners). Off at first: macOS asks once for each app.
    var ownNames: Bool {
        get { flag("ownNames", default: false) }
        set { write(newValue, "ownNames") }
    }

    /// A sentence for each closed stack in the window (NotificationSummaries). Off at first: it can be wrong.
    var summaries: Bool {
        get { flag("summaries", default: false) }
        set { write(newValue, "summaries") }
    }

    /// Every action under the banner's Options menu, instead of the likeliest one as its button.
    var bannerMenu: Bool {
        get { flag("bannerMenu", default: false) }
        set { write(newValue, "bannerMenu") }
    }

    /// The sound's file name; empty is the system's own.
    var alertSound: String {
        get { defaults.string(forKey: "alertSound") ?? "" }
        set { write(newValue, "alertSound") }
    }

    /// When opening the phone's screen asks for Touch ID or the password.
    var mirrorCheck: Scrcpy.Check {
        get { defaults.string(forKey: "mirrorCheck").flatMap(Scrcpy.Check.init) ?? .afterBreak }
        set { write(newValue.rawValue, "mirrorCheck") }
    }

    /// Launch at login. The system is the single source of truth: had we mirrored it into
    /// UserDefaults, the UI would lie once the user turned it off in System Settings.
    var launchAtLogin: Bool { SMAppService.mainApp.status == .enabled }

    /// A method rather than a setter: registration can throw (unsigned copy, quarantine) and that
    /// has to be surfaced to the user. Returns the error, `nil` = success.
    @discardableResult
    func setLaunchAtLogin(_ enabled: Bool) -> Error? {
        // A demo build must not register itself as the user's login item.
        guard !DemoMode.isOn else { return nil }
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            return nil
        } catch {
            Journal.note("could not set launch at login — \(Journal.why(error))")
            return error
        }
    }

    /// Show the phone's battery percentage as text in the menu bar.
    var showBatteryInMenuBar: Bool {
        get { flag("showBatteryInMenuBar", default: true) }
        set { write(newValue, "showBatteryInMenuBar") }
    }

    /// The welcome window has had its one automatic showing (`OnboardingWindow.showOnFirstLaunch`).
    /// Settings → General reopens it by hand.
    var onboardingDone: Bool {
        get { flag("onboardingDone", default: false) }
        set { write(newValue, "onboardingDone") }
    }

    /// The release whose highlights were shown (`WhatsNewWindow`).
    var whatsNewSeen: String {
        get { defaults.string(forKey: "whatsNewSeen") ?? "" }
        set { write(newValue, "whatsNewSeen") }
    }

    /// Ask the phone for its clipboard when the panel opens. Default ON: it is the only way a copy
    /// made on the phone reaches the Mac without the user tapping something there, and the phone
    /// still answers only when it is unlocked and allowed to (see `ClipboardBridge` on Android).
    var clipboardPull: Bool {
        get { flag("clipboardPull", default: true) }
        set { write(newValue, "clipboardPull") }
    }

    /// The video codecs of each phone, after the Android version they were read on.
    var phoneCodecs: [String: [String]] {
        get { defaults.dictionary(forKey: "phoneCodecs") as? [String: [String]] ?? [:] }
        set { write(newValue, "phoneCodecs") }
    }

    // MARK: updates

    /// Default ON. One request to api.github.com at launch and when the panel opens,
    /// at most once a day (`UpdateCheck.swift`).
    ///
    /// It was opt-in until 1.0. An app distributed outside the App Store has no other way to tell
    /// its user that a fix exists, and a stale build of something that holds a long-lived key on
    /// the local network is the worse trade. One switch in Settings turns it off.
    var updateCheck: Bool {
        get { flag("updateCheck", default: true) }
        set { write(newValue, "updateCheck") }
    }

    /// Days between two checks: 1, 7 or 30.
    var updateDays: Int {
        get { defaults.object(forKey: "updateDays") as? Int ?? 1 }
        set { write(newValue, "updateDays") }
    }

    /// The release the user chose to skip, so the launch prompt asks once per release, not daily.
    var updateSkipped: String {
        get { defaults.string(forKey: "updateSkipped") ?? "" }
        set { write(newValue, "updateSkipped") }
    }

    var updateLastCheck: Date? {
        get { defaults.object(forKey: "updateLastCheck") as? Date }
        set { write(newValue, "updateLastCheck") }
    }

    /// Default ON: a newer build is downloaded, verified and installed once nothing is running.
    var updateAutoInstall: Bool {
        get { flag("updateAutoInstall", default: true) }
        set { write(newValue, "updateAutoInstall") }
    }

    /// Follow every build pushed to main (the nightlies), not only stable ones. Off by default,
    /// on for a copy installed from the andromac@beta cask.
    var updateBeta: Bool {
        get { flag("updateBeta", default: UpdateCheck.fromBetaCask) }
        set { write(newValue, "updateBeta") }
    }

    /// The release an install last quit for, and the build that was running then
    /// (`label` + "\n" + `CFBundleVersion`). If the next launch is still that build, the install
    /// did not take, and the automatic install does not try the same release again.
    var updateAttempt: String {
        get { defaults.string(forKey: "updateAttempt") ?? "" }
        set { write(newValue, "updateAttempt") }
    }

    /// The build that ran last, so the first launch after an update can say it happened.
    var updateLastRun: String {
        get { defaults.string(forKey: "updateLastRun") ?? "" }
        set { write(newValue, "updateLastRun") }
    }

    /// The newest release the last check found, as (version, commit, page URL), or nil when up to date.
    /// Persisted so the panel can show it after a relaunch without another request.
    /// The release being installed, with its notes: the build it becomes shows them (`UpdateCheck.news`).
    var updateNews: Release? {
        get {
            guard let d = defaults.dictionary(forKey: "updateNews"), let version = AppVersion.find(in: d["version"] as? String ?? ""),
                  let url = URL(string: d["url"] as? String ?? "") else { return nil }
            return Release(version: version, commit: nil, url: url, build: d["build"] as? Int,
                           prerelease: d["prerelease"] as? Bool ?? false, body: d["body"] as? String ?? "")
        }
        set {
            var d: [String: Any] = [:]
            if let r = newValue {
                d = ["version": r.version.description, "url": r.url.absoluteString, "prerelease": r.prerelease, "body": r.body]
                d["build"] = r.build
            }
            write(newValue == nil ? nil : d, "updateNews")
        }
    }

    var updateFound: (version: String, commit: String?, url: String)? {
        get {
            guard let v = defaults.string(forKey: "updateFoundVersion"),
                  let u = defaults.string(forKey: "updateFoundURL") else { return nil }
            return (v, defaults.string(forKey: "updateFoundCommit"), u)
        }
        set {
            write(newValue?.version, "updateFoundVersion")
            write(newValue?.commit, "updateFoundCommit")
            write(newValue?.url, "updateFoundURL")
        }
    }

    /// The name in System Settings, from the system itself: `Host.current()` asks the network too.
    static var computerName: String? { SCDynamicStoreCopyComputerName(nil, nil) as String? }

    /// Asked once: it does not change while the app runs.
    /// A demo instance never shows the real computer's name in a screenshot.
    private static let hostName = DemoMode.isOn ? "MacBook Pro" : (computerName ?? "Mac")

    var deviceName: String {
        get { DemoMode.isOn ? Self.hostName : defaults.string(forKey: "deviceName") ?? Self.hostName }
        set { write(newValue, "deviceName") }
    }

    // MARK: reset

    /// Settings → General → Reset AndroMac. Erases the paired phones, both histories and the
    /// pictures, the app icons, every setting, launch at login and the identity key; the caller
    /// relaunches. The Server goes first so nothing writes behind the wipe, and the key is gone
    /// before quitting, so the flush on quit (`historyKey` nil) writes nothing back.
    /// A demo shares the real preferences domain, Keychain and Application Support: in-memory only.
    @MainActor
    func resetEverything() async {
        await Server.shared.stop()
        ScreenMirror.shared.stopAll()
#if !APPSTORE
        Updater.shared.cancelWaiting()
#endif
        unpairAll()
        NotificationHistory.shared.clear()
        ClipboardHistory.shared.clear()
        FileHistory.shared.clear()
        IconCache.shared.clear()
        await AppBanners.shared.clear()
        await PhoneApps.shared.clear()
        AppModes.shared.clear()
        guard !DemoMode.isOn else { return }

        for folder in [Self.folder, URL.applicationSupportDirectory.appending(path: "AndroMac")] {
            try? FileManager.default.removeItem(at: folder)
        }
        Journal.clear()
        forgetIdentity()
        if [.enabled, .requiresApproval].contains(SMAppService.mainApp.status) {
            try? await SMAppService.mainApp.unregister()
        }
        // The 1.0 domain too: nothing reads it any more, but a reset leaves nothing behind.
        for domain in Set([Bundle.main.bundleIdentifier, "dev.andromac"].compactMap { $0 }) {
            defaults.removePersistentDomain(forName: domain)
        }
    }

    /// Deletes the identity key from the Keychain and forgets the cached one. The next
    /// `identity()` generates a new key, which every phone sees as a new Mac.
    func forgetIdentity() {
        guard !DemoMode.isOn else { flags { cachedKey = nil }; return }
        keychainLock.lock(); defer { keychainLock.unlock() }
        for query in [keychainAccount, secretAccount].flatMap({ [baseQuery($0), protectedQuery($0)] }) {
            let status = SecItemDelete(query as CFDictionary)   // every matching item
            if ![errSecSuccess, errSecItemNotFound, errSecMissingEntitlement].contains(status) {
                Journal.note("Keychain delete failed (\(status))")
            }
        }
        flags { cachedKey = nil; cachedSecret = nil; deniedFlag = false; lockedFlag = false }
    }

    // MARK: Keychain

    private func baseQuery(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account,
        ]
    }

    /// The data protection keychain. It goes by the team that signed the app, so it never asks,
    /// not even after an update. Only a build with a provisioning profile may use it (build.sh);
    /// any other gets `errSecMissingEntitlement` and stays with the login keychain, which asks
    /// again for every new build that Apple's certificate does not vouch for.
    private func protectedQuery(_ account: String) -> [String: Any] {
        baseQuery(account).merging([kSecUseDataProtectionKeychain as String: true]) { $1 }
    }

    private enum KeychainResult {
        case found(Data)
        case missing            // never written -> generating a new key is correct
        case locked             // Keychain locked -> ephemeral key, but DO NOT CACHE it
        case denied             // the user refused -> warn persistently
    }

    private func keychainRead(_ account: String) -> KeychainResult {
        let protected = keychainRead(protectedQuery(account))
        // Any answer but "not there" is the answer: a new key over a failed read would unpair every phone.
        guard case .missing = protected else { return protected }
        let login = keychainRead(baseQuery(account))
        // The last time it asks: from here on the key is read from the other keychain. The old
        // copy stays for a version from before the move.
        if case .found(let data) = login { _ = keychainAdd(data, to: protectedQuery(account)) }
        return login
    }

    private func keychainRead(_ base: [String: Any]) -> KeychainResult {
        var query = base
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &out)

        switch status {
        case errSecSuccess:
            return (out as? Data).map(KeychainResult.found) ?? .missing
        case errSecItemNotFound, errSecMissingEntitlement:
            return .missing
        case errSecInteractionNotAllowed:
            // A locked Keychain is temporary; treating it as a permanent refusal would break the pairing.
            return .locked
        default:
            // errSecUserCanceled, errSecAuthFailed, errSecInteractionNotAllowed…
            Journal.note("Keychain read error (\(status))")
            return .denied
        }
    }

    private func keychainAdd(_ data: Data, to base: [String: Any]) -> OSStatus {
        var query = base
        SecItemDelete(query as CFDictionary)
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(query as CFDictionary, nil)
    }

    /// What `Scrcpy.install` returned for the copy the user downloaded. Never from the login keychain where
    /// the other one works: any program can put an item there, and `keychainRead(_ account:)` would take it over.
    nonisolated static var scrcpyReceipt: String? {
        get {
            guard !DemoMode.isOn, case .found(let data) = shared.keychainRead(shared.receiptQuery) else { return nil }
            return String(decoding: data, as: UTF8.self)
        }
        set { if let newValue { shared.keychainWrite(Data(newValue.utf8), "scrcpy-receipt") } }
    }

    private var receiptQuery: [String: Any] {
        let protected = protectedQuery("scrcpy-receipt")
        return SecItemCopyMatching(protected as CFDictionary, nil) == errSecMissingEntitlement ? baseQuery("scrcpy-receipt") : protected
    }

    private func keychainWrite(_ data: Data, _ account: String) {
        var status = keychainAdd(data, to: protectedQuery(account))
        if status == errSecMissingEntitlement { status = keychainAdd(data, to: baseQuery(account)) }
        if status != errSecSuccess {
            Journal.note("Keychain write failed (\(status))")
        }
    }
}
