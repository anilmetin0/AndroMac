# Changelog

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project
follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

The `## <version>` section matching the `VERSION` file is the notes of that stable release.
New entries go under `## Unreleased`, which becomes the next version's section when `VERSION` is
raised. Nightly builds list their commits instead.

## Unreleased

AndroMac 2.0 opens your phone's apps in windows on the Mac and shows what is under way on the phone in the menu bar. Both sides have a new design, with a faster and steadier link underneath.

### Before you update
- Update both the Mac and the phone. When the two run different releases, each says which side is behind.
- The auto-connect switch is gone. A phone you had disconnected connects again, and Disconnect now lasts an hour; use Forget for a phone you no longer want.
- AndroMac is now licensed under the GNU General Public License v3.0 or later. Everything published before 2.0.0 stays available under the MIT License.

### New
- **Phone apps in their own windows.** Click an app on the new Apps page, or choose Open in a Window on a notification, and the app opens in a large window with the phone's proportions. Several apps stand side by side. The phone's own screen stays as it was, on or off.
- **Live Activities.** Start a timer, a recording, a route or a delivery on the phone, or play a song, and it appears in the Mac's menu bar by itself, with the time left or the progress. Click it for the phone's own buttons. It leaves when it is over. Its own settings page switches single apps off or keeps them in the panel.
- **The phone's music in the Mac's own player.** What plays on the phone is in Control Center, answers the media keys and, on macOS 27.3 and later, takes the system's own place in the menu bar. Play and pause show at once.
- **Your phone as the Mac's remote.** Set the volume, mute it, turn the display off, lock it, or use the phone as a trackpad and keyboard. It shows what Music or Spotify plays there. The trackpad and keyboard stay off until you allow them on the Mac.
- **A new menu bar panel.** Ring, Screen, Messages and Send files sit in one row under the phone's name and battery. The apps you used last are one click away. Clipboard items and notifications open in place, several notifications at a time. The panel grows with what you open, and in two columns both lists open and fold together.
- **Notifications that work as on the Mac.** Cards stack by app, swipe away and show the phone's own buttons. Click one to see its whole text and a large picture. A right click mutes an app for an hour or a day, or delivers it quietly. A verification code takes one click to copy, or **Fill code** types it into the field you are in. Each app can notify under its own name, icon and group, such as Gmail instead of AndroMac. A banner has the action you most likely want, such as Reply or Fill code, one click away, and never Delete.
- **A new icon**, an Android phone in front of a Mac. It follows the light, dark, clear or tinted icon style of macOS 26 and later, and themed icons on Android 13 and later. Choose navy, graphite or light in Settings, on the Mac and on the phone. In the menu bar the phone is as full as your phone's battery, with a bolt on it while it charges.
- **The phone app from a QR code.** The Mac's first launch, and the panel until a phone is paired, show a code that downloads the app on the phone. If you start on the phone, its setup shows where to get the Mac app and can send you the link.
- **Signed and notarized.** The Mac app is signed with an Apple Developer ID and notarized by Apple, so macOS opens it without the extra step, and the Keychain stops asking after updates.
- **A new window.** The phone has its own page, and calls, notifications, clipboard and files open their settings beside the list. Every setting has one place, in the same order as on the phone, the menu bar has a Phone menu, and you can pick light or dark and an accent colour. New notifications are counted in the sidebar.
- **A battery widget** for the desktop and Notification Center, with every paired phone's level and connection. The medium size also opens Messages, Notifications, Clipboard and Apps.
- **Two home screen widgets on the phone.** One has the Mac's battery, what it plays, and buttons for the clipboard, files and the remote. The small one shows the battery as a ring.
- **Macs appear as they are found.** The phone's list fills in while you look at it, and a Mac it already knows is marked.
- **About this phone.** The phone's page shows its own home screen picture while Wireless debugging is on, and its wallpaper's colors otherwise, with its model, Android version, security update and address.
- **Encryption ready for quantum computers.** With macOS 26 or later the keys of every connection also come from ML-KEM-1024, so traffic recorded today stays closed to a future quantum computer. The two devices also share a secret of their own, so nobody can pose as one of them by working out its key.
- **Better protected on the Mac.** Your histories have a new random key in the Keychain, and they moved to a folder that macOS 15 and later keep other apps out of.
- **Licenses in the apps.** Both apps open the license texts of what they contain from their settings.
- **How long the battery has left.** Beside the percentage: until full while the phone or the Mac charges, until empty otherwise. The phone's page also lists temperature and charge cycles.
- **Updates as often as you like.** Both apps can look every day, every week or every month, or never.
- **Feedback in one click.** Settings on the Mac and the phone open the form for a problem or an idea. AndroMac still collects no usage data.
- **Updates you can follow.** A waiting update sits at the top of the panel, its window shows what changed and how far the download is, and the same notes open again after the restart, in English or Turkish.
- **File progress as a Live Update.** On Android 16 and later a file on its way shows its percentage in the phone's status bar.
- **What is playing.** The track over its cover's colours, with a progress bar you can drag, the player's own buttons such as shuffle and like, and a Sound section with the ringtone, notification and alarm volumes. Two fingers or the mouse wheel over a slider move it.
- **A new phone app** in Material 3 Expressive. A glass bar at the bottom leads to Home, Mac, Clipboard and Settings; home has what the Mac plays and the send buttons, settings are shorter, and large text and wide screens are supported.
- **Away from home.** Turn on **Reach this Mac from anywhere** and a paired phone finds the Mac on mobile data or another Wi-Fi, without a VPN or an account. It is off by default. Your own VPN, such as Tailscale, works too, with the steps shown on both sides. The Mac can stay awake while it is plugged in.
- **Calls on the Mac.** An incoming call shows on the Mac with Answer and Decline over Wi-Fi, without Bluetooth. To talk through the Mac, one switch finds the phone you paired over Bluetooth, or pairs it. A call shows in the menu bar and the panel with the contact's name, the time, mute, a keypad and a button that moves the sound between the Mac and the phone. You can call a number from the Mac too.
- **A Calls page.** Recent calls, your contacts and a keypad in the Mac's window. Turn on Recent calls and contacts on the phone; the Mac asks for them when you open the page and does not save them.
- **Permissions one after another.** On the first launch, Allow goes through a page's permissions and turns the page when they are done. macOS asks nothing before the page that explains it.
- **A guide through macOS's own settings.** Allow under Control this Mac opens the right list, and a small window beside it shows each step of the new way in macOS 27.3. On the phone, Accessibility and Do Not Disturb open at AndroMac.
- **What's new after an update.** Both apps show the highlights once, the first time you open them. On the phone, Settings → Changes lists what every version brought, also offline.
- **Unlock the phone from the Mac.** With its PIN saved behind Touch ID, a locked phone in another room opens when you open its screen on the Mac, and locks again when you close the window. Off by default.
- **Report a problem** in both apps saves a report without personal data and opens the form on GitHub with the versions filled in.
- **Several Macs.** The phone connects to the saved Mac of the network it is on, at home or at work. A Mac it already knows needs no code again, and a second phone can be paired right after the first.
- **Touch ID after a long break.** The phone's screen and apps open on the Mac only after Touch ID or the password when you have not unlocked both devices for a while. Ask every time or never, if you prefer.
- **Disconnect when you want.** One tap on the phone, in its notification or on the phone's page on the Mac keeps it away for an hour. Connect brings it back at once.
- **More control over notifications on the Mac.** Settings for each phone, a sound of your choice, a pause for all alerts, banners that show only the app's name, and silence while you use the phone. Histories can delete their old entries.
- **A page for each app's notifications.** Choose what the phone sends, how it shows on this Mac and which sound it plays, and see in a picture what its next notification will do. The apps you heard from last are on top, on the phone as well. What used to be called Title only is now App name only, because that is what it sends.
- **Settings that move together.** Turn notifications, the clipboard, media, Live Activities or the phone's battery on or off on one device and the other follows, also when it was away at the time. With more than one phone or Mac paired, each keeps its own.
- **Siri, Shortcuts and Spotlight.** Ask Siri to ring the phone, tell its battery, send it a text, show its screen or open one of its apps, or build these into your own shortcuts. In English and Turkish.
- **Shortcuts on the phone's icon.** Hold the AndroMac icon to send the clipboard or files, or to control the Mac.
- **Links open on the Mac.** Share a page from the phone's share sheet and it opens in the Mac's browser.
- **Do Not Disturb on both.** Turn on Share Do Not Disturb, and what you switch on the phone or the Mac happens on the other too, and ends there with it.
- **A quiet phone in meetings.** Turn on Silence the phone during calls and it goes silent while an app on the Mac uses a microphone, then gets its ringer back.
- **The phone's sound on the Mac**, without its screen.
- Right-click the menu bar icon to ring the phone, send files, mirror its screen or mute notifications without opening the panel.
- What you copy on the Mac leaves for the phone within about 0.15 seconds instead of up to 0.65, and a copy made while the link was down for a moment is sent when it returns. On the phone a copy is read at the first sign of it, not after a second message has had its turn.
- Pausing a timer or a song on the phone shows on the Mac in about 0.3 seconds, where a timer could take two. Countdowns read the same second on both.
- A button pressed on a live activity dims until the phone has answered.
- The live activity in the menu bar stays narrow: long texts are shortened, and a ringing call shows who is calling.
- A new notification leaves the phone 0.2 seconds sooner, also while its screen is off.
- A long notification opens whole in the panel: title, text and buttons stay in view, and only the text scrolls, fading at its edge. A quick action no longer covers the text.
- Corners in both apps and on the icon follow the same smooth curve as macOS.
- On macOS 26 and later AndroMac uses the system's own Liquid Glass and follows its settings, from the glass slider in Appearance to Reduce Transparency and Increase Contrast. With two or three phones, the panel's tabs slide under the finger as in Activity Monitor on macOS 27.
- One × under the pointer clears a notification, a clipboard entry, a stack or a whole list, as in Notification Center. On the phone a swipe clears a single copy.
- The phone's clipboard history opens a long text in place, and a link in the browser.
- Leave a page's settings or a page you reached through a link by swiping sideways with two fingers, with ⌘[ and ⌘], or with the toolbar buttons. ⌘F searches the list. Pages fade out softly under the toolbar.
- App icons and notification pictures are ready when the panel opens, instead of appearing a moment later.
- Screen mirroring shows every pixel and every frame of the phone's display, in H.265 where the phone has it. Lighter presets are a click away. The app comes with scrcpy 5.2 and offers verified updates.
- **A Files page** lists what you sent and received. Drag a file from it to another app, click it for a quick look, or drop files on it to send them. A notification's picture can be dragged out too.
- The panel can stand in two columns, with the notifications beside the phone. Choose it in Settings → General.
- Choose the folder for received files. Files sent together arrive under one notification.
- An alert when the phone is fully charged, and the Mac's battery on the phone.
- A keyboard setting for screen mirroring and app windows that types letters such as ş, ğ and ı.
- AndroMac is ready for more languages. The README shows how far each one is, and [TRANSLATING.md](https://github.com/anilmetin0/AndroMac/blob/main/docs/TRANSLATING.md) shows how to help.

Thanks to [nsozturk](https://github.com/nsozturk), who suggested Live Activities, code filling, opening links, the quiet phone and sound without the screen.

### Fixed
- Copies made on the phone reach the Mac without opening the panel, also when they are seconds apart or the link had silently dropped.
- A copy on a Samsung phone with Link to Windows no longer waits about four seconds for another app's message to go away.
- Newsletters, prices, card digits and order numbers are no longer offered as verification codes.
- A notification that arrives while the link is down for a moment, or has silently died, still shows a banner on the Mac within seconds.
- The banner's button is never "Cancel" or "Decline" alone: a question shows both answers.
- After a restart of the Mac, or a new address, the phone reconnects within seconds.
- A large file no longer drops the connection on a slow network, and a file that could not be sent is reported instead of vanishing.
- With several phones, one that joins the network no longer takes the panel, Messages and dropped files away from the phone in use.
- Notifications cleared on the Mac do not come back when the phone reconnects.
- A notification keeps its buttons on the Mac after a reconnect, also when Android has turned it silent since.
- An unsent text message survives a short disconnection.
- Forgetting a phone removes its notifications and waiting files; forgetting the last one clears both histories.
- Clear All in the panel asks first when it would clear the whole history.
- Quitting the windows with ⌘Q no longer closes a pairing or file prompt without an answer.
- An update waits until a call has ended.
- Text copied from a password manager is no longer shown in the panel.
- Files can be received on external drives that are not APFS, and an unplugged drive does not reset the chosen folder.
- Turning down the code of a new Mac keeps the phone paired with the one it had.
- The phone says so when a received file is damaged, shows one result for files sent together, and waits for a transfer to end before it installs an update.
- Long button titles on notifications move to the next line instead of being cut.
- Tapping the phone's AndroMac notification returns to the open screen instead of stacking another one with every tap.
- The phone app no longer reports that it keeps stopping after Android closed it in the background. Allow unrestricted battery use to keep the connection through that.
- The Mac keeps its notification and clipboard history while the screen is locked. Pictures that arrived then were lost.
- No other app can draw over the phone's pairing code or the Send to Mac question on Android 12 and later.
- A file shared while its Mac is away waits for that Mac, and is never offered to another one.
- An older copy on the phone no longer replaces what you sent or copied since.
- Choosing Bluetooth in the phone's call screen keeps the call on the Mac instead of sending it straight back.
- The phone's screen opens in front of other windows.
- Dragging files to the menu bar icon unfolds your phones from it. They follow the pointer and show when the file has arrived.
- Pictures and files dragged from Photos, Mail or a browser can be dropped on AndroMac too.
- Files still waiting for the phone are sent after AndroMac is quit and opened again.
- A pairing code follows the one the phone shows when the phone starts over, and a phone the Mac has forgotten says so instead of asking to pair again and again.
- A key pressed while you type elsewhere no longer answers a pairing or file question that has just opened.
- What a password manager copies on the Mac is marked as sensitive on the phone and stays out of its clipboard history.
- Pairing calls over Bluetooth is no longer reported as failed on Android 13 and later, and calls that dropped out of range connect again.
- A phone silenced for a call on the Mac gets its ringer back before the Mac sleeps or quits.
- Putting on headphones or pressing the Mac's play key no longer starts the phone's music long after you paused it.
- Calls over Bluetooth connect at the first try after the Mac or its Bluetooth was off.
- Forgetting a phone on the Mac no longer brings up a new pairing request at once.
- The welcome window on the Mac says when a phone still has to be paired, and the phone's setup explains why battery use matters.

### Performance
- Both apps use less memory for clipboard previews, notification pictures and icons, and the Mac stops checking the clipboard as soon as syncing stops.
- Away from the Mac's network the phone waits for a network change instead of retrying.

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
