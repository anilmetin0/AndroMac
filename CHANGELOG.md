# Changelog

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project
follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

The `## <version>` section matching the `VERSION` file is the notes of that stable release.
New entries go under `## Unreleased`, which becomes the next version's section when `VERSION` is
raised. Nightly builds list their commits instead.

## Unreleased

### Changed
- AndroMac is now licensed under the GNU General Public License v3.0 or later. Everything published before 2.0.0 stays available under the MIT License. Both apps show the copyright and carry the license text.
- **Android:** When GitHub limits update checks for a while, Updates says so and asks to try again in a few minutes, instead of saying the connection is down.
- **Mac:** With both lists open in the panel, the clipboard keeps about four rows and notifications get the rest.

- On Mac, Software Update shows the installed and available versions together, with scrollable release notes.
- The Mac uses less memory for single-line clipboard previews and stops checking the clipboard as soon as syncing stops.
- Android uses less memory when previewing long shared text and preparing large notification pictures. It keeps only recently used media button icons.
- Updates: a Mac copy signed for local testing can update to published builds; an update that will not install by itself is announced once with a notification, on the Mac and on the phone; the Mac checks through the system scheduler, and a phone that is up to date no longer asks GitHub again on every reconnect.
- Notification cards behave as in macOS Notification Center: under the pointer the × shows on opened cards too, the time gives way to ›, the first action waits at the corner, and the Notifications title offers Clear All for what the panel shows. Clear reads "Sil" in Turkish, as on macOS.
- With both Clipboard and Notifications grown, the menu bar panel grows taller too.
- Removed text that told nothing useful (storage and key details, the Bonjour service row, "Never saved to storage" on Android); a dropped connection now says it is reconnecting.
- An opened notification card shows the phone's actions as capsules at its trailing edge, as Notification Center does on macOS 26; Copy code, Copy text and Open link moved to the card's ⋯ menu. The × at a card's corner stays while the pointer moves onto it, so Clear can be clicked.
- With both Clipboard and Notifications grown in the menu bar panel, the two share its height: each keeps at least half and takes what the other leaves, and both scroll inside.
- An opened notification card or clipboard item lists its actions as Notification Center does, one full-width line each under a hairline, so none is cut short, and it opens with Notification Center's spring.
- The menu bar panel shows the last day's notifications and stacks only those that came one after another from the same app; older ones stay in the window's history. The panel stops well above the bottom of the screen and scrolls inside.
- The menu bar panel has a Settings button beside More. An opened section no longer sits on a grey bar, a notification card stays its normal shade once open, and pressed buttons darken as on macOS instead of shrinking.
- Swiping a notification or a clipboard item to clear it looks and moves the same in the menu bar panel and the window; the window's clipboard history can now be swiped too.
- In the menu bar panel, opening a notification, a stack or a clipboard item also opens its section, its chevron turned down, as clicking the section title does.
- Settings are regrouped: General keeps startup, language and appearance; Software Update holds the version and every update switch; Privacy & security holds encryption and permissions; Advanced holds network, metrics, setup and reset. Every row has a quiet icon, and Advanced no longer centres its headings and buttons.
- Mac banners are grouped per phone app in Notification Center instead of all under AndroMac, and an app's name no longer shows twice when it is also the title.
- In the window's Notifications, a card shows its phone actions even after the phone dismissed the notification, greyed with the reason on hover, as the panel does.
- Settings → Calls & screen now offers verified scrcpy updates. Install one when mirroring is idle. The bundled tools remain available as a backup.
- The sidebar, history filters, conversation rows and settings now share the panel’s spacing and text styles.
- The menu bar panel now has one row of phone shortcuts, a smaller player and an inline volume slider. Settings is in More.
- Clicking a mirrored notification opens its place in notification history.
- The panel's Sound module opens like Control Center's: the phone's ringtone, notification and alarm volumes, Ring, Vibrate and Silent as round toggles, and Sound Settings.
- The panel's height is rounded to whole points, so a fractional height can no longer abort the app.
- While the phone rings, the Ring tile turns into Stop; a tap stops the ring from the Mac.
- Panel notification cards are flat, as Notification Center's: a system fill instead of glass, an 18 pt corner, no rim or shadow; an opened stack's Show less and × are the system's glass buttons at one height.
- Rows, section titles and cards under the pointer lighten as the Battery menu's items do; before, the highlight was barely visible.
- The phone box and Sound are rounded less than the tiles, as Control Center's wide modules are; the phone switcher's selected segment is grey, not the accent colour, and readable in light mode.
- In the window's Notifications, a card's × sits on its own rounded corner, as in the panel, not off it between two cards.
- A scrolled notification list fades under its title without the blurred band.
- The panel's modules share Control Center's rounding and height: the phone box, the tiles, the track, the notification cards and a new Sound module with its title.
- Liquid Glass stays on the controls that float over content, as Apple's guidance has it: cards in the window, the sidebar's phone card, onboarding, pairing and update panels use the system fill; the Messages field is a capsule.
- Notification cards line up with the phone box and tiles above them; a stack's cards under the top one are narrower, as in Notification Center.
- Right-click Screen or Files for their settings.
- Ring, Screen, Messages and Files are Control Center's wide glass tiles, two by two, each with its state.
- A notification's corner × opens into Clear, or Clear All on a stack, under the pointer.
- General has Appearance (Light, Dark, Auto) and an accent colour, drawn as System Settings draws them.
- Messages looks like Apple Messages: grey initials or a person for a number, the list's own selection, full names.
- The phone switcher is the system's segmented control, with the Liquid Glass lens.
- Clicking the phone card in the window no longer makes the window grow; the phone badge is the same everywhere.
- Notification icons are Notification Center's size; actions are capsules; Clear stays on one line while swiping; the clipboard row's copy button is glass.
- Sidebar icons are coloured tiles by default.

- The track card's blurred cover no longer covers the buttons above it: Ring, Screen, the gear and ⋯ take clicks again.
- The phone volume slider stays where it is released instead of jumping back for a moment.
- When the Mac and the phone run different AndroMac releases, both say which side is behind, with an Update button.
- A long notification in the window shows four lines and Show more; its picture opens whole.
- Switching phones in the panel sizes the panel to that phone instead of keeping an empty gap.
- **Notifications as Notification Center shows them.** Each one on its own rounded card, lighter
  than the panel in both light and dark mode; several from one app stack, the cards under the top
  one edging out below it, and a click on them opens the stack under the app's name with Show less.
- The track card puts the controls in the middle under the track, with the player's own
  buttons (Spotify's shuffle and like, Apple Music's favourite) at either end.
- Ring, Screen, Messages and Files and the phone's heading tile are Liquid Glass, as Control
  Center's modules are.
- The trackpad ticks as a swipe passes the point where letting go clears the notification,
  and as a swiped row snaps open.
- Swiping a folded stack takes its edges along and Clear removes the whole stack.
- A click anywhere on a folded stack opens it, a click on its app's name folds it, and the
  whole Clipboard and Notifications title row grows the list, not only its chevron.
- After a Mac restart the phone no longer keeps a dead link: the Mac's knock makes it ping, and
  without an answer it reconnects within seconds.
- Notification cards follow Notification Center: the title in bold with the time at the far
  end, up to two lines of text, an opened stack headed by the app's name with Show less and a
  round Clear for the whole stack; its cards slide out from under one another.
- When the Mac's address changes it knocks on the phones that are away, so they look it up
  again instead of dialling the old address.
- Notifications stack by app across the whole list, as Notification Center groups them; the
  cards lose their outline. The track card shows a larger cover with the controls beside it
  on a deeper blur of the art; the letter badge on the cover is gone.
- Last seen: the Mac's sidebar card and the phone's home screen say when the other side was
  last connected. The panel's second Settings row is gone; the header's gear stays.
- An opened notification keeps its icon and title line, shows its whole text beside its picture,
  and puts its buttons in one row of equal widths, as Notification Center does.
- **The panel grows and shrinks smoothly** when a list opens or a row unfolds, instead of jumping
  to its new height. Rows scrolled under a section title fade and blur instead of being cut.
- **Album art on the Mac.** What is playing shows the track's cover, with the player's icon on its
  corner, over the same cover blurred into a backdrop. The phone sends it once per track.
- The round Ring, Screen, Messages and Files buttons light up less under the pointer.
- Settings → Advanced opens from its title too, not only from its arrow; Reset AndroMac sits on a
  row with what it does.
- **On the phone, Material 3 lists and corners.** Grouped settings rows use Material's segmented
  list, and cards take the theme's corner size.
- The phone app moves at the Mac app's speed: shorter, less bouncy animations.
- The phone asks for local network access when you tap Pair or Connect, not as soon as the app opens: Android 17 shows it as a list of devices to choose from.
- Settings on the phone has a Developer section that shares a bug report: versions, connection state and the app's recent log.
- On the phone, the sync tiles and every Settings row have an icon.
- **A plainer menu bar panel.** Rows on the panel's own material, as in the system's menus; glass
  only on buttons. The phone's name, state and battery share a line. Ring, Screen, Messages and
  Files are four round buttons with their names under them. What is playing sits as in Now
  Playing, with the volume and ringer under it. Each clipboard row shows which device it came from
  and when. To switch phones, click a name or drag the glass between them.
- **Auto-connect is always on.** The phone and the Mac connect by themselves whenever they share a
  network; the switch and Disconnect are gone on both sides. A phone that had it off comes back.
- **Settings say less.** The line under each page title and the notes that repeated a setting's
  name are gone. Phones come first on the Phones page; addresses and key fingerprints show only on
  hover.
- **A tidier phone app.** The home screen fits on one screen when connected: smaller Send to Mac
  buttons, one-line sync rows, no raw addresses. Settings screens drop developer terms.
- **More from the panel itself.** Clipboard rows and notifications open in place, with the
  whole text to select and Copy or Open link under it. "Show 2 more" grows a list inside the
  panel; the section title opens the full history in the window.
- **A page's settings open beside it without moving anything.** The window widens by the
  settings' width and the list keeps its place.
- **Notifications look and clear as in Notification Center.** In the window each one sits on its
  own glass card, with the app and time above the title. Swipe one left, in the window or the
  panel, and Clear appears beside it; a swipe across the whole row clears it at once. × on a
  card's corner under the pointer and Clear in the right-click menu do the same. Copies in the
  panel swipe away too, and a double click copies one, or a notification's code.
- Settings is one click away: a gear sits beside the phone's name in the panel. The phone's name
  there, and its card on top of the window's sidebar, open the phone's own page.
- While the phone charges, the menu bar shows a bolt beside its percentage, and the panel shows
  the battery with the bolt inside, as macOS does for its own.
- Files sent together arrive under one notification that names them all, on the Mac and on the
  phone; clicking it on the Mac selects every one of them in Finder.
- Notification cards keep the time in the same corner, and show their buttons only while the
  phone still has the notification. Long lines of dashes in a copied text shrink in the lists.
- The phone's page in the window holds its calls too, laid out as the settings pages are; the
  window lets the desktop show through, blurred. In the panel the phone heads it on a tile, the ×
  on a notification sits on the row's far corner, and a swipe uncovers a full-height Clear.
- Notifications from one app stack in the panel, as in Notification Center, with "2 more from …"
  under the newest. A right click offers Mute for 1 Hour, Mute for Today, Deliver Quietly, Turn
  Off and Notification Settings; a banner offers Mute for 1 Hour and Turn Off. A muted or quiet
  app's notifications still reach the list, with no banner and no sound.
- The panel's sections open like Other Networks in the Wi-Fi menu: a chevron that turns, the
  opened title on a faint bar. The Apps page picks Banner, Quietly or Off per app on this Mac, and
  shows a moon while an app is muted. The panel ends on an AndroMac Settings… row, as system menus do; a notification's × is back on its top-left corner with a bigger target, and rows fade as a list opens. In the window no row sits apart on its own card, and rows in the panel and the window light up under the pointer as brightly as a menu item. Long rules (-----) shrink in the panel's clipboard rows too.

### Fixed

- Copies made on the phone reach the Mac again without opening the panel. A link the network had
  silently dropped now reconnects within four seconds of the next copy, and a phone left with
  auto-connect off no longer stays away.
- Away from the Mac's network the phone stops retrying every few minutes and waits for a network
  change instead.
- Clicking a received file's notification shows the file in Finder without also opening the AndroMac window.
- Settings and the other windows open in front of the app you were in, also when they take a
  moment to appear the first time.
- Update, pairing, file and share windows come forward as an app's windows do: they take the
  focus and show in the Dock, ⌘-Tab and App Exposé.
- The menu bar panel closes when it opens a window, and a window that was already open shows
  where it is.
- A copy on the phone reaches the Mac without opening the panel more often: buttons such as
  "Copy link address" and "Kodu kopyala" count as a copy, and a copy made while the phone was
  still reconnecting goes once the link is back.
- Copies made a few seconds apart on a Galaxy phone all reach the Mac, and a copy goes as soon
  as the phone shows "Copied". Before, a second copy within 8 seconds was dropped.
- Stopping AndroMac from the phone's Active apps list no longer turns off copy sync until
  Accessibility is toggled. With the permission granted once over adb (`adb shell pm grant
  dev.andromac android.permission.WRITE_SECURE_SETTINGS`), the app turns it back on itself.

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
