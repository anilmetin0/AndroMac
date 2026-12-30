# AndroMac guide

[Install](#install) · [Pairing](#pairing) · [Away from home](#away-from-home) · [Features](#features) · [Settings](#settings) · [Troubleshooting](#troubleshooting)

Türkçe: [GUIDE.tr.md](GUIDE.tr.md)

## Install

Both apps are on the [releases page](https://github.com/anilmetin0/AndroMac/releases/latest). The Mac
app needs an Apple chip and does not run on Intel Macs. The same APK works on every phone with
Android 10 or later.

### Mac, macOS 14 Sonoma or later

With [Homebrew](https://brew.sh). The tap lives in this repository, so it is added by URL and
Homebrew asks you to trust it:

```bash
brew tap anilmetin0/andromac https://github.com/anilmetin0/AndroMac
brew trust anilmetin0/andromac
brew install --cask andromac    # or andromac@beta to try new versions early
```

Without Homebrew, download `AndroMac-<version>-macOS-arm64.dmg`, open it and drag `AndroMac.app` to
**Applications**.

On first launch:

1. If you used AndroMac 1.x on this Mac, enter your Mac's password at the Keychain prompt and choose
   **Always Allow**. If you decline, phones cannot connect until you restart AndroMac and allow it.
2. Answer **Allow** to the Local Network prompt. Without it the phone cannot find the Mac.
   The [welcome window](#first-launch) asks for it too.
3. AndroMac lives in the menu bar, not the Dock. Click its icon, a phone in front of a Mac, to open the panel.
   The phone in the icon is as full as yours, empty while it is away, and has a bolt on it while
   yours charges.
4. Optional: Settings → General → **Open at login**.

### Android 10 or later

On the phone, open the [releases page](https://github.com/anilmetin0/AndroMac/releases/latest),
tap `AndroMac-<version>-android.apk`, and allow installs from your browser when Android asks.
Google Play Protect may warn about the file or block it, because an app from outside Google Play that can read
notifications and texts is rare. Go on only if the file came from this repository or its site. If it leaves you no
way to go on, install it from a Mac as below.
If a Samsung refuses the file, turn off **Auto Blocker** in its **Settings → Security and privacy**, install,
then turn it on again.

The Google Play version leaves out messages, call history, automatic copies, **Display over other apps** and
updates inside the app. For those, install the version from the site over it; the pairing stays.

From a Mac, with the phone connected over adb and [GitHub CLI](https://cli.github.com) installed:

```bash
gh release download --repo anilmetin0/AndroMac --pattern '*-android.apk'
adb install AndroMac-*-android.apk
```

Then open AndroMac. The [setup](#first-launch) walks you through the permissions:

1. While a required permission is missing, a card at the top of the main screen names it. Tap a
   line to open the right system screen. The cross hides the card until something else goes
   missing. The full list is in Settings → Permissions, grouped as Required, Recommended and
   Optional:
   - **Local network access**, required on Android 17 and later. Without it the phone cannot find
     or reach the Mac. Android lists it under Nearby devices.
   - **AndroMac notifications**, required on Android 13 and later, for the app's own
     notifications.
   - **Notification access**, required, for notification mirroring and music info.
   - **Unrestricted battery**, recommended, so Android does not cut the connection while the
     screen is off.
   - **Calls on your Mac**, optional, the Nearby devices permission that lets the phone pair with
     the Mac over Bluetooth for [calls](#bluetooth-calls). Android 12 and later.
   - **Do Not Disturb access**, optional, so the Mac can silence the phone.
   - **Display over other apps**, optional, so the Mac can fetch the phone's clipboard without
     you tapping a notification first.
2. On Android 13 and later the notification access switch is grayed out for apps installed from a
   file. Try it once, then go to **Settings → Apps → AndroMac → ⋮ → Allow restricted settings**
   and try again. If there is no ⋮, open that page from the phone's Settings yourself.

[Obtainium](https://github.com/ImranR98/Obtainium) can install and update the APK from the
releases page. Add `https://github.com/anilmetin0/AndroMac` as an app, or open
[obtainium://add/github.com/anilmetin0/AndroMac](obtainium://add/https://github.com/anilmetin0/AndroMac)
on the phone. Obtainium follows stable releases. For beta versions, turn on **Beta versions** in
the app's update settings instead.

### First launch

Started on the phone? Until it sees a Mac, **Get AndroMac for your Mac** on the last step and on
the main screen shows the address to open on the Mac. Tap it to send yourself the link.

Each app opens a short setup once, when it has no pairing yet. **Skip** leaves it at any step, and
the permissions you skipped stay in Settings.

On the Mac, a welcome window opens in the middle of the screen. It starts with a QR code
that downloads the app on the phone, then goes through **Allow access**
(Notifications, Local Network, and Bluetooth and Microphone for calls),
**Your choices** (remote access, opening at login, automatic updates), **Connect your phone**,
**Calls on your Mac** and a summary. macOS asks nothing before that page: **Allow**
at the bottom goes through its questions one after another, and the one on a row asks for that row or
opens the matching System Settings pane. Open it again with Settings →
General → **Setup guide**.

On the phone, the setup goes through a welcome, **Required permissions**, **Stay connected** and
**Optional** (calls, SMS, recent calls and contacts, Do Not Disturb access, Display over other apps,
Accessibility), then **Your choices** and **Connect to your Mac**. **Allow** asks for a page's permissions one after another and
turns the page when they are done; come back from a settings screen without turning it on and it stops there. A step whose permissions are all granted is skipped. Open it again with Settings →
Help & about → **Setup guide**.

### Updates

Both apps check for updates once a day and can install them on their own. **Settings → Updates**
on either side has **Check for updates** (every day, week or month, or never), **Install updates automatically** and **Beta versions**. Moving
**Beta versions** on one side moves it on the other while they are connected. The
Mac also has **Check now**. On the phone one button checks, downloads or installs, depending on
what is pending. A new version is offered with **Install now**, **Later** and **Skip this
version**.

Before installing, the app checks the download against the published file and
stops if they differ. The Mac replaces itself and restarts. On the phone,
Android's installer asks you to confirm. A Mac installed with Homebrew updates through
`brew upgrade`.

The update check and the download go to GitHub. Everything else stays between your phone and
your Mac. Turn the check off in Settings → Updates if you prefer to update by hand.

## Pairing

1. Open AndroMac on the Mac. Make sure the phone and the Mac are on the same Wi-Fi network.
2. Tap **Pair** on the phone. It lists the Macs it finds on the network, each with its name and IP
   address. Pick yours. If yours is missing, tap **Search again**.
3. The Mac's pairing window shows the phone's IP address. Both screens show the same
   6 digits. If they match, confirm on both. If they do not match, reject.

After that the phone reconnects on its own whenever the network comes back.

While unpaired, both apps show a short checklist so you can see which step is stuck:

| Step | On the phone | On the Mac |
|---|---|---|
| Is the app open on the Mac | `Mac seen on the network` or `not found` | `This Mac is visible on the network` |
| Same network | `Phone: 192.168.1.42` | `This Mac: 192.168.1.5` |
| Pair | `Ready` or `Finish the steps above` | Waiting for the phone |

If it still does not connect, **I can't connect** at the bottom of the checklist opens a live
diagnostics screen: the phone's address, whether the Mac was seen, the connection state, the app
version, and fixes for common problems. Settings → Advanced on the Mac shows the Mac's name and address.

On the Mac, the pairing window always starts on **Reject**, so a phone can only pair after you
click **Pair**.

### Away from home

Pair on the same Wi-Fi first. After that there are two ways to reach the Mac from another network. The built-in
connection is enough for most people. Tailscale is the better choice if you already use it, or if your Mac has a
macOS older than 14.5. Both can be on: the phone then tries the VPN first.

#### Built-in connection

Turn on remote access and let the phone connect once at home: on the Mac under
**Settings → Phones → Away from home**, or on the phone. The other device follows. From then on it finds the Mac on mobile data or any
other Wi-Fi. This needs macOS 14.5 or later and a phone with a 64-bit processor,
as nearly all have.

A sleeping Mac cannot be reached. **Keep this Mac awake on power**, on the same page, stops it from
sleeping by itself while it is plugged in. Closing the lid still puts it to sleep.

The two devices are connected by [iroh](https://www.iroh.computer), directly when their networks allow it and
otherwise through one of its servers. Those servers see the internet addresses of both and how much is sent.
They cannot read it: AndroMac's own encryption, with the keys from pairing, runs inside. With the switch off,
which is the default, AndroMac never contacts them. On mobile data, files and pictures count toward your plan.
Screen mirroring needs the phone and the Mac on the same network.

#### Tailscale or another VPN

The steps are also in both apps, on the same page:

1. Install Tailscale on the phone and the Mac and sign in to both with the same account. Another VPN of
   your own works too.
2. Connect once with the VPN on at both ends. The phone learns the Mac’s VPN address by itself.
3. Leave home. With the VPN on and the Mac awake, the phone finds the Mac.

Nothing is opened to the internet, and AndroMac’s own encryption stays on inside the VPN.

A new Tailscale account needs no other setting. If the phone still does not connect, check these:

- On the Mac, **Allow incoming connections** is on in Tailscale's settings. It is on by default.
- On the phone, AndroMac is not selected under Tailscale → **App-based split tunneling**.
- Neither device has been signed out. Tailscale signs devices out after a while; choose **Disable Key
  Expiry** for both on its [Machines page](https://console.tailscale.com/admin/machines) before a long trip.
- If you changed Tailscale's access rules, they let the phone reach the Mac.

You can also give the phone the address yourself. On the Mac, open **Settings → Phones → Away from home → If the
VPN does not connect** and copy the VPN address with its port. On your phone, go to **Settings →
Advanced → Mac’s address**, paste it and tap **Save**. You can also enter a MagicDNS hostname.
If you specify an IPv6 address with a port, use `[address]:port`. Clear the field to return to
automatic discovery.

### Several Macs

A phone can be paired with more than one Mac and is connected to one of them at a time. Pair each
one with **Pair another Mac** in Settings → Connection on the phone, which also lists the saved Macs.
Tap one to switch to it; no code is needed again.

At home and at work it switches by itself: on the network of another saved Mac, the phone connects
to that one. On the network of the Mac in use it waits for that Mac, even while it sleeps. A file
you share while a Mac is away waits for that Mac and goes to no other.

### Staying connected

The phone connects to the Mac by itself whenever both are on the same network, or on the VPN.
When the link drops it tries again at once, then less and less often to save battery.
**Disconnect** keeps it away until you choose **Connect** on either side, or restart AndroMac, the phone or the
Mac. On the phone it is on the home screen, in the notification and in Quick Settings, on the Mac in the phone's
**…** menu. To connect only when you ask for it, turn off **Connect automatically**: Settings → Connection on the
phone, Settings → Phones on the Mac.
To stop using a phone with this Mac, forget it in Settings → Phones.

## Features

| Feature | Direction | What it does |
|---|---|---|
| Battery | Phone to Mac | Level, charging state, time left and temperature. While the phone is away the last level stays, with what is left of the time. Optional percentage in the menu bar, and a warning when the level drops below the threshold you set in Settings → Phones. |
| Clipboard | Mac to phone | Sent as you copy (the settings button on the Clipboard page), or by hand with Send to phone in the clipboard history. If the phone cannot write to the clipboard in the background, it shows a notification with a Copy to clipboard button. Text that a password manager marks as hidden is never sent. |
| Clipboard | Phone to Mac | The Mac asks for it when you open the panel. The phone also sends it whenever you open AndroMac on the phone. You can send it yourself with the Quick Settings tile, the notification button, or the share sheet. A link you share from the share sheet also opens in the Mac's browser; turn that off in the settings of the Clipboard page. See [why it works this way](#why-the-phone-clipboard-is-fetched). |
| Clipboard history | Mac | The last 50 entries from both sides. Search, click to copy, right-click to send back to the phone. × or a swipe to the left clears an entry. |
| Notifications | Phone to Mac | They show up in Notification Center with the app's own icon. You can use their actions, including inline reply, from the Mac. Clearing one on the phone clears it on the Mac; clearing it on the Mac leaves it on the phone. |
| Main switches | Both ways | Notifications, clipboard, media, Live Activities, the phone's battery, files and remote access are switched on or off for both at once, on whichever device you do it, also while the other is away. With a second phone or Mac paired, each keeps its own switches. |
| Per-app setting | Both ways | Everything, App name only, or Nothing, set from either device. App name only shows that something came; the title and the text stay on the phone. What an app plays shows on the Mac only on Everything. |
| Live Activities | Phone to Mac | Timers, directions and deliveries under way on the phone, in the menu bar for as long as they last. See [Live Activities](#live-activities). |
| Filtering | Phone | Group summaries, other ongoing notifications and silent ones are skipped. Mirroring can be limited to when the phone is locked. |
| Notification history | Mac | The last 200 entries, searchable, kept only on the Mac. |
| Media | Both ways | Title, artist and app of what is playing on the phone, with previous, play/pause and next on the Mac. It is also in the Mac's own Now Playing, so Control Center and the media keys control it while it plays and for a minute after a pause. A song from Music or Spotify on the Mac shows in the phone's own media controls, with the same buttons, shuffle and repeat, its position and, from Music, its cover. While it plays, the phone's volume buttons change the Mac's volume. **Settings → Media** on the phone has a switch for each of these. |
| Find my phone | Mac to phone | The phone rings at alarm volume and vibrates for up to 30 seconds. Found it, a second press, or the timeout stops it. |
| Calls | Both ways | Recent calls, contacts and a keypad on the Calls page of the Mac's window (⌘⇧K). The last 200 calls and up to 5,000 contacts. Off until you turn it on in the phone's Settings → Calls. Nothing is stored on the Mac. See [Bluetooth calls](#bluetooth-calls). |
| Phone controls | Mac to phone | Ringer (ring, vibrate, silent) and media volume from the panel, plus a test notification. Silencing needs Do Not Disturb access on the phone. |
| Files | Both ways | Share from the phone's share sheet and confirm the names, or drop files onto the Mac panel. Files sent while the other side is away wait and go out once it connects. Files are accepted without asking; turn auto-accept off to be asked first. Files go to Downloads by default (change this in the settings of the Files page), are checked when they arrive, and are never opened for you. |
| Messages | Both ways | SMS conversations on the Messages page of the Mac's window (⌘⇧M, or the message button on the phone's card): the 50 most recent conversations, the last 200 texts of each, replies and new texts sent through the phone. SMS only, no MMS, RCS or chat apps. Off until you turn it on in the phone's Settings → Messages. Nothing is stored on the Mac. |
| Several phones | Mac | More than one phone can be connected at once. The panel shows them as tabs. Each one can be disconnected on its own and has its own clipboard switch. Settings → Phones lists every phone with its IP address and when it was last seen, and is where you forget one. |
| Several Macs | Phone | A phone can remember more than one Mac. It switches by itself between networks, or in Settings → Connection. |
| Verification codes | Mac | When a notification contains a one-time code, the Mac notification gets a **Fill code** button, and the panel shows a copy button for it. With **Button on a banner** set to the Options menu, the notification has **Copy code** too. Fill code types the code into the field you are in. It needs the same macOS permission as the [trackpad and keyboard](#control-the-mac-from-the-phone); until you allow that, the code is copied and AndroMac shows you the way to the permission. Click into the field before you press the button. A code needs a word such as code, OTP, kod or şifre near it. Copied codes do not go into the clipboard history. On Android 15 and later a code arrives as "Sensitive notification content hidden" until you link the Mac: pair it over Bluetooth ([calls](#bluetooth-calls)), then allow **Codes in notifications** under Permissions on the phone. |
| Battery widget | Mac | Right-click the desktop, choose **Edit Widgets** and search for AndroMac. It shows up to four paired phones with their battery, the time until full while charging, and when a phone that is away was last here. The large size always has shortcuts to the pages; the medium one has them with up to two phones. A dot on the bell means new notifications. For the clear glass look, set the icon and widget style to **Clear** in System Settings → Appearance (macOS 26 and later). |
| Mac widget | Phone | Hold the home screen, choose **Widgets** and search for AndroMac. **Mac** shows its name, battery (the last one while the Mac is away) and what it plays, with buttons for the clipboard, files and the remote. **Mac battery** shows the battery as a ring. Hold a widget to resize it: the smallest is only the ring, and from a height of about two rows **Mac** also shows the song with its buttons. |
| Metrics | Mac | Messages per hour, traffic, reconnects and the most common message types. |
| Phone apps | Phone to Mac | A phone app in its own window. See [A phone app in its own window](#a-phone-app-in-its-own-window). |
| Screen mirroring | Phone to Mac | The phone's screen in a window, with mouse, keyboard and sound, over Wireless debugging or USB. See [Screen mirroring](#screen-mirroring). |
| Updates | Both | Each app checks once a day, or as often as you choose, and installs updates itself. See [Updates](#updates). |

### Send files from the Mac

In Finder, select up to 50 files, right-click and choose **Share → AndroMac**. Choose the phone
in AndroMac and click **Send**. If the share target is hidden, enable AndroMac under
**System Settings → General → Login Items & Extensions → Sharing** (the location varies by macOS version).

For a quick send, drag files onto AndroMac's menu bar icon. Your phones unfold under it; drop
the files on one to send them there. Dropped on the icon itself, they go to the phone selected in
the panel. A phone that is not connected gets them once it connects; until then the panel says
it is waiting.
Dropping files on the panel and the file picker work too. Folders and files larger than 4 GB cannot be sent.
The phone asks before receiving only when its **Accept files automatically** setting is off.

The **Files** page of the window lists the last 100 files sent and received. Click a file
for a quick look, drag it to another app or a folder, or right-click it for **Show in Finder** and
the rest. Drop files on the page, or on **Files** in the sidebar, to send them. Clearing the list
leaves the files where they are.

### Bluetooth calls

You see who is calling on the Mac as soon as the phone is connected and has notification access.
You can answer, decline and hang up from there over Wi-Fi, and you talk on the phone.

To start calls from the Mac, the phone has to be paired with it over Bluetooth once. AndroMac can do that for you:

1. On the phone, allow **Calls on your Mac** (Nearby devices) in Settings → Calls or Settings →
   Permissions.
2. On the Mac, open **Calls**, press the settings button at the top right and turn on **Calls on this Mac**. The welcome
   window has the same switch. If the phone is already paired in macOS Bluetooth settings, it connects
   now and you are done.
3. Otherwise the phone shows a notification naming your Mac. Tap it: the phone starts the Bluetooth
   pairing, asking for Nearby devices first if needed. Both screens show the same code; confirm it on
   both. The Mac then connects calls by itself, and again whenever the phone comes back.

Nothing pairs until you tap that notification, so a Mac cannot pair the phone with something else.
Pairing gives up after two minutes; **Connect** starts it again. You can also pair the phone by hand in
macOS Bluetooth settings, and AndroMac finds it there.

The phone's Bluetooth has to be on. An incoming call then opens a card under the menu bar by itself, with **Answer** and **Decline**; it is a
[Live Activity](#live-activities), and stands in the panel and Notification Center too. With Live Activities off, or while a Focus is on, there is the notification alone. It rings for up to half a minute, or plays the notification sound you chose. On macOS 14 and 15, when you answer on the Mac you talk through its microphone
and speakers, or the headset chosen in the Mac's Sound settings. The card shows who it is and how long the
call has lasted, with **Mute**, **On this Mac** to move the sound between the Mac and the phone, a
**Keypad** and **End call**. The contact's name comes from the phone's own call notification, so without
notification access you see the number.

To call someone, open **Calls** in the window (⌘⇧K, or the menu bar icon's right-click menu). **Recents** and
**Contacts** are on the left, the keypad on the right. A click on a row puts its number on the keypad;
the green button calls. You can also type a name above the keys and pick the contact. The two lists come from the phone once you turn on **Recent calls and contacts**
there, under Settings → Calls. The Mac asks for them when the page opens and does not save them. The Google Play version of the phone app does not read the call log and leaves the two lists out.
Codes with * or # are not dialed, because some of them change your line, such as call forwarding.

To use the phone numbers on web pages, press **Open here** next to **Phone number links** in the settings of the Calls page. A number you click
then appears on the keypad, and nothing is called until you press the green button.

A call you answer or start on the Mac is talked on there. One you answer on the phone stays on the phone: choose **Bluetooth** in
the phone's call screen, or **On this Mac** here, to move it to the Mac.

Hearing the call through the Mac needs the microphone permission. On macOS 26 and later the system no longer
hands a call's sound to apps over Bluetooth, so **On this Mac** brings it over Wi-Fi: the phone needs Android 13 or
later, the same network and the debugging connection that [the phone's screen](#screen-mirroring) uses. Once that screen has opened on this Mac,
the calls you answer here come over by themselves, a second or two after you pick up. While the call is on the Mac
the phone's own sound and microphone are off, which the phone shows as muted: the other side hears the Mac's microphone. Both come back when the call ends or when you choose **Use phone audio**.
On a Samsung keep **USB debugging** on as well: without it the earpiece plays on.

With [**Speaker and mute**](#speaker-headphones-and-mute) on, the phone's call screen shows the Mac as its Bluetooth device while the call is here. Choose the
phone or its speaker there to take the call back.

Press **On this Mac** during the call to choose its microphone and speaker. The choice is for calls only and is remembered; without
one, calls use the devices in the Mac's Sound settings. If you unplug a chosen device, the call goes on with those. **Mic Mode…** in the same menu
opens the Mac's own panel, where Voice Isolation keeps the noise around you out. A call that comes over Bluetooth on macOS 14 and 15 always uses the devices in the Sound settings.

AndroMac records nothing. Not every phone lets the sound through; the call then stays on the phone. It also stays there,
and the phone's screen does not open, while Shizuku's **TCP mode** keeps an unencrypted debugging connection open. **Stop Shizuku and continue** closes it until Shizuku starts again; to use both, turn TCP mode off in Shizuku's settings and restart the phone.

#### Speaker, headphones and mute

During a call the card on the Mac can switch the sound between the phone, its speaker and your headphones, and mute
your microphone. Android has no dialog for this permission, so you turn it on from the Mac: open **Calls**, press the
settings button at the top right and turn on **Speaker and mute**. It needs Android 12 or later and
the debugging connection that [the phone's screen](#screen-mirroring) uses, only while you change the switch. AndroMac sees where the call is heard,
not who is calling.

### Do Not Disturb

On the Mac, open **Notifications**, press the settings button at the top right and turn on **Share Do Not Disturb**, then complete the two steps under it:

- **From the phone to the Mac.** macOS lets only a shortcut switch a Focus, so AndroMac brings one. Press **Add Shortcut…** and confirm in the Shortcuts app. Until you do, the phone's notifications arrive on the Mac without a banner while its Do Not Disturb is on.
- **From the Mac to the phone.** Allow AndroMac to see whether a Focus is on; it does not learn which one. On the phone it needs **Do Not Disturb access**.

Each side ends only what it started. Do Not Disturb you or a schedule turned on by hand stays on.

### Screen mirroring

The Mac can show the phone's screen in a window and pass the mouse, the keyboard and the sound
through. This uses [scrcpy](https://github.com/Genymobile/scrcpy), which comes with the Mac app together
with adb. It runs over Android's debugging connection, so you need to turn on one setting on the
phone yourself:

1. Press **Screen** on the phone's card in the Mac panel. The phone shows a notification that opens the
   next steps, and a tap on each opens the right page.
2. Unlock Developer options: tap **Build number** seven times under **About phone**. On a Samsung it is
   under **Software information**; on a Xiaomi, Redmi or POCO tap **OS version** instead.
3. Turn on **Wireless debugging** and tick **Always allow on this network**. The Mac notices it by itself
   and shows a QR code.
4. In Wireless debugging tap **Pair device with QR code** and point the phone at the Mac. With **Use a code
   instead** you type the six digits of **Pair device with pairing code**.

The phone's screen then opens in a window. Close the window to stop. A USB cable with USB debugging on
works too, and so does a phone with Android 10, which has no Wireless debugging.

From then on the button opens the screen at once. On Android 17 Wireless debugging comes back by itself on a
network you ticked. On older versions it stays off after a restart, so the Mac asks once whether AndroMac may turn it on
again when you open the phone's screen; **Settings → Screen & control → Turn on Wireless debugging by itself** changes that
later. The version from Google Play cannot do this. A computer that has not
connected for a week is forgotten by the phone, and the Mac shows the code again. Is the switch gray on a
Samsung? Turn off **Auto Blocker** under **Security and privacy** while you set it up.

It starts in **Full**: the phone's own resolution, every frame its display draws (up to 120 per second), 32 Mb/s and H.265 where the phone has it. AndroMac measures the Wi-Fi first and sends less when it cannot carry that. If the picture still stutters, use a 5 GHz network or a USB cable, choose **Automatic** or a lighter preset, or enter a long edge and bit rate under **Custom values**, in **Settings → Screen & control → Screen mirroring**. Start mirroring to see the phone’s frame rates and codecs. You can also choose an audio source, turn off the phone display, keep it awake while charging and keep the window on top.

Right-click the mirror button in the panel to change settings while mirroring. Active sessions briefly restart after the last change. Hold left ⌥ and press G for actual size, W to remove black borders, R to rotate the phone or F for full screen.

If letters such as ş, ğ or ı do not arrive when you type, turn on **Type with the phone's keyboard layout** in the same settings. The phone then treats your keyboard as one plugged into it, so choose the same layout as on the Mac under **Physical keyboard** in the phone's settings.

To hear the phone on the Mac without its screen, choose **Play the phone's sound here** in the **Phone** menu
or the panel's **⋯** menu. The phone itself is silent meanwhile. This needs Android 11 or later.

#### A phone app in its own window

Open **Apps** in the AndroMac window and click an app. It opens in a window of its own, on a display
the phone keeps only for it, so the phone's screen stays as it was: on if it was on, off if it was
off. The window opens nearly as tall as your display, with the phone's proportions, and resizing it
makes the app larger or smaller. Open as many apps as you like; their windows stand side by side. You
can also choose **Open in a Window** in a banner's options or by right-clicking a notification. An app that is already open comes to the front, and a dot under its
icon shows that it is open.

If the phone's screen was off, touching it or pressing the power button turns it on again; the
windows stay open. When you close the last one, the phone goes back to sleep.

This uses the same connection and quality settings as screen mirroring, so Wireless debugging has to
be on. The first window plays the phone's sound and the next ones are silent. Some apps, such as
banking or video apps, do not allow it and show a black window or open on the phone instead.

While the phone is locked, neither its screen nor an app opens. The phone lights up and the Mac waits;
once you unlock the phone, the window opens by itself.

After a long break AndroMac asks once for Touch ID or your Mac's password before it opens the phone's
screen or an app: when you have unlocked neither this Mac nor the phone for four hours, or only one
of them. A phone you have unlocked within the last minute needs no Touch ID. **Settings → Screen & control → Ask for Touch ID or password** makes that every time or never; asking less often
takes Touch ID too. So does playing the phone's microphone here. It keeps
people who share your Mac out of the phone's screen; it does not close Wireless debugging itself.

#### Keep the phone open near the Mac

To unlock the phone less often at your desk, use Android's own **Extend Unlock**: search for it in the phone's
settings, choose **Trusted devices** and pick your Mac, which has to be paired and connected over Bluetooth. Once you have
unlocked the phone it stays open near the Mac, for up to four hours. Android lets no app open a locked phone.

#### When you are done

Wireless debugging lets any computer the phone has trusted before control it, so turn it off when
you are done. A build from source without the bundled copy uses `brew install scrcpy`. What is
bundled, and under which licenses, is in [THIRD-PARTY-NOTICES.md](../licenses/THIRD-PARTY-NOTICES.md).

### Live Activities

Start a timer, a route or a delivery on the phone and it comes up in the Mac's menu bar
by itself, with the app's icon and the time left, the arrival time or the percentage. It leaves when
it is over. Click it for the whole card with the phone's own buttons, such as Pause. Click the
card's name to open the app [in a window](#a-phone-app-in-its-own-window). The same cards are in the panel
and at the top of the window's Notifications page.

Right-click the menu bar item and choose **Hide** to remove it until the next one starts. To turn
the feature off, use **Settings → Live Activities** on the Mac or **Settings → Live Activities** on the
phone. The Mac's page can also keep them out of the menu bar, or switch off single apps. The setting under App notifications applies here too: with App name only the
Mac gets the timer or the percentage without any text, and Nothing sends nothing.

On Android 16 and later this covers every app that uses Android's Live Updates. On older versions
it covers timers and navigation, and on a Galaxy phone what One UI shows in the Now Bar. App
installs and downloads stay out. Calls and music have their own place in the panel.

### Control the Mac from the phone

Open the **Mac** tab at the bottom of the phone app. Most of the page is a trackpad. Under it are the Mac's
volume and mute, and buttons that turn its display off and lock it.

- Drag to move the pointer and tap to click. Drag with two fingers to scroll, tap with two for a right
  click. To drag something, tap, then touch again and move.
- The keyboard button on the trackpad types into whatever is active on the Mac.
- The button beside it makes the trackpad fill the phone's screen, upright or sideways.

Music and Spotify show their song on the home screen, with play, skip, shuffle, repeat and a bar to seek. The first press
makes macOS ask on the Mac whether AndroMac may control that player: click **Allow**. While the player runs you can also
allow it under **Settings → Screen & control**. If you said no before, that row opens the right list in System Settings.

Volume and display work right away. The trackpad and the keyboard are off until you turn on **Settings →
Screen & control → Trackpad and keyboard** on the Mac and give AndroMac macOS's permission. A phone with that
access can do what you can at the Mac, so turn it on only for phones you alone use.

**Allow…** asks macOS, opens the right list in System Settings and shows these steps beside it. The button is on that
page, in the welcome window and under **Settings → Privacy & permissions**. On macOS 27.3 and later:

1. Click **+** under the list and choose AndroMac under **Recently Requested**.
2. Choose **Override System Protections** and confirm each line.
3. Click **Allow System & App Protection Override** and enter your password.

macOS lists an app under Recently Requested only for a few minutes. If AndroMac is not there, click **Choose App…** and
drag the icon from the guide into the window that opens. On an older macOS, turn AndroMac on in the list that opens. A permission given before macOS 27.3 stays.

### Siri and Shortcuts

Say it to Siri on the Mac, or type it in Spotlight:

- "Ring my phone with AndroMac"
- "How full is my phone in AndroMac"
- "Send text to my phone with AndroMac"
- "Show my phone's screen with AndroMac"
- "Open WhatsApp with AndroMac", or any other app on the phone
- "Set my phone to Silent with AndroMac", or to Vibrate or Ring
- "Pause my phone's music with AndroMac", or Play, Next or Previous
- "Send files to my phone with AndroMac"

On macOS 15 and later the phone's apps are in Spotlight too: type an app's name and it opens in its own window.

They are actions in the Shortcuts app too, for a keyboard shortcut or an automation of your own. The
Mac has to be unlocked to send a text or files, show the screen or open an app. The phone has to be connected, and
for its screen and apps on the same network.

On the phone, hold the AndroMac icon to send the clipboard or files, or to control the Mac.

### Why the phone clipboard is fetched

Since Android 10, an app can only read the clipboard while it is on screen. So the phone does not
send its clipboard on its own; the Mac asks for it when you open the panel. The phone then reads
it by opening an invisible screen for a moment. It also sends the clipboard whenever you open
AndroMac on the phone.

That invisible screen needs **Display over other apps** on the phone. Without it the phone shows a
notification with a "Send clipboard" button instead, until you have left it unanswered three times; the tile and the share sheet still work.

With **Send copies automatically** on, a copy goes to the Mac by itself, in about a tenth of a second,
and neither the invisible screen nor that permission is needed. Android turns it off when you force stop
AndroMac; the phone tells you, and you turn it on again in Accessibility.

## Settings

### On the phone

The bar at the bottom has four places: **Home**, **Mac** (trackpad, keyboard, volume), **Clipboard**
(the history) and **Settings**. On its side or on a wide screen the bar stands at the edge.

Home shows which Mac the phone is connected to, what the Mac plays, **Send clipboard** and **Send
files**, and the switches for **Notifications** and **Clipboard**. The pairing checklist shows until the
phone is paired. After that, the **?** button at the top opens it with the live diagnostics.

The version appears as `2.0.0 (12 · abc1234)`: version, build number and commit. It is in
Settings → Help & about. Copy the whole string into bug reports.

| Screen | What is on it |
|---|---|
| Settings | **Macs**: Connection, Away from home, **Show the phone's battery** and **Show the Mac's battery**. **Sync & sharing**: Calls, Messages, Notifications, Clipboard, Files, Media and the **Live Activities** switch. **General**: Language (Android 13 and later), Theme (Android 12 and later), App icon and Updates. **Privacy & permissions**: Permissions and the privacy policy. **Help & about**: Connection help, Setup guide, Report a problem, Suggest an idea, Licenses and the version. **Advanced**: Mac's address and **Reset AndroMac**, which erases the pairings, all settings and the clipboard history after asking first. |
| Clipboard history | The **Clipboard** tab. The last 20 texts sent to or received from the Mac. Tap one to copy it. The buttons under it open a long text in place, open the web address in it, copy it or send it to the Mac again. A swipe clears it. Kept in memory only; sensitive clips are not saved. |
| Permissions | Every permission this Android version has, grouped as Required, Recommended and Optional, each marked granted or with an **Allow** button. Tap one to open the system screen for it. |
| Connection | The connection state, **Disconnect**, or **Connect now** while the phone is not connected, the saved Macs with when each was last seen, and **Forget** for each of them. **Connect automatically** can be turned off. Addresses are in Connection help. |
| Notifications | The switch for all of them, **App notifications**, **Silent notifications**, and **Only while the phone is locked**, plus a list of what is always skipped. |
| App notifications | Everything, App name only or Nothing for every app that has sent a notification, the latest ones on top. |
| Clipboard | The switch for syncing it. Mac to phone: **Write to the clipboard**, **Show a notification**. Phone to Mac: **Send copies automatically**, **Never send sensitive content**. |
| Connection help | Live diagnostics and common problems. Open it with the **?** button or **I can't connect**. |
| Updates | See [Updates](#updates). |
| Files | **File transfer** and **Accept files automatically** (on by default). Files go to Downloads. To send, use any app's share sheet. |
| Media | **Share what is playing**, and what comes from the Mac: **Show the Mac’s song here** and **Volume buttons change the Mac’s volume**. |
| Messages | Turns Messages on the Mac on or off (off by default) and asks for SMS access. Contacts access is optional and only puts names to numbers. |
| Calls | **Recent calls and contacts** for the Mac's Calls page (off by default), and the two accesses: call log and contacts for those lists, Nearby devices to start calls from the Mac. See [Bluetooth calls](#bluetooth-calls). |
| Away from home | Whether the Mac can be reached from anywhere, and the three steps for Tailscale or another VPN, each marked when it is done. See [Away from home](#away-from-home). |
| Setup guide | The first-launch setup again. See [First launch](#first-launch). |
| Theme | Same as the system, light or dark, for AndroMac alone. Android 12 and later. |
| App icon | Navy, teal, forest, sunset, graphite or light. It changes when you leave AndroMac. Some launchers drop the home screen shortcut when it changes; add it again. |
| Language | Android's per-app language picker, with English and Turkish. |

### On the Mac

The menu bar panel gives you a quick look. **Settings → General → Menu bar panel** makes it one column or two and hides the parts you do not use. With more than one phone paired, tabs at the top
switch between them. The phone's name, state and battery come first, with a **⋯** menu for
**Send my clipboard here**, **Settings…**, **Disconnect** and **Forget…**. Below are four round buttons:
**Ring**, **Screen** (mirroring), **Messages** and **Send files**. Then what the phone is playing, with
its controls, and the volume and ringer. Two fingers or the mouse wheel over a slider move it, sideways
over the song too. Next come the latest clipboard entries, each marked with
the device it came from and when, and the latest notifications. Drop files
onto the panel to send them. ⌘, opens Settings. The **Phone** menu at the top of the screen has the phone's
music, ringer, last apps, your clipboard (⌘⇧C) and files (⌘O). Right-click the menu bar icon for its
actions, the window, Settings, muting and Quit. ⌘Q closes the windows like ⌘W and AndroMac keeps running in the menu bar;
to quit, use Quit there or the power button in the panel.

The window has a sidebar with **Calls**, **Messages**, **Notifications**, **Clipboard**, **Files** and
**Apps** at the top (⌘1 to ⌘6), followed by the settings pages in three groups. The number beside Notifications is how
many came since you last looked at them, here or in the panel. The **Phone** menu has the panel's
actions for the connected phone. On Notifications and Clipboard, the settings button in the
toolbar (⌥⌘I) opens that page's settings beside the list. Swipe sideways with two fingers, or press
⌘[ and ⌘], to leave a page's settings or a page you reached through a link, and to go forward again. ⌘F searches the list.

| Page | What is on it |
|---|---|
| Calls | Recent calls and contacts on the left, the keypad on the right, which a call in progress takes the place of. ⌘⇧K opens the page from anywhere. Its settings: **Calls on this Mac**, the phone and its connection. See [Bluetooth calls](#bluetooth-calls). |
| Messages | The phone's SMS conversations on the left, the open one on the right. ⌘N starts a new text, to a number or to a contact you find by name once **Recent calls and contacts** is on (see [Bluetooth calls](#bluetooth-calls)). ⌘F searches the conversations, ⌘⇧M opens the page from anywhere. |
| Notifications | Search or clear the history. **Show phone notifications** and **Play notification sounds** control delivery, and **Notification sound** picks which one; your own go in `~/Library/Sounds`. **Show each app under its own name** makes Gmail's notifications come as Gmail, with their own icon, group and row in System Settings → Notifications, as iPhone notifications do; macOS asks once for each app, and until you allow it that app's notifications keep coming from AndroMac. **Summarize stacked notifications** (macOS 26 or later, with Apple Intelligence on) puts one sentence in place of a stack of three or more in this window. It is written on this Mac and can be wrong, so a click still opens the notifications; a stack with a sign-in code is never summed up. It is off by default. For the banners, macOS has its own switch: System Settings → Notifications → Summarize notifications. **Button on a banner** is the action you most likely want, such as Reply, in one click; a click on the banner shows the rest. Deleting is never that button. Choose the Options menu to have every action on the banner. **Silence alerts while using the phone** is off by default. Turn it on to keep notifications in the panel without banners or sounds while the phone is awake and unlocked. Calls and notifications with a Copy code action still ring and show a banner. The phone’s lock-only filter stops delivery altogether when unlocked. **No banner when the Mac app is open** is off by default. With it on, a WhatsApp, Telegram, Signal, Discord, Slack, Teams or Outlook notification from the phone goes only to the history while that app is open on the Mac; calls and codes still show a banner. |
| Clipboard | Clipboard history. Click to copy, right-click to send back or clear. Its settings: **Sync clipboard**, whether the Mac's clipboard is sent automatically or by hand, **Never send sensitive content**, and whether opening the panel fetches the phone's clipboard. |
| Apps | Every app on the phone. Click one to open it in a window. See [A phone app in its own window](#a-phone-app-in-its-own-window). |
| General | **Open at login**, the appearance, the accent color, the **App icon** (navy, teal, forest, sunset, graphite or light, in the Dock and in AndroMac's own windows while it runs; Finder keeps the navy one), and **Language** (System, English, Turkish; needs a restart). **Help & about** opens the setup guide, the feedback forms, what’s new and the licenses, and shows the version. |
| Phones | Every paired phone with its status and when it was last seen, and **Forget**. **Battery** has the switches for the phone's battery and for the menu bar, the full and low battery alerts and the low-battery level (10, 15, 20 or 30 percent). A QR code downloads the app on the phone; it is first on the page until one is paired. |
| Phones, away from home | Reaching this Mac from anywhere, keeping it awake, the steps for Tailscale or another VPN, what to check in Tailscale, and this Mac’s addresses to copy. See [Away from home](#away-from-home). |
| App notifications | Every app that has sent a notification, the latest on top. Click one for its own page, where a picture shows what its next notification will do: what the phone sends (Everything, App name only, Nothing), how it shows on this Mac (Banner, Quietly, No alert), its sound, a mute for a while, and whether it goes into the history. A right click on a row has the same choices. Open the list from the settings of the **Notifications** page, or an app's page with a right click on its notification. |
| Files | What you sent and received. Drop files on the page to send them. Its settings: **Receive files**, **Accept files automatically** (on by default) and the folder. |
| Notifications, Do Not Disturb | **Share Do Not Disturb** (off by default), see [Do Not Disturb](#do-not-disturb). **Silence the phone during calls on this Mac** (off by default) silences the phone while an app here uses a microphone and puts the ringer back afterwards. Without Do Not Disturb access on the phone it vibrates instead. |
| Live Activities | Whether they show, whether they show in the menu bar, and a switch for each app that has sent one. **Media** has the switches for what is playing on the phone, in the panel and in the menu bar. See [Live Activities](#live-activities). |
| Screen & control, mirroring | Quality, resolution, frame rate and codec, then sound, the phone's display and the window, when to ask for Touch ID, the keyboard layout and the scrcpy version. |
| Screen & control, control from the phone | **Volume and display** (on) and **Trackpad and keyboard** (off). See [Control the Mac from the phone](#control-the-mac-from-the-phone). |
| Privacy & permissions | How the link is protected, then Notifications, Local Network, Bluetooth, Microphone and Keychain access, each with a button to the right System Settings pane, and the privacy policy. |
| Updates | See [Updates](#updates). |
| Advanced | **Network** has the Mac's name and address and a shortcut to the Local Network permission. **Metrics** has messages per hour, traffic and reconnects. **Reset AndroMac…** erases the paired phones, both histories, every setting and this Mac's key, then restarts. Every phone has to pair again. |

**Delete old entries** can be Never, 1, 7 or 30 days, separately for notifications and clipboard. **Show only the app name in banners** hides the content in banners, for every app; the panel and the history still have it. App name only, set for one app, keeps its content on the phone.

Use **…** in the panel or notification settings to mute all alerts for an hour, until 6 PM today, until 8 AM tomorrow or until you resume them. This includes calls and codes. With several paired phones, each can follow shared settings, show silent banners, keep history only or be off. A phone that is off shows no live activities in the menu bar or the panel either.

Enable full charge alerts in **Phones → Battery**. Connecting an already full phone produces no alert. Choose a folder in the settings of the **Files** page. If it becomes unavailable, the Mac tells you once and switches back to Downloads.

## Troubleshooting

| Problem | What to check |
|---|---|
| The phone does not find the Mac | AndroMac is open on the Mac. Both devices are on the same Wi-Fi, not a guest network or one with client isolation. The Mac has the Local Network permission (Settings → Privacy & permissions). On Android 17 and later, the phone has Local network access. |
| It does not reconnect over VPN | Check that both devices are on the same VPN and that it allows the phone to reach the Mac. Try the Mac’s VPN address and port from **Settings → Phones → Away from home**. |
| It connects, then drops | **Unrestricted battery** on the phone, **Autostart** for AndroMac on a Xiaomi, Redmi or POCO, and AP isolation on the router. |
| Notifications do not arrive | Notification access on the phone, including the Android 13+ restricted settings step. The app may be set to Nothing. Silent notifications are not sent by default. On a Xiaomi, Redmi or POCO, allow **Autostart** for AndroMac. If access is on and nothing arrives, turn it off and on again. If macOS notifications are off for AndroMac, the panel tells you. |
| The phone says the Mac is not recognized | Normal if you reinstalled the Mac app: forget the Mac on the phone and pair again. If you did not reinstall anything, reject it. A reinstalled phone shows up on the Mac as a new device; forget the old entry in Settings → Phones. |
| The Keychain asks after the update from 1.x | AndroMac moves its key to a place that belongs to the app and needs the old one once. Answer **Always Allow**; it can ask once more at the next update. |
| The phone's clipboard does not reach the Mac by itself | That is the Android limit [described above](#why-the-phone-clipboard-is-fetched). Open the Mac panel, or open AndroMac on the phone. Granting **Display over other apps** makes it work without a tap. |
| Silencing the phone from the Mac does nothing | Grant **Do Not Disturb access** on the phone. |
| Screen mirroring asks for Wireless debugging | Turn on **Wireless debugging** in Developer options with the phone on the same Wi-Fi, or connect a USB cable with USB debugging on. The first time, and after a week without use, scan the QR code the panel shows. |
| The phone's screen shows, but clicks do nothing (Xiaomi, Redmi, POCO) | Turn on **USB debugging (Security settings)** in Developer options and restart the phone. |
| No track shows on the Mac while music plays | Grant notification access on the phone, and check that the Media switch is on. |
| Everything is allowed and the phone still does not find the Mac | On the Mac, turn AndroMac off and on again under System Settings → Privacy & Security → **Local Network**; macOS can show it as on and still block it. In Network → Firewall → Options, **Block all incoming connections** has to be off. Turn off a VPN app on either device while you pair, then allow local network connections in its settings. |
| Play Protect blocks the app | Google blocks apps opened from a browser, a messenger or a file manager if they can read notifications or texts. If it gives you no way to go on, install the app from the Mac with adb, as under [Android 10 or later](#android-10-or-later). |
| A Samsung refuses the app or an update of it | Turn off **Auto Blocker** in the phone's Settings → Security and privacy, install, then turn it on again. |
| The notification access switch is gray | Tap it once, then open the phone's Settings → Apps → AndroMac → ⋮ → **Allow restricted settings** and try again. |
| The phone stays on "Waiting for Mac" | Wake the Mac, then turn the phone's screen on. After **Disconnect**, connect again on either side. |
| A code arrives as "Sensitive notification content hidden" | Pair the Mac over Bluetooth ([calls](#bluetooth-calls)), then allow **Codes in notifications** on the phone under Settings → Permissions. |
| Copies on the phone no longer go to the Mac by themselves | Turn AndroMac off and on again in the phone's Accessibility settings. Android turns it off when AndroMac is force stopped. |
| Wireless debugging is off again | Up to Android 16 the phone turns it off when it restarts or leaves the Wi-Fi. Turn it on again, or turn on **Settings → Screen & control → Turn on Wireless debugging by itself** on the Mac. On Android 17, tick **Always allow on this network**. |
| The Wireless debugging switch is gray again on a Samsung | **Auto Blocker** can turn itself back on after 30 minutes. Turn it off again under Security and privacy. |
| Calls do not connect, although both show Bluetooth as connected | In the phone's Bluetooth settings, tap this Mac and allow phone calls. Then press **Connect** on the Calls page. |
| **On this Mac** leaves the call on the phone | The phone needs Android 13 or later, the same Wi-Fi and Wireless debugging. Turn off **TCP mode** in Shizuku and restart the phone. Some phones do not let the sound through. |
| An app's window is black | The app does not allow its screen to be shown elsewhere, as many banking and video apps. Use it on the phone. |
| The Mac says an unencrypted debugging connection is open | Turn on **Wireless debugging** and try again; AndroMac then closes the other one. With Shizuku, press **Stop Shizuku and continue**, or turn off **TCP mode** in its settings and restart the phone to use both. A USB cable works either way. |
| A banking app does not open any more | Turn off Wireless debugging, then Developer options. If that is not enough, turn off **Send copies automatically**, which uses Accessibility. |
| Chats are missing on the Messages page | It shows SMS only. RCS, WhatsApp and other chats arrive as notifications. |
| Notifications from the work profile do not arrive | Install AndroMac in the personal profile. The company may still not allow apps outside the work profile to read them. |
| The Mac cannot be reached away from home | The Mac is awake and has macOS 14.5 or later. **Reach this Mac from anywhere** is on, and the phone has connected once at home since then. |

**I can't connect** on the phone checks most of these for you while the phone is unpaired.

## Remove AndroMac

On the Mac, choose **Settings → Advanced → Reset AndroMac** first: it erases the histories, the settings and the
key. Then quit AndroMac and move it to the Trash, or run `brew uninstall --zap --cask andromac`. Uninstall the
phone app like any other.

## How pairing and security work

When you pair, the phone and the Mac exchange keys, and both screens show a 6-digit code made
from that exchange. If the codes match, nobody got in between. Each side then remembers the
other's key. Later connections are encrypted with these keys, and a device whose key does not
match is refused. If a saved key changes, AndroMac warns you instead of accepting it.

Every connection gets keys of its own. With macOS 26 or later they also come from ML-KEM-1024, an exchange
made to withstand quantum computers, so a recording of your traffic stays closed to them too. From the second
connection on, the two devices also prove a secret that only they know.

What goes where:

- Sync data goes directly between your phone and Mac over Wi-Fi or your own VPN. Only with **Reach this Mac from
  anywhere** on, it can pass through iroh’s servers, encrypted so that they cannot read it. The update
  check and update downloads go to GitHub.
- For each app, the notification setting decides what leaves the phone: everything, only
  the app name, or nothing. Clipboard text marked as sensitive, for example by
  a password manager, reaches the Mac flagged and stays out of the history on both sides; turn on
  **Never send sensitive content** to keep it on the phone.
- Notification and clipboard history is stored encrypted, and only on the Mac. Forget all devices
  or reset AndroMac to delete it.
- A file is saved without asking while auto-accept is on, and only after the receiver accepts it when it is off. It is checked when
  it arrives and never opened automatically.

The technical details are in [PROTOCOL.md](PROTOCOL.md). Report security problems privately as
described in [SECURITY.md](SECURITY.md), not in a public issue.

## Battery use

The Mac does the work of keeping the connection alive, so the phone mostly waits. When idle,
Settings → Advanced → Metrics on the Mac should show about 30 messages per hour for each phone. If it shows
many more, something is wrong; please open an issue. The details are in [ENERGY.md](ENERGY.md).

## Screenshots

<table>
<tr>
<td align="center"><img src="images/android-setup-en.webp" alt="Setup on Android: required permissions" width="200"><br>Setup on Android: required permissions</td>
<td align="center"><img src="images/android-home-en.webp" alt="The main screen on Android" width="200"><br>The main screen on Android</td>
<td align="center"><img src="images/android-settings-en.webp" alt="Settings on Android" width="200"><br>Settings on Android</td>
<td align="center"><img src="images/android-permissions-en.webp" alt="Permissions on Android" width="200"><br>Permissions on Android</td>
</tr>
</table>

<table>
<tr>
<td align="center"><img src="images/android-pairing-en.webp" alt="The code on Android while pairing" width="200"><br>The code on Android while pairing</td>
<td align="center"><img src="images/macos-pairing-en.webp" alt="The same code on the Mac" width="320"><br>The same code on the Mac</td>
<td align="center"><img src="images/macos-welcome-en.webp" alt="The welcome window on the Mac" width="320"><br>The welcome window on the Mac</td>
</tr>
</table>

<table>
<tr>
<td align="center"><img src="images/macos-window-en.webp" alt="The phone’s page" width="420"><br>The phone’s page</td>
<td align="center"><img src="images/macos-calls-en.webp" alt="Calls, with contacts and the keypad" width="420"><br>Calls, with contacts and the keypad</td>
</tr>
<tr>
<td align="center"><img src="images/macos-files-en.webp" alt="Files, sent and received" width="420"><br>Files, sent and received</td>
<td align="center"><img src="images/macos-apps-en.webp" alt="Apps on the phone" width="420"><br>Apps on the phone</td>
</tr>
<tr>
<td align="center"><img src="images/macos-settings-en.webp" alt="Settings: General" width="420"><br>Settings: General</td>
<td align="center"><img src="images/macos-settings-control-en.webp" alt="Settings: Screen &amp; control" width="420"><br>Settings: Screen &amp; control</td>
</tr>
</table>

## Building and contributing

[CONTRIBUTING.md](CONTRIBUTING.md) has the toolchain, the build, the tests, the repository
layout. [TRANSLATING.md](TRANSLATING.md) shows how to add a language. [RELEASING.md](RELEASING.md) describes the release pipeline,
[PROTOCOL.md](PROTOCOL.md) the network protocol and [ENERGY.md](ENERGY.md) the battery rules.

Licensed under the [GNU General Public License v3.0](../LICENSE) or later.
