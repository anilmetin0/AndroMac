# Changelog

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project
follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

The `## <version>` section matching the `VERSION` file is the notes of that stable release.
New entries go under `## Unreleased`, which becomes the next version's section when `VERSION` is
raised. Beta builds list their commits instead.

## 2.1.0

Talk on a call through the Mac over Wi-Fi, also on macOS 26 and later, and choose its microphone and speaker. Contacts come up as you type a name, and links open or copy with a right click. Showing the phone's screen takes fewer steps to set up. The Mac app also uses much less memory, and no longer quits when a text message arrives during a Bluetooth connection.

- On macOS 26 and later you can talk on a call through the Mac again, over Wi-Fi: press **On this Mac** on the call's card while the phone's Wireless debugging is on. Choosing **Bluetooth** in the phone's call screen does the same. Once the phone's screen has opened on the Mac, a call you answer or start there comes over by itself. The phone's own sound and microphone go quiet meanwhile. New, and it may not work on every phone.
- While a call is on the Mac, the phone's call screen shows the Mac as its Bluetooth device, and choosing the phone or its speaker there takes the call back. For that, turn on Calls → Speaker and mute once.
- Choose the microphone and the speaker of a call right on its card: while the call is on the Mac, press **On this Mac**. The change takes about a second and the call goes on. The same menu opens the Mac's Mic Mode, for Voice Isolation, and **Use phone audio** gives the call back to the phone.
- AndroMac no longer quits when a text message arrives on some phones while they are connected to the Mac for calls.
- An incoming call opens its card under the menu bar by itself, with Answer and Decline, instead of a notification whose buttons are hidden.
- With more than one phone, a call, its time, ring and mute belong to the right phone, also when two phones share a name, and cards say which phone they are from.
- A phone whose notifications are set to Off no longer shows its live activities on the Mac either.
- The Mac does less work while a song plays, a timer runs or a call is on.
- During a call, switch between the phone, its speaker and your headphones from the Mac, and mute yourself there. Turn it on once under Calls → Speaker and mute. Android 12 or later.
- Sending to the Mac from the share menu shows each file with its picture and size. On Samsung phones this and every other question of the app no longer touches the edges of the screen.
- The glass in the phone app's bottom bar rises and stretches on every tap.
- When someone sends several messages in a row, the notification on the Mac shows the unread ones together, not only the last.
- Calls over Bluetooth look up the phone's call service in a way macOS 26 and later answer, and keep trying when the phone refuses the first connection. The message after a failure says which setting to check on the phone.
- Showing the phone's screen takes fewer steps to set up: the phone shows them by itself and opens the Wireless debugging page directly. On Android 11 to 16 AndroMac can also turn Wireless debugging on again after a restart, once you allow it.
- A window of the phone closes at once with Stop, also while its picture stands still.
- With Clipboard off, nothing copied on the phone reaches the Mac any more while its sound plays there or its apps are open with the screen off.
- A call you dial on the phone shows its number on the Mac, not the phone's name.
- Type a name in a new message or on the keypad and your contacts come up, by name or number. A call you start on the Mac shows the contact's name at once, and Messages has a search.
- The settings beside Calls, Notifications, Clipboard and Files fit their column again instead of running past the edge of the window.
- A right click on a notification, a message or a copied text offers **Open Link**, **Copy Link** and **Copy Text**.
- When a notification says which button to tap, that button now shows on the Mac, such as the one that summarizes a call recording.
- The Mac app no longer fills memory while its panel and window are closed. In our test, 50 notifications used to add about 220 MB and now add 1 MB.
- A new wallpaper on the phone shows on the Mac at once, also on Samsung phones, where the old one could stay for days.
- With **Install updates automatically** on, new versions of scrcpy and its adb now go in by themselves too, and the Mac uses the newest adb it has.
- The phone's screen and a call's sound no longer go over Wi-Fi while an unencrypted debugging connection (`adb tcpip`) is open on the phone, through which somebody on the same network could get in. AndroMac closes it first where it can, after asking when that stops Shizuku, and otherwise says what to do. A phone with Android 10 needs a cable for its screen.
- Pairing also works while the phone uses a VPN that lets it reach the local network.
- Report a problem holds much more: a log that survives a restart, recent crashes, the settings and the steps of the Bluetooth connection. Saved on the Mac, it has the connected phone's part too. Names, numbers and addresses stay out, as before.
- The GitHub and Mac App Store versions of the Mac app now share your paired phones and settings, so switching between them no longer makes you pair again.
- With two players open on the phone, the Mac follows the one that plays, and a player that was opened before it had a song is no longer missed.

## 2.0.0 - 2026-12-27

Use your phone's apps on the Mac, answer calls there, and follow timers and deliveries in the menu bar. Both apps have a new design and connect faster.

### Highlights

- **Phone apps on the Mac.** Pick an app on the Apps page, or choose Open in a Window on a notification, and use it with your mouse and keyboard. Several can stand side by side.

![Phone apps on the Mac](https://raw.githubusercontent.com/anilmetin0/AndroMac/main/docs/images/apps-en.webp)

- **Live Activities.** Timers, recordings, routes, deliveries and music from the phone appear in the menu bar by themselves. A click shows their buttons.

![Live Activities in the menu bar](https://raw.githubusercontent.com/anilmetin0/AndroMac/main/docs/images/live-en.webp)

- **Calls on the Mac.** See who is calling and answer or decline over Wi-Fi. Paired over Bluetooth, you also dial from the new Calls page, and on macOS 14 and 15 you can talk through the Mac.

![An incoming call on the Mac](https://raw.githubusercontent.com/anilmetin0/AndroMac/main/docs/images/calls-en.webp)

- **Notifications that work like Mac notifications.** They stack by app, open in place and swipe away. Reply, copy a code or have it typed for you, and give each app its own name and icon if you like.

![Notifications in the Mac's window](https://raw.githubusercontent.com/anilmetin0/AndroMac/main/docs/images/notifications-en.webp)

- **From anywhere.** Turn on Reach this Mac from anywhere and the phone finds your Mac on mobile data or another Wi-Fi, encrypted from end to end. Off by default.

### New

- **A new menu bar panel** with Ring, Screen, Messages and Send files in one row, the apps you used last, and lists that open in place. It can stand in two columns, and you can hide the parts you do not use.
- **A new window.** The phone has its own page, each list has its settings beside it, and you can choose light or dark and an accent color. ⌘F searches, a two-finger swipe goes back.
- **The phone's music in the Mac's own player**, with the media keys, Control Center and, on macOS 27.3 and later, its place in the menu bar.
- **A page for each app's notifications**: what the phone sends, how it shows here and its sound. Mute an app for an hour or for today with a right click.
- **Summaries for stacked notifications**, written on your Mac by Apple Intelligence. Turn them on in Settings → Notifications.
- **A Files page** with what you sent and received. Drag files out of it, or drop them on it or on the menu bar icon to send them.
- **Sharper mirroring** at the phone's own resolution and frame rate, with the phone's sound, a keyboard for letters such as ş and ğ, and verified updates of the bundled scrcpy 5.2.
- **Siri, Shortcuts and Spotlight** ring the phone, check its battery, silence it, control its music, send it a text or files, or open one of its apps. The **Phone** menu has the same.
- **A battery widget** in three sizes, and the system's own Liquid Glass on macOS 26 and later.
- **Signed and notarized by Apple**, so macOS opens it without an extra step.
- **A new phone app** with a glass bar for Home, Mac, Clipboard and Settings. Home shows your copies, files and notifications on their way between the phone and the Mac. The theme can stay light or dark, and large text, narrow and wide screens are supported.
- **The Mac's music in the phone's media controls**, with its buttons, shuffle, repeat, position and cover, while Music or Spotify plays. The volume buttons then change the Mac's volume.
- **The Mac's remote.** A large trackpad with a keyboard, once you allow them on the Mac, and the Mac's volume, display and lock. What Music or Spotify plays is on the home screen.
- **Two home screen widgets**, shortcuts on the app's icon, and links that open on the Mac from the share sheet.
- **Your own Mac on the screen.** The home screen, the list of Macs and pairing show the Mac you have, from the MacBook Air to the Mac Pro.
- **A clipboard history** with a card for each copy, which opens long texts in place and links in the browser.
- **Set up in a few steps.** One code on the Mac downloads the phone app and another lets the Mac show the phone's screen, with nothing to type. Permissions come one at a time, and you make your choices before you pair.
- **Settings that move together.** Notifications, clipboard, files, media, Live Activities, battery and access from anywhere: change one on either device and the other follows, also when it was away at the time. With more than one phone or Mac paired, each keeps its own.
- **Do Not Disturb on both**, and a phone that goes silent while you are in a call on the Mac. Both are off until you turn them on.
- **Several Macs.** The phone connects to the one on the network it is on, without a new code.
- **How long the battery has left**, on both sides, and an alert when the phone is full. The last level stays in view while the other device is away.
- **Updates every day, week or month**, or never. After one, both apps show what is new.
- **Report a problem** saves a report without personal data and opens the form on GitHub.
- **Newer encryption**, designed to hold against quantum computers too, on macOS 26 and later.
- **A new icon** in six colors: navy, teal, forest, sunset, graphite and light.

### Faster

- A copy on the Mac leaves for the phone in about 0.15 seconds instead of up to 0.65, and a copy made while the link was down is sent when it returns.
- Pausing a timer or a song on the phone shows on the Mac in about 0.3 seconds.
- Both apps use less memory for pictures and icons, and the phone rests while it is away from the Mac's network.

### Changed

- **Nightly builds are now called Beta versions.** They still come out with every change, and your setting stays as it was. With Homebrew, `brew update` moves `andromac@nightly` to `andromac@beta`.
- Disconnect lasts until you choose Connect or restart AndroMac, the phone or the Mac. Connect automatically is a switch of its own.
- Pictures in notifications and album covers arrive sharper, and dragging a song's bar shows the new place at once.
- AndroMac is licensed under the GNU General Public License v3.0 or later. Everything published before 2.0.0 stays available under the MIT License.

### Security

- Somebody on the same Wi-Fi could make the phone accept a message of their own at the moment the Mac went to sleep or disconnected. The phone now takes nothing more from a connection that has ended.
- Pairing a new phone asks for Touch ID or the Mac's password, so nobody else at your Mac can add theirs. Turning away three unknown phones keeps new ones from asking for ten minutes.
- Before the phone's screen opens over Wi-Fi, AndroMac makes sure that it is your phone. While it is open the phone says so, and **Stop** there closes it.
- A locked phone can no longer be disconnected from its quick settings or notification.
- A key pressed while you type elsewhere no longer answers a question that has just opened. On Android 12 and later no other app can draw over the pairing code.
- Text copied from a password manager stays out of the panel and the phone's history.

### Fixed

- Copies made on the phone reach the Mac without opening the panel, also when they are seconds apart. With Link to Windows on a Samsung phone they no longer wait four seconds. If Android turns this off, as it does when you force stop AndroMac, the phone tells you.
- A copy that did not get through is sent again, and a reply that failed comes back with its text.
- A notification that arrives while the link is down for a moment still shows on the Mac within seconds and keeps its buttons.
- Newsletters, prices, order numbers and product names such as AVX-512 are no longer offered as verification codes.
- Android 15 and later hide sign-in codes from other apps. Link your Mac under **Permissions → Codes in notifications** and they arrive in full.
- The first notification of an app also shows that app's icon.
- Notifications cleared on the Mac do not come back, and Clear All asks first when it would clear the whole history.
- The phone reconnects within seconds after the Mac restarts, changes its address or its Wi-Fi network, as it can when its display turns off.
- The phone's screen runs smoothly over Wi-Fi, in a quality the network can carry, and opens about two seconds sooner. If the phone is locked, the Mac waits and opens the window once you unlock it.
- A large file no longer drops the connection on a slow network, files waiting for a device survive a restart, and a damaged or failed file is reported.
- Files can be received on external drives that are not APFS, and dragged in from Photos, Mail or a browser.
- With several phones, one that joins the network no longer takes the panel and Messages away from the phone in use.
- Forgetting a phone removes its notifications and waiting files. Turning down the code of a new Mac keeps the phone paired with the one it had.
- The Mac keeps its history while the screen is locked, with the pictures that arrive then.
- Calls over Bluetooth pair on Android 13 and later, connect at the first try and stay on the Mac when you choose Bluetooth on the phone.
- Putting on headphones or pressing the Mac's play key no longer starts the phone's music long after you paused it.
- The phone app no longer reports that it keeps stopping after Android closed it in the background. Allow unrestricted battery use to keep the connection through that.

### After the update

- If you installed 1.x from the DMG, download AndroMac 2.0.0 once and replace the old copy. From then on it updates itself. With Homebrew, run `brew update && brew upgrade --cask andromac`.
- macOS may ask for your Mac's password for the Keychain. Choose **Always Allow**, or the phone cannot connect.

## 1.12.0 - 2026-11-24

### Changed

- **Phone copies reach the Mac on their own.** Turn on AndroMac in the phone's
  Accessibility settings, and whatever you copy on the phone is on the Mac's clipboard about half
  a second later. You no longer need to open the menu bar panel first. The phone only notices the
  tap on Copy or the "Copied" message, then reads the clipboard once. It reads nothing on screen.
  Find it under Settings → Clipboard and Permissions on the phone. If Android stops it, the
  phone says so and the setting shows it as stopped: turn it off and on again. While it is on,
  the Mac can also ask for the phone's clipboard without "Display over other apps".
- **One tap to connect.** When the phone is not connected, tapping the Mac on the main screen
  connects it. The Connect now row is no longer needed for that.
- **Updates on their own.** The phone also checks for an update when it connects to the Mac, so
  automatic install works without opening the app. The Mac checks once an hour whether the
  daily check is due, so it no longer waits for the panel to open.
- **Earlier copies in the panel.** The menu bar panel shows the two copies before the latest;
  click one to put it back on the Mac's clipboard.
- **Low battery alert at 20%.** The alert now fires at 20% unless you picked another level.
- Mac: copies on the Mac reach the phone a little faster.

### Fixed

- Closing a notification on the Mac no longer removes it from the phone.
- Mac: Settings, Messages and the other windows opened from the menu bar come to the front.
- Phone: after an update the phone sometimes stayed disconnected until AndroMac was opened.
- Phone: copying a text again after the Mac's clipboard changed sends it again.
- Mac: opening the panel a second time within ten seconds now asks the phone for its clipboard again.

## 1.11.0 - 2026-11-22

### Changed

- **Files wait for the connection.** A file shared on the phone while the Mac is away, or sent
  from the Mac while the phone is away, is queued instead of refused. The phone says it is
  waiting for the Mac, the Mac panel says it is waiting for the phone, and the files go out as
  soon as the two connect. Sharing a file on the phone also asks the Mac to connect.
- **Pick the phone when dropping on the menu bar icon.** Drag files onto AndroMac's icon and your
  phones unfold under it; drop on one to send the files there.

### Fixed

- Mac: clicking a notification, such as "File received", no longer opens the AndroMac window.
  "File received" only shows the file in Finder.

## 1.10.2 - 2026-11-20

### Fixed

- Mac: opening Settings, Messages, the notification history or an update from the menu bar panel
  now closes the panel. It used to stay over the window until you clicked somewhere else.
- Mac: the pairing QR code and the release notes box have the same rounded corners as the rest of
  the app, and scrolled release notes stay inside the box.

## 1.10.1 - 2026-11-20

### Fixed

- A phone with auto-connect off stayed away until someone tapped Connect on it, even after
  Connect was clicked on the Mac. Clicking Connect on the Mac now reaches the phone on the same
  Wi-Fi, also with its screen off, and it connects within seconds. If the phone still does not
  come, the panel says to tap Connect on it.
- Android: cancelling the install dialog opened from the "Ready to install" notification no longer
  leaves the Updates screen stuck on "Ready to install", and the notification is removed once the
  update installs.
- Mac: clicking the "AndroMac was updated" notification opens Settings › Updates.

## 1.10.0 - 2026-11-19

### Changed

- **Authenticator codes reach the Mac.** **Never send sensitive content** is now off by default
  on the phone, so a code copied in an authenticator or password manager arrives on the Mac. It
  is pasted as concealed content and kept out of the history on both sides. Turn the setting on
  in Clipboard settings to keep such clips on the phone; a held-back clip now says so instead of
  "Mac not connected".
- The panel's notification rows highlight under the pointer, open and close more smoothly, and
  new notifications slide in. **Show all** is a row with its count.

### Fixed

- When the Mac app started after the phone, the phone could take up to several minutes to
  connect. The Mac now tells paired phones it is up, and they connect within seconds, also after
  the Mac wakes.

## 1.9.0 - 2026-11-12

### Changed

- **Files are accepted without asking.** **Accept files automatically** is now on by default on
  the phone and the Mac, so a second file no longer waits for the first to be accepted. Turn it
  off in the file settings to be asked first.
- The panel's actions (Ring, Test, Messages, Screen, More) lost their outlines and sit in equal
  columns, with simpler symbols.
- A notification's actions sit side by side in the history window, and symbols and the battery
  percentage change with a short transition instead of a jump (play and pause, copied, sent).
- **Quick send is the menu bar icon alone.** Dropping files on AndroMac's menu bar icon sends
  them to the selected phone. The Send to Android target that came up at the top of the screen
  during every file drag is gone.
- **Nightly builds on both sides.** Turning **Nightly builds** on or off on the phone or the Mac
  moves the switch on the other one too, while they are connected.

### Fixed

- AndroMac was missing from Finder's Share menu until it was switched on in System Settings.
  The Mac app now registers its Share extension and switches it on when it starts.

## 1.8.0 - 2026-11-10

### Changed

- **Banners and history per app.** The Apps page sets, for each app, whether the Mac shows a
  banner and whether it keeps the notification in the history, next to what the phone sends.
  Mute this app on a banner now turns that app's banners off; its notifications still reach the
  history.
- The menu bar panel names its actions (Ring, Test, Messages, Screen, More), its notification
  rows and pictures are smaller, and the phone switcher's highlight slides to the chosen phone.

### Fixed

- Opening the settings beside Notifications or Clipboard no longer pushes the sidebar out of the
  window and back; the window makes room first, and the settings slide in.

## 1.7.1 - 2026-11-04

### Fixed

- The settings beside Notifications or Clipboard stay open after a visit to Apps or Messages.

## 1.7.0 - 2026-11-04

### Changed

- **One window on the Mac.** Messages is now a page of the main window, at the top of the sidebar
  above Notifications, Clipboard and Apps; ⌘⇧M still opens it. The Notifications and Clipboard
  settings open beside their lists from the toolbar (⌥⌘I) instead of as separate pages of the
  same name.

### Fixed

- After the Mac woke from sleep or changed networks, the phone could wait minutes before
  reconnecting, until auto-connect was turned off and on again. The Mac now keeps its port, and
  the phone looks for the Mac again as soon as the old address refuses it.

## 1.6.0 - 2026-10-31

### Added

- **Messages.** SMS conversations in a Messages window on the Mac (⌘⇧M): read them, reply, or
  start a new text, sent through the phone's SIM. Off until it is turned on in the phone's
  Settings → Messages; contacts access only adds names. Nothing is stored on the Mac.
- Finder's Share menu can send files through AndroMac. A drop target appears when files are
  dragged to the top edge of the screen; it sends to the phone named on the target.
- Bluetooth call controls in Calls settings and the menu bar panel, with incoming-call
  notifications. Mac audio is attempted through HFP; unsupported audio stays on the phone.
- **Auto-connect on the Mac.** Each phone has a Connect automatically switch in the panel's More
  menu and in Settings → Devices. It is the same switch as the phone's: flip it on either side and
  the other follows as soon as the two are connected. A phone turned off on the Mac no longer
  redials all night.
- **Welcome window and setup.** The first launch of the Mac app, with no phone paired, opens a
  welcome window: it asks for Notifications, Local Network, Bluetooth and
  Microphone one by one, then connects the phone and sets up calls. Settings → General → Show
  welcome again opens it later. The phone has a matching setup: Required permissions,
  Recommended, Optional, then Connect. Settings → Help → Setup guide opens it again.
- **Bluetooth pairing for calls.** Pair in Settings → Calls, or in the welcome window, starts the
  Bluetooth pairing from the phone. Both screens show the same code, and the Mac connects calls
  once it is confirmed. The phone asks for a tap on its notification first.
  Pairing in macOS Bluetooth settings still works.
- Settings → Permissions on the Mac lists Notifications, Local Network, Bluetooth,
  Microphone and Keychain. On the phone, Permissions is grouped as Required, Recommended and
  Optional and has Calls on your Mac.

### Changed

- ⌘Q closes AndroMac's windows like ⌘W and the app keeps running in the menu bar. Quit is in
  the menu bar icon's right-click menu and the panel's power button.
- Settings on the Mac are reorganized: General, Devices, Notifications, Clipboard, Files, Calls,
  Screen mirroring, Permissions, Updates and Advanced. The Sync page is gone. Each sync switch is
  now at the top of its own page, and Battery and media sit in Devices. Network, Metrics and the
  privacy note moved into Advanced, and the QR code for the phone app moved to Devices.
- Settings on the phone are grouped as Connection, Features, App and Help. Features has the Media
  and Battery switches next to Notifications, Clipboard, File transfer and Calls on your Mac.
- Reconnection closes sockets on LAN loss and checks ping replies on the Mac. Discovery can
  recover a changed Mac port after sleep without toggling auto-connect.
- Disconnect, on the Mac or on the phone, turns auto-connect off on both. The panel shows such a
  phone as "Auto-connect off", with Connect right beside it.

### Fixed

- Text shared to AndroMac from another app now asks before it replaces the Mac's clipboard, and
  shows what will be copied (passwords stay hidden). Before, any app on the phone could change the
  Mac's clipboard without the user seeing it.
- A received file with a very long name no longer fails: the temporary download name now fits in
  one path component.

## 1.5.1 - 2026-10-05

### Changed

- Screen mirroring uses scrcpy 5.0 and adb 37.0.1. The video is decoded in hardware on the Mac, which
  takes far less CPU and battery.

## 1.5.0 - 2026-10-05

### Added

- **Phone actions in the notification history.** A notification's buttons (Reply, Mark as read
  and the like) show in the history window and in the opened panel row, so a notification closed
  by mistake can still be answered. They work while the phone is connected and the notification
  is still on it.

### Changed

- Closing a Mac notification that has phone actions leaves it on the phone, so its actions stay
  available in the history. Notifications without actions are still dismissed on both.
- Check now asks first. On both the Mac and the phone, a release found by Check now shows its
  version and notes and installs only when you confirm. The daily automatic check still installs
  by itself when automatic install is on.
- In the panel, a phone's More menu offers Disconnect only while the phone is connected, and
  Forget asks before it removes the pairing.
- In the notification, Disconnect is back after Send clipboard to Mac.

## 1.4.0 - 2026-10-01

### Added

- **Pick the Mac yourself.** Pair on the phone lists every Mac it finds on the network with its
  name and IP address, and only the one you tap is contacted, even when it is the only one.
- **Several Macs on one phone.** The phone remembers every Mac it has paired with. Settings →
  Connection lists them with their IP address and when each was last seen; tap one to switch to
  it, or Pair another Mac to add one.
- **IP address and last seen on the Mac.** Settings → Devices shows each phone's local IP address
  and, when it is offline, when it was last seen. The panel's offline card says when the phone was
  last seen, and the pairing window shows the IP address of the phone asking to pair.

## 1.3.0 - 2026-10-01

### Added

- **Disconnect from the phone.** While connected, the AndroMac notification has a Disconnect
  button before Send clipboard to Mac, and Settings → Connection has Disconnect in place of
  Connect now; once disconnected the notification shows Connect. The phone stays off the Mac
  until you connect again.
- **Connection tile.** Add AndroMac connection to Quick Settings to turn the link off and on with
  one tap.

### Fixed

- Mirroring wakes a sleeping phone before it starts.
- The panel's More and ringer menus, and its footer, use the panel's glass controls; an offline
  phone's More button keeps its full size.
- A link the notification cut off no longer gets an Open button.

## 1.2.0 - 2026-09-25

### Added

- **Copy code, everywhere it shows.** One-time codes are found with the rules Android itself
  uses (AOSP's notification OTP detector, with Turkish context words added), so a code needs a
  word such as code, OTP, şifre or kod near it, and dates and phone numbers never count. The Mac
  notification gets a Copy code button, as does the panel row.
- **Open a notification in the panel.** Click one to unfold its whole text, which you can select,
  with Copy text, Copy code and Open link under it.

### Changed

- **Nightly builds instead of betas.** Every change is published as a nightly build, named after
  its date and commit (for example AndroMac nightly 2026-09-25 (0964ea0)). Settings → Updates →
  **Nightly builds** follows them; stable versions come out as Latest straight away.
- **Ready for macOS 27.** The settings window's sidebar names its first group History, so the
  Clipboard and Notifications histories read apart from the settings pages of the same names,
  and the panel's phone switcher uses interactive Liquid Glass.
- **The panel's clipboard row has one button, Copy.** Sending the Mac clipboard happens on its
  own (or from the clipboard history), and files are dropped onto the panel.
- **No phone notification for every copy.** The phone's Show a notification setting for text
  from the Mac is now off by default; the notification still comes when the text could not be
  written to the clipboard.

### Fixed

- Notifications padded with blank lines, a mail's for one, no longer leave a tall empty row in the
  history.

## 1.1.0 - 2026-09-24

### Added

- **Your phone's screen on the Mac.** Press the mirror button on the phone's card and its screen
  opens in a window, with mouse, keyboard and sound. It runs over Wireless debugging or a USB
  cable, powered by [scrcpy](https://github.com/Genymobile/scrcpy) 4.1, which now comes inside
  the Mac app. The panel walks you through the one-time setup and can open the right setting on
  the phone for you. If adb is already installed on the Mac, AndroMac uses that one. Settings →
  Screen mirroring has sound, screen off, stay awake and a resolution cap.
- **Updates you can read, and that install themselves.** Before an update installs, a window
  shows what changed, folded to a few lines until you open it. With **Install updates
  automatically** on (the default), the Mac installs once nothing is open or running, and the
  phone once you leave the app, on Wi-Fi only. The
  phone installs on its own on Android 12 and later; older phones ask first. A Mac
  installed with Homebrew updates through `brew upgrade`. **Beta updates** follows the test
  builds published between releases.
- **Pictures in notifications.** A photo in a chat message, a notification's big picture or the
  sender's avatar comes along with the notification and shows as its thumbnail on the Mac, next
  to the app's own icon. Only for apps set to Full, only when the picture changes, and at most
  96 KB.
- **Links open from the notification.** When a notification carries a web address, the Mac
  notification has an Open link button, and the history and the panel show one next to it.
- **The project one tap away.** The GitHub mark next to the version, in Settings on the phone
  and Settings → General on the Mac, opens the repository; the Mac's Help menu adds Report a
  Problem.
- **Reset AndroMac.** Settings on both apps can erase everything the app keeps and start over.
- **Pick your Mac.** With several Macs running AndroMac on the same network, Pair asks which one.
- **Ready for Android 17.** Android 17 asks before an app may talk to devices on your network.
  AndroMac now asks for that permission and lists it as required on the Permissions card.

### Changed

- **A cleaner Mac panel.** Each phone's battery shows once instead of three times, spacing is
  tighter, and the controls sit in one row of buttons with a menu for the rest. On macOS 26 and
  later the panel, buttons and window use Liquid Glass. The window has a single sidebar for the
  histories and every settings page, and ⌘, opens Settings.
- **A Material 3 phone app.** New colours, cards, switches, buttons and dialogs, following your
  wallpaper's colours on Android 12 and later.
- **A simpler phone app.** Settings has its own screen behind the button in the top bar. The
  connection guide disappears once you are paired and stays one tap away under the info button.
  The status names the Mac you are connected or connecting to, and pairing shows the Macs the
  phone can see. A new clipboard history lists the last 20 texts sent or received, kept in memory
  only.
- **One signing certificate for the Mac app.** Release builds are now signed with AndroMac's own
  self-signed certificate instead of ad-hoc. They are still not notarized, so the first-launch
  step stays, and the Keychain can ask once after an update; answer **Always Allow**.
- **One AndroMac at a time.** Opening a second copy brings up the one already running.
- **Releases.** Each version has one stable release, and the builds in between are published as
  betas. Ordinary pushes never rebuild the stable release. Only a manual stable run or a commit
  with `[stable]` in its message re-publishes it, which moves its tag.
- **Easier on the battery.** The phone looks for the Mac only on Wi-Fi or Ethernet, and only on
  the network where it last found it. It goes quiet while the Mac sleeps, holds battery updates
  while the screen is off, skips repeated notifications, and ignores clipboard requests with the
  screen off. The Mac stops watching the clipboard while it is locked or asleep, and wakes up
  less often.
- **Encrypted history.** The notification and clipboard history on the Mac is now encrypted with
  a key tied to the Mac's identity in the Keychain. A 1.0 history is converted the first time
  1.1 opens it.
- **Pairing prompts default to Reject** on the Mac, since they can pop up on their own whenever
  something on the network knocks.

### Fixed

- A notification an app posts in two steps, the text and then the sender's photo, arrives once
  and whole instead of showing half of it first. The replay after a reconnect updates a
  notification in place and keeps its time, and a history row whose text grew no longer shows
  half a line until it is scrolled.
- Clearing the notification or clipboard history on the Mac no longer crashes the app.
- Mac notifications show AndroMac's icon instead of a blank one. The icon now also ships as an
  asset catalog, and an update swaps the app in one step, so the system never sees a
  half-copied app without an icon.
- In the Mac panel, a notification's picture shows on its own, without a grey plate behind it,
  and an offline phone's More button sits on the hint line instead of a row of its own.
- With several phones connected, files, notification replies, dismissals and media controls went
  to every phone instead of the right one. A second phone could also rename the first, and a
  stranger's pairing prompt could show a paired phone's name.
- A phone that was paired with your Mac could treat someone else's Mac on the same Wi-Fi as
  its own and warn that the key had changed. It now skips other Macs quietly.
- The Mac showed the phone's model code, such as "SM S926B", instead of its name.
- In the Mac window, clicking a page could shift the sidebar under the title bar, the ⋯ menu on
  a phone's card did not open, and Quit took two seconds.
- A phone that reconnected in the middle of a file transfer left the transfer stuck.
- Forgetting one phone on the Mac disconnected all of them.
- The phone could redial nonstop when the Mac hung up right after connecting.
- Any change to any Android system setting was sent to the Mac. Now only the ringer, volume and
  Wireless debugging are.
- Two messages sent at the same moment could arrive out of order and drop the connection.
- The Mac could end up listening twice after Try again or unpairing, and a locked Keychain at
  login made phones report a changed key.

### Security

- Phones were told apart by a short 32-bit fingerprint, which a paired device could brute-force
  to take another phone's place. The full key hash is used now.
- A phone forgotten in the middle of a handshake could keep a hidden session. Trust is checked
  again once the handshake ends.
- The phone ran notification actions the Mac asked for even on apps set to Title only or Off.
- A file name could hide its real extension behind Unicode direction marks. Both sides strip them
  now, and on Android a received APK or unknown file opens Downloads rather than the file itself.
- On Android 10 to 12L, "Never send sensitive content" missed the marker password managers set.
- The updaters could match the wrong line of the checksum file. They now need the exact file
  name, and on Android the installer accepts only this app.
- App icons are requested from, and accepted from, only the phone that sent the notification.

## 1.0.0 - 2026-09-07

The first public release. Your Android phone and your Mac talk directly over your own network:
no server, no account, and no third-party libraries on either side.

### Added

- **Battery.** The phone's level, charging state and temperature, with an optional percentage in
  the menu bar and a warning when it runs low.
- **Clipboard, both ways.** Copy on the Mac and it lands on the phone, automatically or when you
  press the button. Opening the Mac panel asks the phone for its clipboard, and the Quick Settings
  tile, the notification button and the share sheet send it too. Anything a password manager
  marks as sensitive stays where it is. The Mac keeps the last 50 entries, searchable.
- **Notifications.** Phone notifications show up in Notification Center with the app's icon.
  Reply, run actions and dismiss from the Mac, and dismissing on one side clears the other. Pick
  Full, Title only or Off per app. The filtering happens on the phone, so Off means nothing is
  sent at all. The Mac keeps the last 200, searchable, and puts one-time codes on a copy button.
- **Media and phone controls.** See what is playing and skip, pause or play from the Mac. Set the
  ringer and media volume, send a test notification, or make a lost phone ring for up to 30
  seconds.
- **Files.** Send from the phone's share sheet, or drop files on the Mac panel. The receiver says
  yes first unless you turn on auto-accept, every file is checked against SHA-256, and nothing is
  ever opened for you.
- **Several phones.** Pair more than one Android with the same Mac. Each gets its own tab and its
  own clipboard switch, and can be disconnected on its own.
- **Updates.** Both apps check GitHub at most once a day, verify the download against the
  published checksum, and install it themselves. One switch turns this off. The Mac app is also
  on Homebrew and the APK on Obtainium.
- **Easy on the battery.** The phone runs no timer of its own: the Mac checks the connection every
  240 seconds and the phone only answers. Settings → Metrics on the Mac shows how much traffic
  that really is.
- **English and Turkish** in both apps. A new language is one file per platform.

### Security

- Pairing uses a Noise-KK-style handshake over P-256 with AES-256-GCM. You confirm a 6-digit code
  on both screens, and it is built so that nobody on the network can forge a match offline, the
  weakness KDE Connect fixed in 2025.
- After pairing, each side pins the other's key. A changed key is refused and reported, never
  quietly accepted.
- Every session uses fresh keys, so recorded traffic cannot be decrypted later, and a replayed
  message closes the connection.
- The Mac limits unverified connections and pairing prompts, so a stranger on your Wi-Fi cannot
  knock a paired phone offline or flood you with prompts.
- Keys live in the macOS Keychain and the Android Keystore. Histories stay on the Mac and are
  deleted when you unpair. Logs never contain message content.
- The crypto is written twice, in CryptoKit and in JCE, and two scripts check on every push that
  both halves agree.
