# Energy contract

The goal is extra drain on the phone that is too small to measure. The Mac does the work that has
to happen somewhere, but a MacBook runs on battery too, so the Mac also avoids timers it does not
need: nothing polls while the screen is locked or asleep, and every timer carries a tolerance so
macOS can coalesce it.

## Basic principle

Radio wakeups drain the battery far more than data does. A message of 200 bytes costs about the
same as one of 2 KB; the number of times the phone's modem comes out of sleep is what counts.
Every design decision was made against the question "who wakes up, and how often".

## Rules in force

| # | Rule | Where |
|---|---|---|
| 1 | No periodic timer on the phone at all. The Mac does the liveness check (a `ping` every 240 s), and the phone only answers. | `pingTasks` (`Server.swift`) / `LinkService.READ_TIMEOUT_MS` |
| 2 | Battery is sent only on a 1% level change or a charging state change, at most once every 60 s. There is no separate timer; the app uses the `ACTION_BATTERY_CHANGED` broadcast the system already produces. With the screen off a level change is held and sent with the next `pong`, when the Mac's ping has already woken the radio, or when the screen comes on. A charging change, including reaching full charge, goes out at once. | `BatteryReporter.kt` |
| 3 | Notifications are fully event driven. The system already wakes `NotificationListenerService`, so there is no extra cost. | `NotificationRelay.kt` |
| 4 | The mDNS browse is off while connected, because continuous multicast browsing costs measurable battery. Browsing runs only when there is no connection, and for at most 8 s. A paired phone stops 1 s after its own Mac answers, so a neighbour with the same name is seen too. | `Discovery.kt` / `LinkService.PAIRED_SETTLE_MS` |
| 5 | Reconnection is triggered by events: `ConnectivityManager.NetworkCallback` wakes it when the network returns. The backoff is 1, 2, 5, 15, 60, then 300 s. | `LinkService.kt` |
| 6 | The last successful `ip:port` is stored and tried before mDNS, so most reconnections take a single TCP SYN. | `Store.lastEndpoint` |
| 7 | A notification waits 60 ms, or 300 ms after an update of one just sent, and what comes in between is coalesced. Rapidly updated notifications collapse into one packet, and deleted ones are never sent. | `NotificationRelay.schedule` |
| 8 | Silent notifications (channel importance < DEFAULT) are not sent at all by default, since a notification that makes no sound on the phone is not worth waking the radio for. | `NotificationRelay.send` (structural filter in `isRelayable`) |
| 9 | If "only while the phone is locked" is selected, nothing is sent while the phone is in use. | `NotificationRelay.send` |
| 10 | No wake lock is held for the connection: the foreground service keeps it up and leaves the CPU free to sleep. The one exception is a relayed notification while the screen is off: until the Mac has answered, which takes a fraction of a second, and 5 s at most. Without it the phone could fall asleep between an app's post and the send, and the notification reached the Mac with the next thing that woke the phone. | `LinkService.kt`, `NotificationRelay.stayAwake` |
| 11 | Media state is sent only on change (`MediaController.Callback`), with 100 ms coalescing, and identical content is not sent twice. The position goes with those messages and after a seek; the Mac counts on by itself, once a second and only while the panel shows a playing track. | `MediaBridge.kt` |
| 12 | "Find my phone" is a single message. The phone stops itself after 30 s, and the Mac sends no second message. | `FindPhone.kt` |
| 13 | Ringer and volume are reported from a broadcast and a settings observer and never polled: one small `system` message when the link comes up, then one per change the user makes on the phone. | `SystemBridge.kt` |
| 14 | The Mac asks for the phone's clipboard when it needs it. The phone cannot read it in the background anyway, so the Mac sends `clipboard_request` when the panel opens or the user presses the button, and nothing runs on the phone in between. | `ClipboardBridge.macAskedForClipboard` |
| 15 | After a Disconnect, or with auto-connect off, nothing is dialled until the user asks. Otherwise, while disconnected, the manual address, eligible cached endpoint and remembered addresses use the existing backoff. On a LAN, mDNS runs on the first attempt after a network event or pairing request, then on every fourth attempt on the known network. With no cached endpoint it can run every cycle. Repeated Wi-Fi flaps inside 10 s do not restart the ladder. | `LinkService.dial` |
| 16 | The update check runs at most once a day, or once a week or month if set so. The phone asks when the app is opened or the link to the Mac comes up, never on a timer; the Mac asks at launch and from an hourly `NSBackgroundActivityScheduler` slot the system may defer. An automatic install downloads right after that check, only on an unmetered network and only while the check itself is on; it installs once the user has left the app. On mobile data, or on a phone older than Android 12, it asks instead, with one notification when the check ran in the background. | `UpdateCheck.kt` / `UpdateCheck.swift` / `Updater.kt` |
| 17 | Nothing is dialled on cellular alone unless a VPN is active or the Mac can be reached from other networks (PROTOCOL §7), on the same ladder. iroh runs on the phone only while such a dial or link is up. Its own keep-alive (every 5 s, 15 s to the relay) is fixed in the library. It also asked all four of its relays about the network again and again; both apps now keep two (`leaveSpareRelays`). A standing link on the emulator's mobile data went from 7.7 kB/s in its first 36 s to 2.7 kB/s in the minute after; the Mac at rest used 278 kB in two minutes with four relays and 128 kB with two. Direct VPN dials follow Android routing. LAN dials bind to Wi-Fi or Ethernet so a Wi-Fi network without internet can still reach the Mac. | `LinkService.lanNetworks` |
| 18 | A network the Mac was never reached on gets the slow ladder. The Mac's network is remembered as prefix and gateway. On any other network the 60 s screen-on ceiling does not apply, and mDNS runs once per network event instead of every 4th attempt. | `LinkService.onMacNetwork` |
| 19 | An identical re-post of a notification is not sent. If the title, text, actions and tier match what the Mac already shows, no message goes out; only the reconnect push resends it, silently. | `NotificationRelay.send` |
| 20 | The ongoing status notification is re-posted only when its text changes, not on every loop cycle. | `LinkService.note` |
| 21 | The Mac says when it goes to sleep (`sleep`, PROTOCOL §5). The phone goes to the 300 s ladder ceiling. With a cached endpoint on the known LAN, mDNS runs only every fourth attempt, or at once on the first refusal from that address, so a changed Mac port cannot strand the phone. The Mac keeps its port across listener restarts, so the cached endpoint usually still works. A network or screen event resets the ladder. | `Server.installWakeObserver` / `LinkService` / `ReconnectPolicy` |
| 22 | The clipboard request goes to one phone, and only while its screen is on. Opening the panel asks the phone the panel shows, at most every 2 s. A phone with its screen off ignores the request, so it launches no activity and posts no notification from a pocket. | `ClipboardWatcher.requestFromPhones` / `ClipboardBridge.macAskedForClipboard` |
| 23 | Turning the screen on triggers a dial only on the Mac’s known LAN, or anywhere with PROTOCOL §7 on. The cached address also gets tried with a VPN active. | `LinkService` screen receiver, `dial` |
| 24 | Only a volume or Wireless debugging setting wakes `SystemBridge`, and a media update that only changes the position schedules nothing. | `SystemBridge.settingsWatcher`, `MediaBridge.callback` |
| 25 | A replayed notification the Mac already shows is dropped on the Mac before the icon copy and the history write, so a reconnect costs the Mac almost nothing. The histories are written at most once a second. | `NotificationMirror.show`, `ClipboardHistory.record` |
| 26 | A notification's picture goes only on the full tier, only when it changed, and never above 512 KiB (128 KiB from away). There is one picture per notification (the big picture, else the last chat photo, else the large icon), scaled to 1024 px (192 px for an avatar) and JPEG encoded on the relay thread before the send. The phone keeps a digest of the scaled pixels per key, so an identical re-post, a text-only update or a reconnect sends no picture again. The title-only and off tiers never send one. | `NotificationRelay.newPicture`, `NotificationImage.kt` |
| 27 | SMS is read only when the Mac asks. The phone watches the SMS store only while the link is up and Messages is on, and a burst of changes becomes one `sms_changed` a second later. The Mac asks again only while its Messages page is open. | `SmsBridge.changed`, `Messages.changed` |
| 27a | Recent calls and contacts are read only when the Calls page opens. The call log is observed only while the link is up and the switch is on; contacts are not observed. | `CallBridge`, `PhoneCalls.changed` |
| 28 | Bluetooth calls hold one hands-free link to the selected phone while the feature is on; it is idle between calls and nothing polls it. With the feature off no link is opened. | `BluetoothCalls.bootstrap` |
| 29 | The Mac reports its internal battery at connect and when its power state changes; a new level alone waits for the next ping. One IOKit run-loop source serves all connected phones. | `MacPowerSource.swift` / `Server.swift` |
| 30 | A live activity goes out when it starts, changes or ends, at most once every 2 s for each one (at once when someone paused or changed it), and only when a whole percent, a text or the timer itself changed. A running timer is a single message: the Mac ticks, and only while its display is awake. | `NotificationRelay.scheduleLive` / `LiveActivity.kt` |
| 31 | The Mac's volume is watched only while a phone has its control page open, or shows a playing song of the Mac with its screen on. A finger on the trackpad sends at most one message per frame of the phone's display, and nothing while it rests. | `MacControl.watchSound` / `TouchPad.kt` |
| 31a | The phone's widget and its media controls show what the Mac plays without asking for it again and again: the Mac sends one message when the song changes, starts or pauses, and none for its volume unless the phone's volume buttons turn it. The cover goes out once per song. That runs only while the phone's screen is on, and only with Media shared or a widget large enough to show the song. | `MacWidget.watchSong` / `MacPlayerCard.refresh` / `MacControl.report` |
| 32 | The menu bar icon moves only when something changes: it fills when the phone connects and once when it is plugged in, a second at most. While the phone charges it shows a bolt and stands still. With Reduce Motion it never moves. | `MenuBarLabel` (`AndroMacApp.swift`) |
| 33 | macOS says when a Focus begins or ends. The check every 15 s for the times it does not runs only with Share Do Not Disturb on, and stops while the Mac's display sleeps or its screen is locked. | `DoNotDisturb.poll` |

## Costs deliberately pushed onto the Mac

- The Mac sends the ping. The phone sets up no `AlarmManager` / `WorkManager`.
- The Mac holds every session and pings each one. The phone never learns that other phones
  exist, and its side of the contract is the same whether the Mac has one paired device or
  several.
- The Mac polls the clipboard. macOS posts no notification for a pasteboard change, so polling
  `NSPasteboard.changeCount` is the only way (every 150 ms for three seconds after a modifier key or a click, since a copy follows one, every 500 ms while the Mac is in use, and every 2 s once it is untouched for 10 s, with timer tolerance so
  macOS can coalesce it). The poll is a Mach call that touches no disk, network or radio. It runs
  only while at least one phone is connected, automatic sending is on, and the display is awake
  and unlocked, so a MacBook on battery is not woken for a clipboard nobody can change. One
  poller feeds every phone, so a second device costs no extra polling. The ping timer carries
  15 s of tolerance too. A copy sent by itself is followed by one ping, so that one a dead connection swallowed
  goes out again, and after a change of network the Mac asks each phone once whether it is still there. As a result, clipboard history only accumulates while a phone is
  connected, which is the price of not polling when idle.
- The Mac has the server role, so the phone holds no listening socket.

### A trap in the test environment

The Android emulator bridges the clipboard with macOS in both directions. Text copied on the Mac
is written into the emulator and from there back into the Mac pasteboard, so `changeCount`
increases on every poll. A real phone has no such bridge. The echo breaker still keeps the last 5
strings for a few seconds, because protection based on a single value resets on the first match and starts a
ping-pong in an environment like this one.

## Measurement

### From inside the app (Mac → Settings → Advanced → Metrics)

The Metrics section puts numbers on the rules above. It shows uptime, messages sent and received,
messages per hour, total traffic, reconnect count, and the three most frequent incoming message
types.

The expected idle baseline is about 30 messages per hour per connected phone: the Mac sends a
`ping` every 240 s to each session (15/hour) and each phone returns the same number of `pong`s.
The counter is global, so two connected phones read ~60/hour. Notification and clipboard events add
to that. A much higher rate means a rule has been broken, for example a periodic timer has come
back on the phone or a notification has gone into a loop. The "most frequent" list shows which
feature produces the traffic.

The counters are kept in memory only; no content is stored.

### From the device

```bash
# Unplug the phone, turn the screen off, wait 30 min:
adb shell dumpsys batterystats --reset
# ... 30 min ...
adb shell dumpsys batterystats | grep -A4 "dev.andromac"
```

Measured on 25 December 2026 with test builds of 2.0 on a phone in daily use, connected to one
Mac: 6.6 mAh in 18 h 21 min on battery, 0.2% of what the phone used in that time. On the Mac, the app at
rest used 0.03 s of processor time in 45 s.

Look at the `Wake lock` total (a fraction of a second per notification that arrived with the screen off), the `wifi running` time and `Wakeup alarms`
(should be 0). If you see a measurable wakeup, rule 1 or rule 5 has been broken.

## Upgrade path (not needed yet)

- If the phone is on a different network for a long time, dropping the connection and waiting for
  a "Mac is nearby" signal from a BLE advertisement could be cheaper. BLE scanning costs more than
  an idle TCP connection, though, so this only pays off when Wi-Fi is switched off often.
- If clipboard polling starts costing measurable CPU, a `CGEventTap` for Cmd+C could replace
  `NSPasteboard`. For now that would be unnecessary complexity.
