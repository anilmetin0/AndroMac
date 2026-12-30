# AndroMac wire protocol v3

This document is the reference for the protocol. The Android and macOS apps are both written
against it.

## 1. Discovery

- macOS is the server. It advertises an `_andromac._tcp` Bonjour service. The first listener
  takes a port the OS assigns; every later one, after a relaunch, a wake from sleep or a network
  change, asks for that same port again and takes a new one only if it is taken.
- TXT records: `n=<device name>`, `v=3`, and `s=<shape>`, one of the values of `shape` in `hello`, for
  the picture beside its name before pairing; nothing may depend on it. No key material: the Mac's
  static key is only sent inside the handshake (§2), so a Bonjour browse says no more than its name
  and what kind of Mac it is.
- Android is the client. It browses with `NsdManager`.
- For an already paired Mac, Android tries the optional manual IP or hostname first, then the
  last successful endpoint on the known LAN or when a VPN is active, then endpoints from
  `mac_addresses` (§5). After a knock it dials the address the knock came
  from first, and it tries IPv4 before IPv6. It retains these hints across failed attempts and checks the saved key on
  every dial. A manual address without a port uses the last announced port, or the last
  successful port when no announcement is available. An IPv6 literal with a port uses brackets.
- Bonjour remains available for initial pairing and as a fallback on the LAN. The first
  refusal from the cached endpoint can bring the browse forward, since the port may have changed.
  The browse stops after discovery and stays off while connected.
- Knock: whenever the Mac's listener becomes ready, after a wake and after the Mac moved to another network, it sends the ASCII payload
  `andromac-knock` to UDP port 47391 at the last address of every paired phone that is
  disconnected. Android accepts this
  wake hint from site-local addresses, shared IPv4 space (100.64.0.0/10), and IPv6 ULA (fc00::/7).
  The same 10 s rate limit applies. Away from the network the Mac was last reached on, with no
  VPN up and no way in from outside (§7), the phone does not retry on a timer; it waits for a network change, a knock, or the app
  being opened.
  The knock is never answered and cannot authenticate a peer.
  After a click on Connect the Mac also sends a call that ends a Disconnect (§5) on the phone:
  `andromac-connect`, the time in ms (8 bytes, big-endian), then 32 bytes of HKDF-SHA256 with that time as
  salt, the pair's secret (§2) as input and `AndroMac connect` as info. The phone takes it only from a time
  within ten minutes of its own and later than the last call. A forged knock costs a single dial, and the
  phone still checks the saved key.

Sync traffic stays between the devices over the LAN or the user's own VPN, or goes through iroh when
the user turned that on (§7). The Mac's inbound
source filter still applies (§3). Update checks and downloads use GitHub or Homebrew as before.

## 2. Handshake

Noise-KK-like, over NIST P-256. Every device has a long-term (static) P-256 key pair.
`A` = initiator (Android), `B` = responder (macOS).

Keys are sent as 65 bytes in X9.62 uncompressed form (`0x04 || X || Y`).

Only the ephemeral keys travel in the clear. Each static key is sent encrypted, and the phone's
only after the Mac has proven to be the pinned one, so a passive listener sees two random
per-session keys and nothing else, and a stranger answering on the port never learns the
phone's identity key.

```
1. A -> B : [1 byte proto=3][65 byte e_pub_A]                                    (66 bytes)

h1     = SHA256( "AndroMac/v3" || e_pub_A || e_pub_B )
dh1    = ECDH(e_A, e_B)                                    # forward secrecy
k_ee   = HKDF( salt = h1, ikm = dh1, info = "AndroMac/v3 ee", 32 )
n_B    = 32 random bytes (kept secret by B for now)
c_B    = SHA256( "AndroMac/commit" || n_B )                 # B commits to n_B before it sees n_A
ct_B   = AES-GCM( k_ee, nonce=0, s_pub_B || c_B )          # 65 + 32 + 16 tag = 113 bytes

2. B -> A : [1 byte proto=3][65 byte e_pub_B][113 byte ct_B]                     (179 bytes)

dh3    = ECDH(e_A, s_B)                                    # authenticates B
k_es   = HKDF( salt = h1, ikm = dh1 || dh3, info = "AndroMac/v3 es", 32 )
ct_A   = AES-GCM( k_es, nonce=0, s_pub_A )                 # 65 + 16 tag = 81 bytes

3. A -> B : [81 byte ct_A]
```

A opens `ct_B`, validates `s_pub_B` as a curve point and checks its pin at this point. If a key
is pinned and `s_pub_B` differs from it, A closes the connection before message 3, so the phone's
static key is never shown to a peer it does not trust. Only the holder of `s_B`'s private key can
open `ct_A`, so the guarantee also holds against an active peer.

A peer that presents any other `proto` byte is rejected ("unsupported protocol version"). The
`hello` message (§5) carries `proto: 3` with either handshake.

Both sides then compute:

```
dh2 = ECDH(s_A, e_B)      # authenticates A

transcript = SHA256( "AndroMac/v3" || e_pub_A || e_pub_B || ct_B || ct_A )
prk        = HKDF-Extract( salt = transcript, ikm = dh1 || dh2 || dh3 )
k_a2b      = HKDF-Expand( prk, "AndroMac a2b", 32 )
k_b2a      = HKDF-Expand( prk, "AndroMac b2a", 32 )
```

In the confirmation round each side encrypts `transcript` plus its own fresh 32-byte nonce with
its own direction key, then decrypts what the other side sent and checks it:

```
n_A = 32 random bytes
3b. A -> B : Frame( AES-GCM(k_a2b, nonce=0, transcript || n_A) )     # same flush as ct_A
4.  B -> A : Frame( AES-GCM(k_b2a, nonce=0, transcript || n_B) )
```

B checks that the first 32 bytes of message 3b equal `transcript`, and only then sends message 4.
A checks that the first 32 bytes of message 4 equal `transcript` and that
`SHA256("AndroMac/commit" || n_B) == c_B`, which proves B committed to this nonce in message 2.
If anything fails to decrypt, has the wrong length, or does not match, the connection is closed
immediately. This step catches a failed key agreement, an active MITM, and a responder that
tried to pick `n_B` after seeing `n_A`.

### With ML-KEM (handshake 4)

Somebody who records a session today could read it once a quantum computer breaks P-256. Since 2.0
the handshake therefore adds an ML-KEM-1024 exchange (FIPS 203) to `dh1`, and both have to fall. The Mac
needs macOS 26 for it, where CryptoKit has ML-KEM; the phone needs nothing. The steps are those above
with these differences:

```
1. A -> B : [1 byte proto=4][65 byte e_pub_A][1568 byte kem_pub_A]               (1634 bytes)
2. B -> A : [1 byte proto=4][65 byte e_pub_B][1568 byte ct_K][113 byte ct_B]     (1747 bytes)

(ct_K, kem) = ML-KEM-1024.Encapsulate( kem_pub_A )
dh1         = ECDH(e_A, e_B) || kem
```

- Wherever `e_pub_A` and `e_pub_B` enter a hash, `e_pub_A || kem_pub_A` and `e_pub_B || ct_K` do.
- `h1`, `transcript` and every HKDF use SHA-384, so `transcript` is 48 bytes, and the labels say
  `AndroMac/v4`. `c_B`, the SAS, the frames and their AES-256-GCM stay the same.
- `kem_pub_A` belongs to one connection, as `e_pub_A` does.

#### The shared secret

The static keys are P-256, so a quantum computer that exists at the time of a connection could work out a
private one from its public half and pose as that device. From the second connection on, both sides therefore
also prove a secret that no public key gives away:

```
secret = HKDF-SHA384( ikm = the Mac's own 32 random bytes, info = "AndroMac pair" || s_pub_A, 32 )
prk    = HKDF-Extract( salt = transcript, ikm = dh1 || dh2 || dh3 || secret )
```

- The Mac puts `secret` (Base64) into its `hello` in a session made with 4 whose keys did not contain it yet,
  never in one made with 3. The phone keeps it with the pinned key, wrapped by its Keystore, and uses it with that
  Mac from the next connection on. It is used only with a pinned Mac, so a first contact never has it.
- The phone does not say whether it used it. The Mac tries message 3b with it and then without.
- A phone whose message 3b opened with it is marked on the Mac. From then on its key alone is not enough: without
  the secret the handshake ends as a first contact, with a code to compare. That is also what a phone that has
  forgotten this Mac sees when it pairs again; approving it clears the mark.
- The Mac works the secret out anew each time and stores nothing per phone. A Mac that has lost its random bytes
  but not its key has to be forgotten on the phone and paired again.

Pairing itself rests on the code the user compares (§3), not on the strength of P-256.

The phone always dials with 4. A Mac that only knows 3 (macOS 14 and 15, AndroMac 1.x) closes the
connection instead of sending message 2, and the phone then dials that address again with 3. A timeout
does not count as such an answer. Someone in between could close the connection too, so:

- a Mac that has once completed 4 is never accepted with 3 again;
- a Mac capable of 4 says `"handshake":4` in its `hello`. In a session made with 3 the phone sends its own
  `hello` and nothing else until it has read the Mac's. If that says 4, the phone remembers it, closes the
  session and dials again with 4.

A Mac moved back to an older macOS has to be forgotten on the phone and paired again.

## 3. Trust (pairing, TOFU)

The SAS (Short Authentication String) is the 6 digits the user compares across the two screens. It
is bound to the session transcript (both ephemeral keys and both encrypted static keys, which also
covers B's commitment) and to both fresh nonces, so it is different on every connection attempt:

```
sas     = ( first 4 bytes of SHA256("AndroMac/SAS/v3" || transcript || n_A || n_B) as BE uint32 )
          mod 1_000_000
display = sas zero-padded to 6 digits
```

Both sides derive the code from the same attempt, so the two screens show the same digits, and a
retry produces a new code on both. What gets pinned is the peer's static public key, never the
code, so pairings made before v3 keep working.

v1 derived the code from the two static keys alone, and a code like that can be ground offline: an
active MITM on the LAN (a rogue Bonjour advertisement with the same name) holds one key pair toward
the phone and another toward the Mac, sees both real static keys in cleartext (v1 sent them in
message 1 and the TXT record), and keeps generating key pairs until the code on the phone's link
equals the code on the Mac's link. With 6 digits that is a birthday search of roughly a thousand key
generations, done before the user ever looks at the screens; the user then compares two matching
codes and pins the attacker. KDE Connect's 2025 advisory on its truncated verification codes
(CWE-222, the same class of flaw) is the concrete precedent. The v2+ construction is the Bluetooth
Numeric Comparison pattern: B must commit to `n_B` before it sees `n_A`, and A must reveal `n_A`
before it sees `n_B`, so neither side, and no one in the middle, can choose its input after all the
others are known. An attacker gets exactly one 1-in-a-million guess per attempt.

- On first contact both sides show the code and the user confirms on both. After confirmation
  each side pins the other side's static public key and name permanently.
- On later connections the incoming static public key must be byte-for-byte identical to a
  pinned one, otherwise the connection is rejected. Nothing is ever re-pinned silently.
- The phone dials one Mac at a time and pins its key; it keeps the keys of the other Macs it was
  paired with. A key of one of those is that Mac, whatever name it advertises: picked in the Pair
  list it connects without a code. The key in message 2 is only a claim; the phone changes its active
  Mac after the confirmation round has proven it. A key it has never pinned, under the active Mac's name, is a
  "key changed" warning, never a first contact, and "Pair again" there keeps the old entry. The Mac pins a set of
  phones, so that state does not exist there: an unknown key is an unknown device and gets the
  ordinary first-contact prompt (see the multi-device bullet below).
- With other Macs on the network, the phone dials the Mac advertising the paired name first. A
  mismatching key from a Mac that advertises a different name is somebody else's Mac: it is
  skipped for the rest of the network session, with no warning. Only a mismatch under the paired
  name is a "key changed". Pair always lists the Macs in view, and dials only the one picked.
- Which saved Mac is dialled: the active one, except on a network (address prefix and gateway)
  where the active one was not last reached and another saved Mac was. The phone then makes that
  one active. On the active Mac's own network another saved Mac is never taken instead, or a Mac
  that sleeps would lose its phone. A Mac the user picked by hand stays active until the network
  changes. While a VPN is up nothing is switched.
- On first contact the connection is closed after the handshake; both sides show the SAS and
  wait for confirmation. On a phone-side mismatch the phone hangs up before message 3 and shows
  "key changed" without a code; the Mac shows that attempt's code. After
  confirmation the phone reconnects. The Mac shows its prompt once it knows what the phone shows: a
  phone that is pairing hangs up after message 3, one that has the Mac pinned goes on with its `hello`.
  The Mac waits up to 1 s for either. In the second case the phone shows no code, so the Mac asks
  nothing and answers `unpaired`. When the phone starts a new attempt while the prompt is open, the
  prompt takes that attempt's code. By then the peer knows its code, so both are limited: 5 attempts in
  10 minutes for all unknown peers together, or somebody in the middle could drop or replace attempts
  until the Mac's code equals the phone's. Beyond that a code on screen stays and every other attempt
  is asked about. Peers that have proven the shared secret (§2) but are no longer paired have the same
  limit, counted apart, so that they do not use up a new phone's attempts. If the Mac side is confirmed
  later than the phone side, the phone's first attempt is still rejected, and the phone retries on its
  backoff ladder (1, 2, 5 s and so on), so the user does not have to tap a second time.
- On the macOS side the handshake must finish within 10 s, and at most 4 unverified connections
  are held at once. The pairing prompt is shown at most once per 30 s, by the time the peer had the code,
  counted anew after an approval,
  so a second phone can follow at once. After an approval the Mac knocks (§1) at the phone's address. A key the user rejected in
  that prompt is muted for 1, 2, 4 and up to 60 minutes (doubling per rejection, cleared by an
  approval or a restart). An established session is given up only after a new connection's
  handshake has succeeded, so another device on the network cannot drop a paired session by
  opening a TCP connection. The listener admits RFC 1918, link-local, loopback, IPv6 ULA, and
  shared IPv4 space (100.64.0.0/10) to the handshake. It rejects other source ranges first.
- The Mac trusts a set of phones and the phone trusts one Mac. macOS pins a list of static public
  keys and will hold a session with each of them at the same time, keyed by the device ID (the
  full SHA-256 over its static public key, in hex). The 8-hex fingerprint is only for display.
  Android still pins exactly one Mac. Consequences on the macOS side:
  - There is no "the pinned key changed" state, because it can only be defined when there is
    exactly one pinned key. A key that is not in the set belongs to a device the Mac has not met,
    whether it is a new phone or one that was wiped and reinstalled, and both need the same fresh
    SAS approval. The approval protects the user; the label on the prompt does not.
  - A reinstalled phone therefore appears as a new device, and the old entry stays in the list
    until the user removes it. This is deliberate. KDE Connect instead fails the TLS connection
    with no message, which leaves a device listed as paired that never connects again and cannot
    be recovered inside the app.
  - Approving a phone never drops another. Unpairing removes one device and leaves the rest. The Mac
    sends `disconnect` first, or the phone would dial again at once and raise a new pairing prompt.
  - Auto-connect is a switch of the phone's, shared as one of the `settings` (§5). Off, the phone dials only
    when somebody asks for it. For 1.x Macs it still sends `"auto_connect":{"on":true,"ts":…}` in
    `hello`; a phone from before 1.13 may send `on:false`. The Mac lets it in anyway and answers
    with `auto_connect` on, dated now, which that phone adopts as the newer switch. `"connect":true` in
    `hello` still marks a dial the user asked for. The Mac checks its list again right before the
    session goes live, so a phone forgotten while its `hello` was awaited is refused.
- The Bonjour record carries no key; the phone makes its pin decision only from the key proven
  during the handshake.

## 4. Framing

After the handshake every message is:

```
[4 byte big-endian length N][N bytes ciphertext]
ciphertext = AES-256-GCM(key = k_<direction>, nonce = counter, aad = none, pt = UTF-8 JSON)
```

- `nonce` = 12 bytes: `0x00 00 00 00` + an 8-byte big-endian counter.
- The counter is per direction; `0` was used in the confirmation round, data messages start at `1`.
- The receiver tracks the counter it expects; a mismatch closes the connection (replay protection).
- Session keys are ephemeral, so nonce reuse is impossible.
- `N` is capped at 1 MiB. A frame above that closes the connection.

## 5. Messages

All messages are single-line UTF-8 JSON, and the `t` field gives the type. An unknown `t` is
ignored silently for forward compatibility. Unknown fields are ignored too.

### `hello`, once from each side at the start of a connection
```json
{"t":"hello","name":"Pixel 11","platform":"android","proto":3,
 "caps":["battery","clipboard","notification","find_phone","media","file","system","debugging",
         "bt_pair","sms","apps","live","disconnect","report","adb_plain"]}
```

Both sides add `"app":"1.12.0"`, the AndroMac release they run. When the two differ, each app
says which side is behind and offers to update it; a side that lacks `app` is not compared. A phone
whose copy comes from Google Play adds `"store":"play"`. A version can reach Google Play days after
GitHub, and arrives there by itself, so nobody is told that such a phone is behind.

The Mac adds `"handshake":4`, the newest handshake it can do (§2), and `"shape"`, what it looks like in the
phone's picture of it: `island` (a MacBook Pro with a Dynamic Island), `notch` (with a notch), `air` (a MacBook Air with one), `neo`,
`laptop` (a 13-inch MacBook Pro), `wedge` (the MacBook Air until 2020), `imac`, `mini`, `flat` (the Mac mini until 2023),
`studio`, `tower` or `display` for any other. Without it, or with a value it does not know, the phone draws a MacBook
with a notch.

The phone adds `"device":{"model":"Google Pixel 11","os":"17","patch":"2026-12-05",
"colors":["#2F6F8F"]}`: its maker and model, Android version, security update and up to three colours
of its wallpaper, which the Mac shows on the phone's page.

The wallpaper itself is not part of this protocol, because Android does not let an app read it. While
Wireless debugging is on, the Mac asks over adb instead: it runs `dev.andromac.core.WallpaperPrinter`
from the installed APK as the shell user, which prints one small JPEG. The Mac asks once per run, and
again when `colors` or `system.wallpaper` change, and keeps the picture encrypted.

### `update_now`, either direction

```json
{"t":"update_now"}
```

Sent when the user taps Update on the other side's older release. The Mac checks for an update
and opens its update window; the phone checks and installs as its daily check would, and opens
its Updates screen when it lacks the permission to install.

The phone's `hello` also carries `"auto_connect":{"on":true,"ts":1750000000000}` (`ts` in ms, 0
if the switch was never changed) and `"connect":true` after a tap on Connect (§3).

### `mac_addresses`, macOS → Android

```json
{"t":"mac_addresses","port":47390,"addresses":["192.168.1.5","100.64.0.5","fd7a:115c:a1e0::5"]}
```

Sent encrypted after the Mac's hello on an admitted session and again when the address set
or listener port changes. `port` is the integer TCP port (1–65535). `addresses` is an array of
numeric IPv4 and IPv6 literals from up interfaces, including VPN interfaces. Unspecified,
loopback, link-local, and multicast addresses are excluded. The phone replaces its previous
announcement for that authenticated Mac, including when the new list is empty. An invalid
announcement is ignored. This is an optional v3 message. Older phones ignore unknown types,
and newer phones still work with Macs that send no announcement.

### `remote`, bidirectional
```json
{"t":"remote","id":"<64 hex digits>","relay":"https://…"}
```
The device's iroh key and, from the Mac, the relay it is on. The Mac sends it after its hello and when the
switch moves; without `id` the way in from other networks is off. The phone answers with its own `id` only
to a Mac that has it on. Each side keeps the other's for the authenticated peer (§7).

### `auto_connect`, bidirectional
```json
{"t":"auto_connect","on":false,"ts":1750000000000}
```
Only for phones from before 1.13: always `on:true`, sent to one that still reports off (§3), and ignored by newer
ones. The switch itself is `auto_connect` in `settings`.

### `update_channel`, bidirectional
```json
{"t":"update_channel","nightly":true}
```
Sent when the user moves the **Beta versions** switch (the key keeps the name of 1.x, whose apps read it). The receiver sets its own switch to match
and checks that channel; it does not answer. A Mac with several phones ignores it, as it does `settings`. Nothing is sent at connect, so a switch moved while
the link was down stays as it is on the other side.

### `settings`, bidirectional
```json
{"t":"settings","notifications":{"on":false,"ts":1766650000000},"clipboard":{"on":true,"ts":0},
 "media":{"on":true,"ts":0},"live":{"on":true,"ts":0},"battery":{"on":true,"ts":0},
 "files":{"on":true,"ts":0},"remote":{"on":false,"ts":0},"auto_connect":{"on":true,"ts":0}}
```
The switches both apps have, so that one moved on the phone moves on the Mac too, and the other way
round. `ts` is when the user last moved it, in ms, and 0 if never. Each side sends all of them after
its hello and whenever one moves, and never as an answer.

For each switch the higher `ts` counts, and with equal ones off does: a switch that is off on either
side already kept the thing from showing. A switch moved by hand gets a `ts` above the one it had, even
if this device's clock is behind the other's. An entry that is missing or malformed is skipped.

`remote` is remote access (§7), the only one that is off until somebody turns it on. A Mac below macOS
14.5 has none and leaves the entry out.

Only a phone and a Mac that have no other partner do this: each sends and applies `settings` only while
exactly one device is paired with it. With a second one, switching something off for one would silence
the other as well. Which apps may send what is separate and always shared (`app_modes`).

### `battery`, Android → macOS
```json
{"t":"battery","level":72,"charging":true,"status":"charging","temp":29.4,"ts":1750000000000}
```
`status` is one of `charging|discharging|full|not_charging|unknown`. `temp` is in °C and optional.
Optional: `minutes_left`, Android's estimate until full while charging and until empty otherwise,
and `cycles`, the charge cycles so far.

### `mac_battery`, macOS → Android
```json
{"t":"mac_battery","level":64,"charging":true,"on_ac":true}
```
`level` is an integer percentage from 0 to 100. `charging` reports active charging, and `on_ac`
reports external power, including while charging is paused or the battery is full. `minutes_left`,
optional, runs until full while charging and until empty otherwise; a change of it alone sends nothing.
The Mac sends the report after its hello on an admitted session, then at once when either power flag
changes or the first estimate is known. A new level alone goes with the next ping, so it does not wake
the phone by itself. IOKit delivers the events without polling. Macs without an internal battery send no report.

This is an optional encrypted v3 message. Older phones ignore the unknown type. Android keeps
the latest valid report only for the current connection. **Show the Mac's battery** controls
its display on the connection card and ongoing notification and defaults to on.

### `clipboard`, bidirectional
```json
{"t":"clipboard","text":"copied text","ts":1750000000000,"sensitive":true}
```
`sensitive` is present only when the clip carried the sender's own marker for it. The Mac then pastes it
with `org.nspasteboard.ConcealedType`, the phone with `EXTRA_IS_SENSITIVE`, and neither keeps it in its history.
`"shared":true` is present only when the user sent the text from the phone's share sheet. The Mac then also
opens the first `http` or `https` link in it, unless that is switched off or the text is `sensitive`.
Only `text/plain` is sent. Empty text is not sent, and anything above 64 KiB is truncated.

Sensitive content can be held back in either direction. Password managers and OTP fields mark the
clipboard as secret, and each platform has its own marker for it:

- Android: `ClipDescription.EXTRA_IS_SENSITIVE` (`android.content.extra.IS_SENSITIVE`), read by
  its string name on every supported version. With the switch on, a clipboard carrying that flag never leaves the
  phone.
- macOS: the de-facto pasteboard types `org.nspasteboard.ConcealedType` and
  `org.nspasteboard.TransientType`, which macOS clipboard managers already honour. A pasteboard
  carrying either type never leaves the Mac while its switch is on.

The rule applies to automatic and manual sends alike. It is a switch on either side: on by default
on the Mac, off by default on the phone, where the common case is an authenticator code wanted on
the Mac.

The two directions work differently because of a platform rule. For macOS → Android the user
chooses between automatic and manual. In automatic mode the Mac watches its own pasteboard (§6)
and sends on change. For Android → macOS, since Android 10 an app that is not focused and is not
the active keyboard cannot read the clipboard at all. The phone therefore sends when it is asked:
from its Quick Settings tile, the share sheet, the in-app button, when the app is opened, or in
answer to `clipboard_request` below. The optional copy watcher, an accessibility service that is
off until the user turns it on, notices that a copy happened and lets a window of one pixel take
focus for a moment to read it. That is the only way a copy on the phone goes out by itself.

### `clipboard_request`, macOS → Android
```json
{"t":"clipboard_request"}
```
"Send me what you have copied." The Mac sends it when the menu bar panel opens (a setting, on by
default) and when the user presses the pull button next to the clipboard line.

With the copy watcher on, the phone answers through its window. Otherwise its service cannot read
the clipboard, so it raises an invisible helper activity that takes focus, reads the clipboard and replies with `clipboard`. This needs "Display over other apps" on
the phone, the one exemption from the background-activity-start rule that an ordinary app can
hold. Without that permission the phone posts a notification with a single "Send clipboard"
button instead. A phone that has granted neither answers nothing, and this protocol has no path
that reads a phone's clipboard without one of them.

### `system`, Android → macOS
```json
{"t":"system","ringer":"normal","volume":9,"volume_max":15,"can_silence":true,"wireless_debugging":false,"dnd":false,
 "streams":{"ring":[5,7],"notification":[4,7],"alarm":[6,7]},"unlocked":1798000000}
```
Ringer mode and media volume, sent when the link comes up and whenever either changes on the
phone (a broadcast and a settings observer, no polling). `ringer` is one of
`normal|vibrate|silent`.
`can_silence` reports whether the phone has Do Not Disturb access; without it Android refuses a
silent ringer, so the Mac disables that button instead of sending a command that can only fail.
`wireless_debugging` is Android's Wireless debugging switch (`Settings.Global.adb_wifi_enabled`;
from Android 17 QPR3 on it reads as off to every app). Screen mirroring needs it or a USB cable. A Mac waiting for it
continues once the phone reports it on, and looks for it through adb as well. `streams` (optional) carries the ring, notification and alarm volume
as `[level, max]`; the Mac's Sound module lists them under the media slider and ignores other
names. `dnd` (optional; phones before 2.0 leave it out) is true while Do Not Disturb is on, whatever
turned it on, except when Android only turned it on with a Silent this Mac set. With **Share Do Not Disturb** the Mac follows it. `next_alarm` (optional, Unix seconds) is the next alarm any
app has set, sent again when it changes; the phone's page on the Mac shows it when it is less than 24 hours away. `unlocked` (optional, Unix seconds) is when the phone was last unlocked, sent on connect and
at most once an hour after that. `wallpaper` (optional; phones before 2.1 leave it out) is Android's number for the home screen picture, another one after each change. The Mac opens the phone's screen without Touch ID only when both
were unlocked lately. `debugging_switch` (optional, Android 11 to 16, from 14 on only with the security update of May 2026) says whether AndroMac on the phone may turn Wireless debugging on, which
the Mac gives it over adb (`WRITE_SECURE_SETTINGS`) when the user asks for that; Android 17 turns it on again by itself on a trusted network. The message is sent only when one of these values changes.

### `system_control`, macOS → Android
```json
{"t":"system_control","cmd":"ringer","mode":"silent"}
{"t":"system_control","cmd":"volume","level":9}
{"t":"system_control","cmd":"volume","level":3,"stream":"ring"}
{"t":"system_control","cmd":"test_notification"}
{"t":"system_control","cmd":"open_debugging"}
{"t":"system_control","cmd":"report"}
{"t":"system_control","cmd":"dnd","on":true}
```
`ringer` and `volume` apply the change and answer with a fresh `system`, so the Mac always shows
the phone's own state instead of the last value it asked for. `volume` sets the media volume unless
`stream` names `ring`, `notification` or `alarm`; a ring or notification level of 0 can be refused
without Do Not Disturb access, and the fresh `system` then puts the Mac's slider back. `test_notification` posts a
notification on the phone that travels back through the listener, which tests the whole
mirroring chain end to end. `open_debugging` (phones with `debugging` in `caps`)
turns Wireless debugging on where the phone may (`debugging_switch`). Elsewhere, or when it stays off, it
opens the phone's own page with the steps for it. A phone whose screen was shown before gets the page of that
switch instead. It starts the page directly with "Display over other apps" and posts a
notification that opens it otherwise. The Mac sends it once when the user opens the phone's screen and adb does not reach the phone.
`report` asks for a fresh `system`. `dnd` turns the phone's Do Not Disturb on or off and is ignored without
Do Not Disturb access. From Android 15 an app can only end what it turned on itself, so `"on":false` leaves
the user's own Do Not Disturb and its schedules alone; the Mac sends it only to end what it started. It also
sends it before it sleeps, quits or forgets the phone. `"on":true` does nothing while Do Not Disturb is already on,
and the phone ends what the Mac turned on by itself after `sleep`, a Disconnect and on leaving the Mac's network. `"temporary":true` on a `ringer` command marks a mode the Mac
only borrows, for a call on this Mac: the phone then puts its own ringer back by itself when the link stays down for
5 minutes, counted while it is awake.
Screen mirroring itself does not use this protocol: the Mac
runs scrcpy over adb, and adb has its own pairing and encryption.

### `notification`, Android → macOS
```json
{"t":"notification","id":"0|com.whatsapp|1234|null|10123","app":"WhatsApp",
 "pkg":"com.whatsapp","title":"Alex","text":"Are you coming?","ts":1750000000000,
 "silent":false,"redacted":false,
 "actions":[{"title":"Reply","reply":true},{"title":"Mark read","reply":false}]}
```
`id` = `StatusBarNotification.key`. macOS stores it to correlate later messages.
`actions[i].reply` says whether that action carries a `RemoteInput`, that is, whether text can be
typed. `actions[i].deletes` (optional, only when `true`) marks one that deletes what the notification
is about. macOS shows replying first and deleting last, and never offers deleting in one click;
`notification_action` still sends the phone's own index. With `silent=true` macOS shows no banner and plays no sound, and the notification only
lands in the history and in Notification Center. `redacted=true` means the app is on the "app
name only" tier. In that case `title`, `text` and `actions` are sent empty, so the content never leaves
the phone.

Optional booleans: `phoneInUse` samples an interactive screen with the keyguard unlocked at
send time. No state updates follow. With the Mac preference enabled, true requests quiet
delivery (including verification codes), except for `call=true` (Android category CALL).
This never overrides `silent` or app filters. Missing flags mean false. Older Macs ignore both.

`starts_in` (optional, 1 to 86400000) is how many ms from now the alarm or event it announces begins. The phone
sends it only when the notification says so itself: from the app that set the phone's next alarm, when the text names that
alarm's time; from category `event` or `reminder`, a `when` in the future, or a first line that is nothing but a time or
a range of times. It is never sent with `redacted`. For the last 15 minutes before the start the Mac also shows
such a notification among the live activities, with the minutes left; `notification_remove` takes both away. Older Macs ignore it.

`earlier` (optional, at most 9 texts of 2048 characters, oldest first) holds the messages that wait above `text` in the
notification of a chat (`EXTRA_MESSAGES`), back to the user's own last answer. In a group, one by somebody other than the
newest sender starts with that name. Never sent with `redacted`. The Mac shows them in the panel and the history; the banner
carries the newest message only, since each one had its own. Older Macs ignore it.

Apps on the full tier can also send a picture:
```json
{"t":"notification", ..., "img":"<base64 JPEG or PNG>","img_kind":"picture"}
```
- The source is the first match of: the BigPictureStyle picture (`EXTRA_PICTURE`,
  `EXTRA_PICTURE_ICON`), then the image of the last MessagingStyle message (`EXTRA_MESSAGES`, a
  `uri` with an `image/*` `type`, read only when the app lets the listener open it), then the large
  icon (`getLargeIcon`, usually the contact photo). The first two are `img_kind:"picture"`, scaled
  to at most 1024 px on the long edge; the large icon is `"avatar"`, at most 192 px.
- JPEG at the best quality of 95, 90, 80, 65 and 45 that fits; PNG only for a transparent image of at
  most 96 KiB. At most 512 KiB encoded, 128 KiB from away and 96 KiB for a 1.x Mac, which takes no more; a picture that
  fits at none of them is not sent.
- It is sent only when it changed for that `id`. The phone keeps a digest of the scaled pixels per
  key. An identical re-post, a text-only update and the reconnect push carry no `img`, and the Mac
  keeps the picture it already has for that `id`. A picture that arrives without a text change
  (a contact photo loaded late) is sent `silent`.
- It is never sent with `redacted:true` or for the off tier. The Mac drops one that comes with
  `redacted:true` anyway.
- macOS attaches it to the Notification Center entry (the thumbnail) in place of the app icon, and
  keeps it next to the history entry, sealed with the history key and deleted with that entry.

### `notification_remove`, Android → macOS (the notification was dismissed on the phone)
```json
{"t":"notification_remove","id":"0|com.whatsapp|1234|null|10123"}
```

### `notification_dismiss`, macOS → Android (dismiss on the phone)
```json
{"t":"notification_dismiss","id":"0|com.whatsapp|1234|null|10123"}
```
Closing a notification on the Mac leaves it on the phone. Since 1.12.0 the Mac no longer sends
this message; the phone still honours it for older Macs.
History stores the source phone and action indices; actions are enabled only after that phone
has replayed the notification in the current connection. A phone removal disables its history
actions without removing the history entry.

### `notification_action`, macOS → Android
```json
{"t":"notification_action","id":"0|com.whatsapp|1234|null|10123","action":0,"reply":"Yes"}
```
`action` is the index into the `actions` array. `reply` is present only if that action carries a
`RemoteInput`.

### `live` and `live_remove`, Android → macOS
```json
{"t":"live","id":"0|com.google.android.deskclock|1|null|10166","app":"Clock",
 "pkg":"com.google.android.deskclock","title":"Tea","text":"","short":"",
 "progress":65,"timer":{"ms":249000,"down":true},
 "actions":[{"title":"Pause","reply":false}]}
{"t":"live_remove","id":"0|com.google.android.deskclock|1|null|10166"}
```
Something under way on the phone: a timer, a route, a delivery, a call. The Mac shows it in the
menu bar until `live_remove` or the end of the session. After a reconnect the phone sends
everything still under way again. Empty fields are left out.

- **What qualifies.** An ongoing notification that Android promoted to a Live Update
  (`FLAG_PROMOTED_ONGOING`, Android 16 and later), or one with a chronometer, the category `navigation`, `stopwatch` or `workout`, or One UI's own live extras
  (`android.ongoingActivityNoti.style`, which Samsung's clock uses instead of a chronometer). A call (category `call`)
  and a ringing alarm (`alarm` below) qualify too. Group summaries, media players,
  AndroMac's own notifications, app stores, the system's download manager and `service` notifications
  that were not promoted never qualify. A progress bar alone does not either.
  `FLAG_LOCAL_ONLY` is not looked at here: clocks set it on timers with a watch in mind.
- `progress` is a whole percentage, or -1 while the end is not known.
- `timer.ms` is what the timer reads at the moment of sending, so the two clocks need not agree.
  `down` marks a countdown, which goes below zero once it is over. The Mac counts on by itself;
  with `"paused":true` it does not. For a call it is the time since somebody picked up, and missing
  while the phone still rings out. One UI's dialer has it only in the clock of its own layout, so the
  phone reads it there.
- `call` is `ringing` or `ongoing`, and missing for anything else. A ringing call is also sent as a
  `notification` with `"call":true`, taken back with `notification_remove` when somebody picks up.
  `actions[i].call` is `end` or `answer` for the two buttons Android's `CallStyle` adds, which the Mac
  draws in red and green. Answering, declining and hanging up need no Bluetooth. While
  the phone is connected for calls over Bluetooth the Mac shows that one instead, which brings the sound.
- `alarm` (optional, only when `true`) is an alarm or a timer that rings until somebody stops it: an ongoing notification
  with buttons and a full-screen intent, of category `alarm`, or of none from a clock. One UI's clock has no
  full-screen intent, so its ongoing notification counts while the phone plays an alarm sound. No `notification` goes with it.
  The Mac opens the card by itself, without a sound and without taking the keyboard, unless the app is muted there. Older Macs
  show it as any other.
- One that began as an ordinary `notification` keeps its `id`. The Mac clears the ordinary one when it
  shows the live one, and leaves it when it does not (switched off for that app).
- `short` is the text of Android's own status bar chip, at most 24 characters.
- `actions` work as in `notification`: the index goes back in `notification_action`.
- **App name only** sends `app`, `pkg`, `progress`, `timer` and `call`, and nothing else. **Nothing** sends nothing.
  The silent and lock filters do not apply: this is a state, not an alert.

### `app_modes`, Android → macOS
```json
{"t":"app_modes","apps":[{"pkg":"com.whatsapp","label":"WhatsApp","mode":2}]}
```
Sent on connect and on every tier change. `mode`: `0` nothing, `1` app name only, `2` everything.
The phone owns this list. macOS displays it and can ask for another tier with `app_mode`.

### `app_mode`, macOS → Android
```json
{"t":"app_mode","pkg":"com.whatsapp","mode":0}
```
Sent when the user changes a tier from the Mac (the "Mute" action on a notification, or the Apps
tab). The phone applies it and sends the updated `app_modes` list back.

### `icon_request`, macOS → Android
```json
{"t":"icon_request","pkg":"com.whatsapp"}
```
macOS asks when it sees a package whose icon is not in its on-disk cache. It asks at most once per
session and never again once the icon has been written to disk. If the phone does not
answer, it may be asked again in the next session.

### `adb_proof`, both ways
```json
{"t":"adb_proof","proof":"<64 hex digits, new each time>"}
{"t":"adb_proof","proof":"<the same>","plain":false}
```
Before macOS opens the phone's screen over wireless adb it makes sure that adb has reached this phone: adb
encrypts the connection but accepts any device at the address. The phone prints the last proof in
`dumpsys activity service dev.andromac/.net.LinkService`, which Android allows only to adb and the system.
macOS opens nothing if it does not read the same value there. A phone with `adb_plain` in its `caps` also answers over the
session, and macOS waits for that: `plain` is true while adb takes unencrypted connections on any port (`adb tcpip`), which
somebody in between could hide in what adb itself prints. Neither the phone's screen nor a call's sound then goes over Wi-Fi, not
even over an encrypted connection beside it: adb accepts any certificate, so it could be led to the open port. macOS first ends
`adb tcpip` (`adb usb`) when Wireless debugging is on, with Shizuku running only when the user says so, and asks the phone again.

### `apps_request`, macOS → Android, and `launcher_apps`, Android → macOS
```json
{"t":"apps_request"}
{"t":"launcher_apps","apps":[{"pkg":"com.whatsapp","label":"WhatsApp"}]}
```
macOS asks once when a phone with `apps` in `hello.caps` first connects, and again when the user
opens the Apps page. The phone answers with every app its launcher shows, once it has notification access: that
permission's screen is where its user is told of this list. macOS keeps the list in
memory while the phone is paired. It asks for missing icons with `icon_request`: at once for the
apps used last, and for the others a few at a time while the Apps page is open. Opening one of the
apps goes through scrcpy on a virtual display, not through this protocol.

### `call_audio`, both ways
```json
{"t":"call_audio","allowed":true,"muted":false,
 "routes":[{"id":"phone"},{"id":"speaker","on":true},{"id":"bluetooth0","name":"Buds"}]}
{"t":"call_audio","route":"phone"}
{"t":"call_audio","muted":true}
{"t":"call_audio","mac":"on","start":true}
{"t":"call_audio"}
```
The phone (Android 12 and later) says where its call is heard, on every change and when a session starts; without a call it
leaves `routes` and `muted` out. `allowed` is Android's `MANAGE_ONGOING_CALLS`, which has no dialog: the Mac
sets the app op over adb when the user asks for it, then sends the empty form to hear how things are. A route the
phone does not have is ignored. `mac` says that the call's sound is on the Mac (`on`, or `muted` when the user is), and `off` that it
no longer is. At `on` without `start` the sound is there, and a phone with `allowed` shows the Mac as the Bluetooth device in its call screen. The program that carries the sound gives the phone's microphone and volume back itself; when it was ended with
adb, the phone does so at `off` or when the session ends. With `start`, which the Mac
sends as it takes the call, a phone on which the user is muted answers with `"mac":"muted"`, and the Mac starts muted. The phone adds
`"mac":"wanted"` when the user chooses the Mac as the Bluetooth device in its call screen (Android 13 and later), and a Mac that has that call over Bluetooth takes it. It adds `"mac":"phone"` when the user chooses the phone or its speaker there while the call is on the Mac, which then gives it back. The Mac takes 5 routes, ids ≤ 16 and names ≤ 64 characters.

### `report`, both ways
```json
{"t":"report"}
{"t":"report","text":"## Phone\nAndroMac for Android 2.0.0 (574)\n…"}
```
The Mac asks while its user saves a problem report, only of a phone with `report` in its `caps`, and waits
5 seconds. The phone answers with its versions, switches, missing permissions, Android's reasons for its last exits and its own
log, already without names and addresses; the Mac takes at most 400,000 characters and filters them again. It goes into the file the user
reads and sends by hand, and nowhere else.

#### Limits on incoming data

The receiver does not rely on the sender's truncation (clipboard 64 KiB) and enforces its own
limits: frame 1 MiB; `app_icon` 512 KiB plus a PNG signature check; `notification` fields `id` ≤
256, `app`/`pkg` ≤ 256; `launcher_apps` ≤ 2000 entries, a `pkg` that is not a package name is dropped; `title`/`text` ≤ 2 KiB; `notification.img` ≤ 512 KiB decoded with `img_kind`
`picture` or `avatar`, a JPEG or PNG signature that ImageIO agrees with, at most 1024 px per side
(checked before decoding), and re-encoded from its pixels so no metadata is kept (a picture that
fails any check is dropped and the notification is still shown); `live` texts ≤ 200, `progress` within -1...100, `timer.ms` within 100 days, 8 per phone; `media` fields ≤ 200; `hello.name`
≤ 64. A field over the limit is truncated; a message with an empty `id` is dropped.
`file_offer.size` ≤ 4 GiB and ≤ free space, `file_offer.name` ≤ 255 bytes after sanitization,
`file_chunk.data` ≤ 512 KiB decoded; a `file_chunk` for an id that was not accepted is dropped.

### `app_icon`, Android → macOS
```json
{"t":"app_icon","pkg":"com.whatsapp","png":"<base64 PNG, 128x128>"}
```
macOS writes it to disk and never asks again. The icon is not embedded in the notification
message: that would mean ~10 KB of extra radio time per notification (§6). macOS verifies the PNG
signature and drops anything above 512 KiB.

### `sleep`, macOS → Android
```json
{"t":"sleep"}
```
Sent to every phone when the Mac is about to sleep. The phone closes the session, goes to the top of
its backoff ladder. A cached endpoint is still tried; on the known LAN, every fourth attempt
also browses mDNS, and so does the first refusal on that address. This bounded browse lets a Mac
whose port did change be found even if no screen or network event arrives. Network and screen events reset the ladder. With a working
cached endpoint, reconnection takes up to one ladder step (300 s) after the Mac wakes.

### `ping` / `pong`
```json
{"t":"ping"}
{"t":"pong"}
```
Only macOS sends `ping` on a timer, because it is the side on wall power. Android answers, and
sends one of its own only to check a link it has reason to doubt, such as after a network change.
The interval is 240 s, and it is per session: with several phones connected the
Mac runs one timer each, so N phones cost N pings from the Mac and still nothing on any phone.
The Mac requires an answer within 20 s of sending a probe, including a probe after wake; any
message from the phone counts, since a pong can queue behind file chunks. Silence closes only that session; a replaced session is protected from the old probe's timeout.

### `find_phone`, macOS → Android
```json
{"t":"find_phone"}
```
The phone plays the alarm sound (`USAGE_ALARM`, maximum volume), vibrates and shows a
high-priority notification. It lasts at most 30 s. The "Found it" action on the notification,
dismissing the notification, opening the app, losing the connection, or a second `find_phone`
(it toggles) stops it at once. The Mac panel shows the button if the phone advertised
`find_phone` in its `caps`.

### `mirror`, bidirectional
```json
{"t":"mirror","shows":"screen"}
```
From the Mac: what it has open of this phone over adb (scrcpy), the most private of `mic`, `screen`, `app` and
`sound`, or an empty string when the last window closed. The phone shows a notification for as long, and takes
it down when the session ends; the Mac sends it again after the next `hello`. From the phone, without `shows`:
**Stop** was tapped there, and the Mac closes everything it shows of that phone.

### `bt_pair`, macOS → Android
```json
{"t":"bt_pair","addr":"00:00:5E:00:53:01"}
```
Asks the phone to bond with the Mac over Bluetooth, for call control (HFP). Android does not give
apps the phone's own Bluetooth address, so the phone dials the Mac's address it receives here.
The phone checks the address format and starts no scan. It bonds only after the user taps the
notification that names the paired Mac, so a paired Mac cannot steer the phone into bonding with
another device. While one request is waiting or bonding, further `bt_pair` messages are ignored.
Android and macOS then show the same pairing code and the user confirms it on both. The Mac
sends this only if the phone advertised `bt_pair` in its `caps`.

### `bt_pair_result`, Android → macOS
```json
{"t":"bt_pair_result","state":"bonded","name":"Galaxy A55"}
```
`state` is `confirm` (the notification is up, or the user tapped it and the bond started; the Mac
restarts its 125 s wait each time), `bonded`, `failed` or `bluetooth_off`. `name` is the phone's
Bluetooth name, sent with `bonded`. The phone gives up 120 s after the tap with `failed`; it holds
a single delayed callback for that, no timer. The Mac ignores a result from any phone other than
the one it asked.

### `media`, Android → macOS
```json
{"t":"media","active":true,"playing":true,"title":"Song","artist":"Artist","album":"",
 "app":"Spotify","pkg":"com.spotify.music"}
{"t":"media","active":false}
```
The active media session on the phone (`MediaSessionManager`, which comes with the notification
access permission). It is sent only when the track, title, artist or playback state changes,
with a 100 ms coalescing window (40 ms for play and pause within 2 s of a `media_control`), and
identical content is not sent twice. If media sync is switched off
(`sync_media`), nothing is sent at all.

`position`, `duration` (ms), `speed` and `seek` are optional and come together when the player
reports them. The Mac counts on from `position` by itself; the phone sends it again only after a
pause, a seek or a new track, when the player is 1.5 s or more from where the Mac's count would be
(§6.10). `seek` says whether the player can jump to a position.

`art` (optional) is the track's cover: base64 JPEG, at most 1024 px on the long side and as large as an `img` (96 KiB for a 1.x Mac),
from `METADATA_KEY_ART`, `ALBUM_ART` or `DISPLAY_ICON`. It goes once per track (package, title,
artist and album) and again after a reconnect or after `active:false`; a message without it
keeps the cover the Mac has for the same title, artist and `pkg`, and drops it for another
track. The Mac checks and re-encodes it as it does a notification's `img`.

`actions` (optional) are the player's own buttons from `PlaybackState.customActions`, the first
two: `[{"id":"…","name":"Shuffle","icon":"<base64 PNG, 48 px>"}]`. The icon is the player's
drawable, shown as a template; the Mac takes two at most and checks each icon like `art`.

### `media_control`, macOS → Android
```json
{"t":"media_control","cmd":"play"}
```
`cmd` is one of `play|pause|next|previous|custom|seek`; `seek` carries `"position"` in ms. The phone forwards it to the active session's
`transportControls`, or ignores it when there is no session. `custom` carries `"action"`, an `id`
from `media.actions`; the phone sends it only if the session still offers that action.

### `disconnect`, either direction
```json
{"t":"disconnect"}
```
Someone chose Disconnect. The side that sends it closes the session, and the phone stays away until
somebody chooses Connect on either side, pairs again, or either app or device restarts; a network change or a
plain knock does not end it. After its own restart the Mac calls the phones it had sent away with
`andromac-connect`, if auto-connect is on. The Mac offers Disconnect only for a phone with `disconnect` in its
`caps`.

### `unpaired`, macOS → Android
```json
{"t":"unpaired"}
```
The Mac has no pairing with this phone: it was forgotten there, or the Mac was reset. The Mac sends it in the
session itself, either before it forgets a connected phone or to a phone that still dials with a key the Mac no
longer knows (§3). The phone unpins that Mac, stops dialling it and says so, instead of raising a pairing prompt
on the Mac again and again.

### `mac_control`, Android → macOS
```json
{"t":"mac_control","cmd":"volume","value":40}
```
Sent from the phone's control page, to a Mac with `mac_control` in its `caps`.

| `cmd` | Fields | Needs |
|---|---|---|
| `watch` | `on`; `song` | |
| `volume`, `mute` | `value` 0...100; `on` | Volume and display |
| `display_off`, `lock` | | Volume and display |
| `settings` | opens the switches below on the Mac | |
| `media` | `key`: `play`, `next`, `previous`, `shuffle`, `repeat` | Volume and display, and `player` or `ask` in `mac_system` |
| `seek` | `to` in seconds, 0...86400 | Volume and display, and `pos` in `mac_system` |
| `move`, `scroll` | `x`, `y` in points, within ±2000 | Trackpad and keyboard |
| `click`, `hold` | `right`; `down` | Trackpad and keyboard |
| `key` | `escape`, `tab`, `return`, `delete` or an arrow | Trackpad and keyboard |
| `type` | `delete` characters, then `text`, 2000 at most | Trackpad and keyboard |

The Mac's user decides with two switches. **Volume and display** is on by default. **Trackpad and
keyboard** is off by default and also needs macOS's Accessibility permission, because it lets a paired
phone do what the person at the Mac can. A command that is unknown, out of range or not allowed is
dropped. A held button is released when the session ends.

`media` and `seek` go to Music or Spotify itself through Apple Events, which macOS allows for each
player apart (Automation). Only fixed codes and the number in `to` are sent, never a script. If macOS
has not asked yet, a `media` command makes it ask on the Mac, and the command follows a yes. Where
Automation is not allowed, `media` is sent as a media key while **Trackpad and keyboard** is on.

### `mac_system`, macOS → Android
```json
{"t":"mac_system","allowed":true,"pointer":false,"volume":40,"muted":false,"player":true,"ask":false,
 "pointer_ask":false,"track":{"title":"Song","artist":"Artist","playing":true,"pos":42.5,"dur":212,
 "shuffle":false,"repeat":"off","art":"<base64 JPEG>"}}
```
The answer to `watch`, and again on every change until `watch` is off or the session ends. With `song` true
in the `watch`, only a change of the song counts and `volume` is missing: the phone's widget and its
media controls ask this way while its screen is on. While a song plays, the media controls ask for the volume
too, because the phone's volume buttons then turn the Mac's. `volume` is also missing for an output that has none, such as
a display over HDMI. `track` is what Music or Spotify plays, and is missing for other players, which do
not announce it.

`shuffle` and `repeat` (`off`, `all`, `one`) are read with the position and come together. A `media` command turns
shuffle over and moves repeat to the next of the three; Spotify has no `one`.

`art` is the cover, at most 1024 pixels wide and 512 KiB as a JPEG. The Mac sends it once for each song and phone, and
a message without it means the cover the phone already has. Only Music gives its cover: Spotify's is an address on
the internet, which AndroMac does not open.

`lock` is false from an AndroMac of the Mac App Store, whose sandbox allows neither `lock` nor `display_off`;
the phone then leaves both buttons out. Every other Mac does not send it.

`pointer_ask` says that **Trackpad and keyboard** is on and macOS has not allowed it yet, so that the
phone can say what is left to do.

`player` says that `media` works, `ask` that macOS would still ask for it on the Mac. A Mac from before
these two fields sends neither; its `pointer` then stands for `player`. `pos` and `dur` are seconds and
come together, only when the Mac can read them, and then `seek` works too. The Mac sends the position
when the song changes, starts, pauses or is moved from the phone, and when watching starts; in between
the phone counts on by itself from the moment the message arrived. A jump made in the player's own
window is not announced to the Mac, so it shows with the next message.

### Messages (`sms_*`)

The Mac shows the phone's SMS conversations and can send a text through the phone. Only SMS: no
MMS, RCS or chat apps. Nothing is stored on the Mac; it asks again each time the Messages page
opens. The phone advertises `sms` in its `caps`. The Mac sends these only to a phone that did.

#### `sms_request`, macOS → Android
```json
{"t":"sms_request"}
{"t":"sms_request","thread":42}
```
Without `thread`, asks for the conversation list; with it, for that conversation's messages.

#### `sms_threads`, Android → macOS
```json
{"t":"sms_threads","state":"ok","threads":[
  {"thread":42,"addr":"+905551112233","name":"Ayşe","snippet":"Yoldayım","ts":1750000000000,"unread":1}]}
```
The 50 most recent conversations, newest first. `name` is present only when Contacts access is
granted and the number is a contact. `snippet` is the last message, at most 160 characters.
`state` is `ok`, `off` (Messages is turned off on the phone) or `no_permission` (SMS access was
not granted); with any state other than `ok`, `threads` is empty.

#### `sms_messages`, Android → macOS
```json
{"t":"sms_messages","thread":42,"state":"ok","messages":[
  {"id":901,"body":"Yoldayım","ts":1750000000000,"out":false,"status":"received"}]}
```
The 200 most recent messages of the conversation, oldest first, fewer if they would not fit in
900 KiB (older ones are left out). `body` is at most 2048
characters. `status` is `received`, `sent`, `pending` or `failed`. `state` as for `sms_threads`.

#### `sms_send`, macOS → Android
```json
{"t":"sms_send","id":"7c1e","to":"+905551112233","body":"Geliyorum"}
```
`to` is the conversation's address: digits, spaces, `+`, `-`, `(` and `)` only, at most 32
characters; anything else is answered with `invalid`. `body` is 1 to 2048 characters. The phone
sends through its default SIM, split into parts as needed. Android records the message in the
phone's own Messages app. `id` is the Mac's, at most 64 characters, echoed in `sms_sent`.

#### `sms_sent`, Android → macOS
```json
{"t":"sms_sent","id":"7c1e","ok":false,"reason":"no_service"}
```
Sent once per `sms_send`, when the radio reports the result. If the link is down at that moment
the result is lost and the Mac's bubble stays pending. `reason` (only when `ok` is false)
is `off`, `no_permission`, `invalid`, `no_service` or `failed`.

#### `sms_changed`, Android → macOS
```json
{"t":"sms_changed"}
```
The SMS store changed (a text arrived or was sent), or Messages was turned on or off or its SMS
access changed on the phone. The phone listens with a content observer
while connected and Messages is on, and coalesces bursts into one message per second at most; no
timer or polling. The Mac asks again only if its Messages page is open.

### Calls (`calls_*`)

The phone's recent calls and contacts for the Mac's Calls page. The call itself goes over Bluetooth, not
over this link. Nothing is stored on the Mac; it asks again each time the page opens. The phone advertises
`calls` in its `caps`.

#### `calls_request`, macOS → Android
```json
{"t":"calls_request","list":"log"}
{"t":"calls_request","list":"contacts"}
```
Any other `list` gets no answer.

#### `call_log`, Android → macOS
```json
{"t":"call_log","state":"ok","calls":[
  {"addr":"+905551112233","name":"Ayşe","ts":1750000000000,"secs":61,"kind":"in"}]}
```
The 200 most recent calls, newest first. `kind` is `in`, `out`, `missed` or `declined`; voicemail and blocked
calls are left out. `addr` is empty for a withheld number, `name` is there only when the phone's log has one.

#### `contacts`, Android → macOS
```json
{"t":"contacts","state":"ok","contacts":[
  {"name":"Ayşe","star":true,"numbers":[{"addr":"0555 111 22 33","label":"Mobile"}]}]}
```
Contacts with a number, in the phone's own order, at most 5,000 and never past the frame limit (§4). At most
eight numbers each. `label` is in the phone's language.

`state` is `ok`, `off` (Recent calls and contacts is off on the phone) or `no_permission`, for each list on its
own; with any state other than `ok` the list is empty.

#### `calls_changed`, Android → macOS
```json
{"t":"calls_changed"}
```
A call was added to the log, or the switch or a permission changed. The phone observes the call log only
while connected and allowed, and sends this once per second at most. The Mac asks again only if its Calls
page is open. Changes to contacts are not reported.

### File transfer, bidirectional (`file_*`)

Files travel over the same authenticated session, with no second socket, key or HTTP server.
The design borrows LocalSend's offer/accept flow and Syncthing's chunk hashing and
temp-file-then-rename. It also avoids two known flaws: Quick Share processed payload frames
before the accept response (CVE-2024-38272), and KDE Connect trusts the transport alone and has
no application-layer hash.

A transfer belongs to the one session it was offered on. With several phones connected the Mac
sends every `file_*` message for a transfer to that phone only and drops `file_*` messages for it
that arrive from any other phone, so no phone can see, feed or cancel another phone's transfer.
The receiver opens a received file by the type its name implies, never by the sender's `mime`.

```json
{"t":"file_offer","id":"<32 hex>","name":"IMG_2031.jpg","size":3182011,"mime":"image/jpeg"}
{"t":"file_accept","id":"<32 hex>"}
{"t":"file_reject","id":"<32 hex>","reason":"declined"}
{"t":"file_chunk","id":"<32 hex>","seq":0,"data":"<base64, at most 512 KiB raw>"}
{"t":"file_ack","id":"<32 hex>","seq":0}
{"t":"file_done","id":"<32 hex>","sha256":"<64 hex, lowercase>"}
{"t":"file_result","id":"<32 hex>","ok":true}
{"t":"file_cancel","id":"<32 hex>","reason":"user"}
```

Flow, sender S → receiver R:

1. S picks `id` (16 random bytes, hex) and sends `file_offer`. `name` is a bare file name
   (no directory part), `size` is the exact byte count, `mime` is optional. Only one transfer
   runs at a time per direction: a second `file_offer` while one is pending or running is answered
   with `file_reject` `reason:"busy"`. Multi-file shares are queued on the sender and offered
   one by one.
2. R validates before it asks the user: `size` ≤ 4 GiB and ≤ the free space on the target
   volume, otherwise it sends `file_reject` with `too_large` or `no_space`. If file transfer
   is switched off in Settings, the reason is `disabled`. Then R asks the user (showing name
   and size), or accepts immediately while **Accept files automatically** is on, which is the default.
   That toggle only ever applies to pinned peers, because they are the only devices that can
   reach this message. R answers `file_accept` or `file_reject` `declined`. Files that follow an
   accepted one within 10 s of its arrival come without another question, up to 50 with it; after `declined` S drops the rest of the
   queue for that device. Nothing is written to disk before `file_accept`, and a `file_chunk` for an
   id that was not accepted is ignored without allocating anything.
3. S streams `file_chunk` with a window of 8: up to eight chunks may be unacked at once,
   and each `file_ack` frees one slot. Every chunk is exactly `524288` bytes (512 KiB) except
   the last one; `seq` is strictly sequential and R still acks every one of them in order.
   A 512 KiB chunk is ~683 KiB as base64 plus a few bytes of JSON, safely below the 1 MiB
   frame cap of §4, so 8 in flight is 4 MiB. The window is bounded because neither side has a
   back-pressure signal from its socket writer (§6), and an unbounded queue would grow the
   heap by the size of the file. A window of 1 would cost a full round trip per 512 KiB,
   which on a home network caps throughput at a few tens of MB/s however fast the link is,
   with both radios idle in between. R writes each chunk to a temporary location
   (macOS: `.<name>.part` next to the final file; Android: a `MediaStore` Downloads entry with
   `IS_PENDING=1`) and hashes it incrementally.
4. S sends `file_done` with the SHA-256 of the whole file right after the last chunk. It
   travels on the same connection, so it cannot overtake that chunk. The hash is computed while
   streaming so the file is read once; hashing before the offer would read a 1 GB video twice
   on battery. For `size=0` S sends
   `file_done` right after `file_accept`. R verifies only once every chunk has been written.
5. R checks the byte count and the hash, moves the temporary file into place, then answers
   `file_result` `ok:true`. On a mismatch it deletes the temporary file and answers
   `ok:false` with `reason:"hash_mismatch"` (or `write_error`).
6. Either side may send `file_cancel` at any time. The other side stops and deletes any
   temporary file. The cancel is not acknowledged. The phone then says that the transfer failed; the Mac
   says so only when `reason` is neither `user` nor `declined`. If the session
   drops, the transfer is over: temporary files are deleted and nothing is resumed. Files the
   sender queued but has not started streaming stay queued and are offered again, from the
   start, on the next session with that peer.

Receiver rules (both platforms, enforced regardless of what the sender claims):

- File names are sanitized: keep only the last path component (split on `/` and `\`),
  drop control characters (`< 0x20`, `0x7F`), strip leading dots and whitespace, cap at
  255 bytes of UTF-8 (truncate the stem, keep the extension), fall back to `file` when
  nothing is left. A name that already exists gets ` (n)` before the extension
  (`photo (2).jpg`, never `photo.jpg 2` as AirDrop does).
- `size` is checked against the received byte count; a chunk that would overshoot `size`
  cancels the transfer. Chunks out of order cancel the transfer.
- The received file is never opened or executed automatically. The Mac asks Quick Look for a
  thumbnail for its notification, which runs in the system's own sandboxed process. macOS sets the
  `com.apple.quarantine` attribute on it, like a browser download does, so Gatekeeper
  applies to anything executable. Android saves into `Downloads` through `MediaStore`, so
  the app needs no storage permission and cannot write anywhere else.
- Files land in `~/Downloads` (macOS) and `Downloads/` (Android). The Mac shows one
  notification per received file; clicking it reveals the file in Finder.

Sender rules: the Android share sheet (`ACTION_SEND` / `ACTION_SEND_MULTIPLE`) and dropping
files onto the Mac panel are the only entry points.
Sharing plain text from the Android share sheet sends a `clipboard` message instead of a file.

`hello.caps` from the phone in this version:
`["battery","clipboard","notification","find_phone","media","file","system","debugging","bt_pair","sms","calls","apps","live","disconnect","report","adb_plain"]`.
The Mac sends its own list, which adds `mac_control` and has no `system`, `debugging`, `bt_pair`, `sms`, `calls`, `apps`, `live`, `report` or `adb_plain`: those describe what a phone can be asked
to do. If the other side does not advertise a capability, the matching UI element is hidden.

## 6. Energy contract

These rules are part of the protocol, and both implementations must follow them:

1. Android sets up no periodic wakeup timer at all. Liveness is checked by the Mac's `ping` and by
   TCP's own RST detection.
2. `battery` is sent only when the level changes by at least 1% or the charging state changes,
   and at most once every 60 seconds.
3. `notification` is fully event driven (`NotificationListenerService`), with no polling.
4. While a connection is up, the mDNS browse is off. A network event
   (`ConnectivityManager.NetworkCallback`) triggers reconnection; nothing polls.
   Losing the LAN or VPN used by a socket closes it immediately, including during a handshake.
5. Reconnect backoff: 1s, 2s, 5s, 15s, 60s, then a 300s ceiling. While the screen is on and the
   phone is on the Mac's network, the ceiling is 60s.
6. The notification filter and content redaction run on the phone. A notification from an app the
   user switched off is dropped there and never sent, because filtering it on macOS would wake
   the radio for nothing. Filter order on the phone: structural (group summary, ongoing unless it
   is a ringing call,
   foreground service, `LOCAL_ONLY`, non-dismissible, our own notifications, the default-off
   package list), then app tier, then channel importance < DEFAULT (if the silent switch is off),
   then whether there is a connection, then "only while the phone is locked", then empty title
   and text.
   `notification_remove` is sent only for notifications that were sent earlier.
7. App icons are sent once per package for their lifetime (`icon_request` / `app_icon`). A
   notification's picture (`img`) goes only for the full tier, only when it changed for that
   notification, and never above 512 KiB.
8. Sending a notification is delayed by 60 ms, and by 300 ms while it is being updated faster than
   that. Apps can update a notification several times per second (download percentage, a "typing"
   indicator). Repeats inside the window collapse into a single send, and anything deleted before the
   window closes is never sent.
9. Existing notifications sent when the connection comes up are marked `silent=true`, so a
   connect does not flood the Mac with banners. Notifications re-posted with identical content
   are sent `silent` as well. The exception is one the Mac missed: posted within the last 60 s, while
   there was no link or on one that had died. The phone sends a `ping` after a notification and
   closes the link when nothing comes back within 4 s.
10. Media state is event driven. `MediaController.Callback` fires only when the track or the
    playback state changes. The position goes along with those messages and after a seek; the Mac
    counts the seconds itself, and only while its panel is open.
11. Find my phone is a single message, and the phone stops itself after 30 s. The Mac sends no
    "stop" message.
12. File transfer is driven by acks. Chunks go out until eight are unacked, and each `file_ack`
    releases the next one. Nothing polls for progress, and the phone sets no transfer timeout: a
    stalled transfer ends with the session (the Mac's `ping` catches a dead link). Progress UI on
    the phone updates at most once per second, decided by comparing timestamps when an ack arrives,
    never by a ticking timer. The hash is computed while streaming so the file is read once.
13. Ringer and volume are event driven. `system` is sent when the link comes up and then only
    when the phone's own ringer or volume changes (a broadcast and a settings observer). The Mac
    never asks for it, and `clipboard_request` is sent only when the user opens the panel or
    presses the button.
14. A live activity is sent when it starts, changes or ends, 100 ms after the change and at most once
    every 2 s for each one, except 40 ms after someone paused, resumed or changed it, on either side. A running
    timer is one message: the Mac counts on by itself.

## 7. From another network

Off by default. The switch is on both devices (§5 `settings`), and the Mac needs macOS 14.5 or later. No VPN is needed. The Mac then runs an
[iroh](https://github.com/n0-computer/iroh) endpoint with the ALPN `andromac/1`. iroh finds a direct path
between two devices behind their routers, and falls back to a relay.

- Each device's iroh key is `HKDF(its static private key, info = "AndroMac iroh")`, so nothing more is
  stored, and forgetting an identity ends it too.
- The keys are exchanged in `remote` (§5) over an authenticated session, so the first connection is always
  on the LAN or a VPN. The Mac closes a connection from any key that is not a paired phone's before
  reading a byte of it.
- One bidirectional stream carries one session: the bytes of §2 to §5, unchanged. The Mac passes them to its
  own listener on the loopback address. The pinned handshake runs inside iroh's encryption, so iroh, a
  relay or a stolen iroh key can neither read a session nor take part in one. Since 1.7 iroh's own key
  exchange prefers X25519 with ML-KEM-768.
- The phone dials this way after the direct addresses have failed: before browsing on a network that is not the
  Mac's, after it on the Mac's own. It loads and starts iroh for that dial only. Back on the Mac's LAN it
  closes the session and dials the short way.
- iroh's public servers learn both devices' iroh keys and IP addresses, and when and how much they send.
