# Privacy Policy

Effective date: January 1, 2027 at 21:03 UTC

**YubiGPG Toggle does not collect your data. It connects to the internet only to update itself, and only when you ask it to or agree to automatic checks.**

- **No collection.** The developer receives nothing from the app. It has no accounts, analytics, advertising, tracking or crash reporting.
- **Updates come from GitHub.** The app contacts GitHub when you choose **Check for Updates…**, and about once a day if you agree to automatic checks. GitHub then sees your IP address and the app's name and version, as it would for any download. [GitHub's privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement) covers what it does with them.
- **No other sharing.** Nothing about your YubiKeys or your settings is sent to anyone.
- **No other network access.** The app runs in the macOS App Sandbox without network permission. A separate helper from [Sparkle](https://sparkle-project.org), the open source update framework, makes the update downloads.

## What stays on your Mac

To do its job, the app keeps a small amount of information on your Mac:

- **Settings:** which YubiKeys you chose, whether automatic switching is on, your update choices and the time of the last update check, and the serial number, model and firmware details of YubiKeys it has seen. To delete them, quit the app and remove `~/Library/Containers/cc.matos.YubiGPGToggle`.
- **Logs:** activity messages, which can include YubiKey serial numbers, written to the macOS system log. macOS manages and deletes these.

The app never asks for your PINs and does not read your private keys.

## Changes

Any change to this policy will be published in this file, with a new effective date.

## Contact

Questions? Open an issue at <https://github.com/amatos/YubiGPGToggle/issues>.
