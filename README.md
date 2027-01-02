# YubiGPG Toggle

A macOS app (menu bar icon + main window, no Dock icon) that keeps exactly one YubiKey's OpenPGP applet active.

Your **fallback key** is always there. When your **preferred key** is plugged in, it takes over, and the fallback turns off.

- **Preferred key plugged in**: its OpenPGP is **on**, and the fallback key's OpenPGP is **off**.
- **Preferred key not plugged in**: the fallback key's OpenPGP is **on**.

For example, leave one key in your laptop (the fallback) and another in the USB hub on your desk (the preferred key). Dock, and the desk key takes over. Undock, and the laptop key is back on.

With three or more YubiKeys plugged in, the app only ever turns off the fallback key. It leaves the others as they are, so gpg may still see them.

Both keys hold the same OpenPGP subkeys, so gpg works either way. It just uses whichever key is active.

## Setup

1. Run `make install`. It builds the app, puts it in `/Applications` and opens it. To rebuild later, run it again: it quits the running copy and replaces it. (To work on the app, build and run the `YubiGPG Toggle` scheme in Xcode instead.)
2. Click the menu bar icon and choose **Settings…** (⌘,).
3. In the window, pick the **Preferred key** (used whenever it's plugged in) and the **Fallback key** (used the rest of the time). Keys are listed by serial number, which is the number `ykman list` prints, plus the model once the app has learned it.
4. Turn on **Launch at login** if you want it to start automatically.

Closing the window does not quit the app; switching keeps running. Quit from the menu bar icon. The window never opens by itself (not at launch, not at login).

Menu bar icon: upright key = preferred key plugged in, sideways key = preferred key not plugged in, key with a question mark = not set up, pause = automatic switching paused.

## How it works

| File | What it does |
|---|---|
| `YubiGPGToggleCore/SwitchPolicy.swift` | **The rules.** Start here for "why did it do that?" Pure logic, unit tested. |
| `YubiGPGToggleCore/Sequencing.swift` | What happens when a step fails: stop switching, retry a read once, or repeat a skipped check. Also keeps manual changes one at a time, including while the key reboots. |
| `YubiGPGToggleCore/SavedSerials.swift` | Reads saved serial numbers and ignores invalid ones. |
| `YubiGPGToggleCore/LaunchAtLogin.swift` | The message shown after **Launch at login** is switched. |
| `YubiGPG Toggle/KeySwitcher.swift` | Watches for keys coming and going and for wake from sleep, waits 3 s for things to settle, then applies the rules. Tries a skipped check again up to three times. |
| `YubiGPG Toggle/YubiKeyCardReader.swift` | The only code that talks to hardware (Apple's CryptoTokenKit). |
| `YubiGPGToggleCore/ManagementProtocol.swift` | Bytes for the YubiKey Management applet, the same protocol `ykman config usb` uses. Also refuses unsafe changes: a locked key, or one that would be left with no smart card apps. |
| `YubiGPGToggleCore/OpenPGPProtocol.swift` | Reads a key's serial without upsetting gpg (see below). |
| `YubiGPG Toggle/USBDeviceScanner.swift` | Reads the USB device tree (like `ioreg -p IOUSB`) to see whether each key is in the Mac or on a hub/dock. |
| `YubiGPGToggleCore/USBConnection.swift` | Matches smart card readers to USB devices by firmware version. |
| `YubiGPGToggleCore/YubiKeyDeviceInfo.swift` | Turns form factor + firmware into a model name like "YubiKey 5C Nano". |
| `YubiGPG Toggle/MainWindowView.swift` | The main window. No logic. |
| `YubiGPG Toggle/MenuBarMenu.swift` | The short menu bar menu (status, pause, privacy policy, check for updates, open window, quit). |
| `YubiGPG Toggle/PrivacyPolicyView.swift` | The Privacy Policy window. Shows `PRIVACY.md`. |
| `YubiGPG Toggle/ThirdPartySoftwareView.swift` | The Third-Party Software window, opened from the About window. Shows Sparkle's license. |
| `YubiGPG Toggle.entitlements` | App Sandbox plus `com.apple.security.smartcard`, which lets the app talk to the keys. Also lets it talk to Sparkle's installer. |
| `YubiGPG Toggle/AppUpdater.swift` | Starts Sparkle, and tells the menu when an update is waiting. |
| `Info.plist` | The git commit shown in the About window, and settings for [Sparkle](https://sparkle-project.org), the framework that updates the app. |

Turning an applet on or off makes the YubiKey reboot itself. It disappears from USB for a second or two and comes back. `ykman` does the same thing. The reboot triggers one more check, which finds nothing left to do. After a change by hand, the **Turn on** and **Turn off** buttons stay greyed out for 3 seconds, so you can't click while the key is gone.

`YubiGPGToggleCore/` is compiled into both the app and the tests. The tests never touch hardware.

## 3am troubleshooting

**See what the app is doing:**

```sh
log stream --predicate 'subsystem == "cc.matos.YubiGPGToggle"' --level info
# or the last hour:
log show --last 1h --predicate 'subsystem == "cc.matos.YubiGPGToggle"' --info
```

The main window also shows recent activity.

**Do by hand what the app does:**

```sh
ykman list
ykman --device <serial> info
ykman --device <serial> config usb --disable openpgp
ykman --device <serial> config usb --enable openpgp
```

Pause **Automatic switching** in the menu first, or the app will undo your change.

**Which keys gpg will use right now:**

```sh
gpg-connect-agent "scd keyinfo --list" /bye
```

Each line ends with the card serial (`...0006<serial>0000`) holding that key.

### gpg gotchas (found while building this)

- **`gpg --card-status` lies after a key's OpenPGP is disabled.** It may still show that key, with "Version 1.0" and no name or keys. That's scdaemon showing the key's PIV applet. Use `scd keyinfo --list` (above) instead: it correctly lists only the active key.
- **No scdaemon restart is needed.** scdaemon notices the switch by itself. The app couldn't restart it anyway, because the App Sandbox blocks the gpg-agent socket.
- **Never select the Management applet on a key gpg is using.** Doing so leaves gpg answering `Card error` until scdaemon restarts. That's why the app identifies keys through the OpenPGP applet (`OpenPGPProtocol.swift`). If gpg is ever stuck on `Card error`:

  ```sh
  gpgconf --kill scdaemon   # gpg-agent starts a fresh one on next use
  ```

### Status shown in the menu and window

The status counts every plugged-in YubiKey the app can read, not only the two you picked.

| Status | Meaning |
|---|---|
| Using preferred key / Using fallback key | Only that key has OpenPGP on. |
| Using another key | Only a key you didn't pick has OpenPGP on. |
| 2 keys active (or more) | gpg could use any of them. The window lists them, unless automatic switching is paused. You may see this for a few seconds after docking, until the fallback key turns off. |
| No key in use | No plugged-in YubiKey has OpenPGP on. |
| Can't tell which key is in use | A YubiKey that can't be read could be your preferred key. See [below](#other-things-that-can-go-wrong). |
| Not set up | You haven't picked two different keys yet, or the app has just started. |

### Model and port shown in the window

In the main window, each plugged-in key shows its model, firmware and where it is plugged in, e.g. `YubiKey 5C Nano · fw 5.7.1 · In the Mac`.

- **Model shows just "YubiKey"**: the model comes from the Management applet, which the app only reads while that key's OpenPGP is off (see the gotcha above). It is remembered once learned, so it fills in after the app first switches that key, or after you pause automatic switching and toggle it by hand once. A locked key that always has OpenPGP on never fills in, because the app can't switch it.
- **"Port unknown"**: the app matches readers to USB devices by firmware version, because both keys have the same USB name. Two keys with the same firmware, plugged in different places, can't be told apart.
- **"In a USB port"**: plugged in without a hub, but not into a port the app recognises as the Mac's own (e.g. a Thunderbolt dock's own controller, or an Intel Mac).

### Other things that can go wrong

- **"configuration lock code"**: the key was locked with `ykman config set-lock-code`. The app won't change a locked key.
- **"would turn off every smart card app"**: a safety net. The app talks to keys through the smart card interface, so it refuses any change that would leave a key with no smart card apps, because the key would then be unreachable.
- **"Launch at login needs your approval"**: macOS is waiting for you to allow the app in System Settings > General > Login Items. The switch stays off until you do.
- **"SELECT OpenPGP failed" or "does not have a YubiKey serial number"**: the key gave an unexpected answer, so the app can't tell whether gpg is using it. It leaves that key alone instead of risking a `Card error`. Use "Check now" to try again.
- **"the unreadable YubiKey could be the preferred key"**: a plugged-in key can't be read and the preferred key wasn't found, so the app can't tell whether it is plugged in, and changes nothing. It tries again after 5, 15 and 45 seconds, then waits until something changes or you click "Check now". If that key is not your preferred key, unplug it. A key whose OpenPGP is off and that reports no serial number doesn't block switching, because it can't be picked as the preferred key.
- **Settings**: stored in the app's sandbox container. Picking "Not set" in the Settings window clears only that key choice; the app still remembers the serial number and model of every key it has seen. To erase everything, quit the app and remove `~/Library/Containers/cc.matos.YubiGPGToggle`.

## Updates

Choose **Check for Updates…** in the menu. The second time you open the app, it asks whether to check automatically, about once a day. It doesn't check on its own unless you agree. While an update is waiting, the menu shows **Update Available** at the top. Before it installs an update, the app verifies the update's signature.

Version 0.9 can't update itself, so install the next version by hand.

## Privacy

The app collects nothing. It connects to the internet only to update itself. See [PRIVACY.md](PRIVACY.md) for what it stores on your Mac and how to delete it, or choose **Privacy Policy** in the menu.

## Building

Needs Xcode 27 and an Apple Development certificate for the project's team, because the app is signed.

| Command | What it does |
|---|---|
| `make` | Debug build, in Xcode's DerivedData folder. |
| `make test` | Runs the unit tests. |
| `make clean` | Deletes the build output. Does not touch the installed app. |
| `make install` | Release build, installed in `/Applications` and opened. |
| `make package` | Release build signed with a Developer ID, in `build/release/YubiGPG-Toggle.zip`. Not notarized. |
| `make release` | The same, then notarized by Apple, so it opens on any Mac. Also writes the appcast, the signed feed that tells the app about updates, to `build/release/appcast.xml`. |

`make package` and `make release` also need a Developer ID Application certificate. `make release` needs the notarization credentials in the keychain. Store them once, and never put them in the repository:

```sh
xcrun notarytool store-credentials YubiGPGToggle
```

`make release` also needs the private key that signs updates. It is in the login keychain as "Private key for signing Sparkle updates". Back it up, and never put it in the repository. To copy it to another Mac, export it with `generate_keys -x <file>` and import it with `generate_keys -f <file>`. The tool is in `build/SourcePackages/artifacts/sparkle/Sparkle/bin/` after `make package`.

Every `make` command that builds the app sets the build number to the number of commits (`git rev-list --count HEAD`). The About window shows it with the short commit hash, for example "Version 0.9 (48) · 963a41f". `-dirty` after the hash means the build included changes or new files that were not committed. Builds started in Xcode use the fixed number in the project file and show no hash.

### Releasing

1. Raise `MARKETING_VERSION` in the Xcode project and merge that into `main`.
2. Run `make release` on an up-to-date `main`, in a full clone. Sparkle compares only the build number, which is the number of commits. A branch or a shallow clone can give a number that is too low, and then the app doesn't offer the update.
3. Create a GitHub release tagged `v<MARKETING_VERSION>`. Attach `YubiGPG-Toggle.zip` and `appcast.xml` from `build/release/` before you publish it. Publishing starts the [Publish site](.github/workflows/pages.yml) workflow, which copies `appcast.xml` to <https://yubigpgtoggle.matos.cc/appcast.xml>, where the app looks for updates. If `appcast.xml` was missing, the workflow fails: attach the file, then run the workflow again.

To release a new build of the same version, skip step 1 and add the build number to the tag: run `make release RELEASE_TAG=v<MARKETING_VERSION>-<build number>`, then create the GitHub release with that tag and mark it as the latest release. The tag has to match, because the appcast's download link contains it.

The same workflow publishes the website in `site/` when a change to it reaches `main`. The custom domain is set in the repository settings, under **Pages**. Keep it, because released apps can only find updates at that address.

The website uses the same layout as [pastetron.matos.cc](https://pastetron.matos.cc/), with the colors of this app's icon. The two sites don't share a stylesheet, so make layout changes in both. A test checks that the trademark statement in `site/index.html` matches the one in the About window.

## Tests

```sh
make test
```

The test data is real bytes captured from the two YubiKeys this app was built against.
