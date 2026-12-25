# Security policy

AndroMac pairs two devices with a Noise-KK-style handshake over P-256 and ML-KEM-1024 and carries
every application message inside AES-256-GCM. A flaw in that path is the one class of bug that can
expose a user's notifications, clipboard or identity key, so it is handled privately.

## Supported versions

| Version | Supported |
|---|---|
| The latest build of the current version (the `v<VERSION>` release) | Yes |
| Anything older | No |

Fixes ship in the next nightly build and the next stable release. There are no backports to older versions.

## Reporting a vulnerability

Use GitHub's private vulnerability reporting:
[Report a vulnerability](https://github.com/anilmetin0/AndroMac/security/advisories/new)
(Security → Advisories → Report a vulnerability on the repository).

There is no email address for this on purpose. Private advisories keep the report, the discussion
and the fix in one place, and let you be credited when it is published.

Do not open a public issue, a discussion or a pull request for a vulnerability before it has been
fixed and released.

### What to include

- Which side is affected, Android or macOS, and the version, shown in both apps as
  `1.0.0 (12 · abc1234)`.
- What an attacker has to be able to do first: be on the same Wi-Fi network, hold the phone,
  control a paired Mac, run code on either device.
- Steps to reproduce, or a proof of concept. A failing case for `scripts/verify-crypto.sh` or
  `scripts/verify-handshake.sh` is the most useful form a protocol report can take.
- The impact you believe it has.

### What to expect

| Step | Target |
|---|---|
| Acknowledgement of your report | 5 days |
| First assessment, accepted or not | 14 days |
| Fix released for an accepted report | 90 days |
| Public advisory | With the fix, or at 90 days |

This is a spare-time project with no security team behind it, so treat those as targets. If a
report is still unfixed at 90 days, publishing it is your call and there will be no complaint
about it.

## Scope

In scope:

- The protocol. The handshake, key agreement, key derivation, framing, nonce handling, replay
  protection, and the length and type limits the receiver enforces. See
  [docs/PROTOCOL.md](PROTOCOL.md).
- Pairing and trust. The SAS comparison, key pinning, anything that would let a third device be
  pinned without the user seeing it, take over an established session, or downgrade a pinned key
  back to first contact.
- Storage. The identity key in the macOS Keychain and in the Android Keystore, the pinned peer
  key, and the notification and clipboard histories on the Mac.
- Data leaving a device. Anything that sends content the user asked to keep local: an app set
  to Nothing, a title or text from an app set to App name only, a clipboard flagged sensitive.
- The build and release path. The workflow in `.github/workflows/build.yml`,
  `scripts/setup-android-signing.sh` and `scripts/setup-macos-signing.sh`.

Out of scope:

- An attacker who already has code execution, root or physical unlocked access to either device.
- Denial of service on the local network. Anyone on your Wi-Fi can already flood it, and the
  design accepts a dropped connection as normal, since it reconnects on a backoff ladder.
- Traffic analysis that reveals that two devices are talking, or roughly how often. The frame
  length is visible on the wire by design.
- What a device you paired may do by design. The switches the two apps share (notifications, clipboard,
  media, live activities, battery, files, access from other networks) follow the last change on either side, so a paired Mac can turn one back on
  that you turned off on the phone, and the other way round. The switch shows it. Forget a device you no
  longer trust.
- Findings from an automated scanner with no demonstrated impact.

## Design notes a report should account for

- Both sides implement the same crypto independently, CryptoKit on macOS and JCE on Android, where
  ML-KEM comes from Bouncy Castle.
  `scripts/verify-crypto.sh` compares them vector by vector and `scripts/verify-handshake.sh`
  runs the real session code over loopback. Run both before concluding that one side is wrong.
- The Android identity key is stored wrapped, with an AES-256-GCM key that cannot leave the
  Android Keystore, but it is unwrapped into process memory for the key exchange. That is the
  known ceiling of doing P-256 in software outside the keystore, and it is documented
  here so it does not count as a finding on its own. A way to reach that memory from another app
  is a finding.
- ML-KEM needs macOS 26 on the Mac. With macOS 14 and 15 the key exchange is P-256 alone. A Mac that
  has used ML-KEM once is refused without it, and getting around that is a finding.
- With ML-KEM, the two devices also prove a shared 256-bit secret from their second connection on
  ([PROTOCOL.md](PROTOCOL.md) §2), so a static P-256 key alone no longer proves who somebody is.
  Getting past the Mac without it, other than through a pairing the user approves, is a finding.
- What the Mac keeps (histories, pictures, wallpapers, the list of files) is sealed with AES-256-GCM under a
  key from 32 random bytes in the Keychain. App icons are not sealed. In a build signed by the team all of it
  is in the app group's folder, which macOS 15 and later close to other programs until the user allows it.
- macOS keeps its own copy of the notifications it shows, as it does for every app. Since macOS 15 a program
  needs Full Disk Access to read that one.
- If the Android Keystore refuses to wrap the key, which some devices do, the key is stored
  unwrapped in the app's private storage, so the phone can still pair.
- The phone's PIN, password or pattern, saved only if the user turns on unlocking from the Mac, is in the data protection
  keychain behind `.userPresence`, on this Mac only. It is sent over adb, only
  through USB or adb's own TLS, after the phone has shown a one-time value that went to it over the
  AndroMac session (`adb_proof` in [PROTOCOL.md](PROTOCOL.md)). Over Wi-Fi the phone also has to
  report that its unencrypted `adb tcpip` port is off, and checks port 5555 itself before it shows the
  value. An `adb tcpip` on another port is only caught by the report, which somebody on the same network
  could forge. The phone locks again when the window closes,
  somebody touches it or the connection breaks. Getting the PIN sent to any other
  device is a finding, and so is getting its screen opened here: over Wi-Fi the phone shows the same kind of
  value before a window opens. adb is taken from Homebrew or the Android SDK only when Google has signed it,
  and a downloaded scrcpy only when its receipt matches the one in the Keychain. Anyone who can pass the Mac's Touch ID or password prompt can use it, by design.
- With **Show each app under its own name** on, a small helper app per phone app shows its notifications. A
  click or an answer comes back with a sealed, single-use ticket, so a program cannot make one up. One that
  already runs as the same user could take a ticket from a helper it has replaced; the list of used tickets
  starts empty after a restart. The setting is off by default.
- The Bonjour TXT record carries no key material, only a device name and the protocol version.
  The pin decision is made only from the key proven during the handshake.
