# SideStore setup (Windows + iPhone)

One-time setup to install Adaptiv with SideStore on a free Apple ID. Verified on 2026-12-17 against the pages linked in each step. Steps I could not verify in those pages are marked **unverified**.

Claude never handles your Apple ID password. You type it into iloader and SideStore yourself.

## 1. Prerequisites

Source: [SideStore Windows prerequisites](https://docs.sidestore.io/docs/installation/prerequisites), [iloader README](https://github.com/nab138/iloader#how-to-use).

1. Windows 64-bit (32-bit and Windows on Arm are not supported), an iPhone with a passcode, a Wi-Fi connection (mobile data is not suitable).
2. **iTunes** on Windows, installed from Apple (recommended by the docs; the Microsoft Store version or the Apple Devices app are fallbacks). iloader needs it for usbmuxd.
3. **LocalDevVPN** on the iPhone, from the App Store. Open it and tap Connect; allow the VPN configuration if asked. SideStore needs this VPN turned on whenever you install, update or refresh apps.
4. **iloader**: download the MSI from [github.com/nab138/iloader/releases](https://github.com/nab138/iloader/releases) (or [iloader.app](https://iloader.app)). These are the only official sources.

## 2. Install SideStore with iloader

Source: [SideStore install page](https://docs.sidestore.io/docs/installation/install), [iloader README](https://github.com/nab138/iloader#how-to-use).

1. Plug the iPhone into the PC with USB and tap Trust.
2. Open iloader, sign in with your Apple ID (the docs say it does not need to be the iPhone's own account), pick the device, and choose **Install SideStore (Stable)**. iloader also imports the pairing file.
3. On the iPhone: Settings > General > VPN & Device Management > your Apple ID under Developer App > Trust.
4. Settings > Privacy & Security > scroll to the bottom > **Developer Mode** on. The phone restarts.
5. Open LocalDevVPN and tap Connect, then open SideStore and sign in with the same Apple ID (you type this yourself).
6. In SideStore, My Apps: tap the "7 DAYS" counter next to SideStore to refresh it. Accept any prompt to revoke or create a signing certificate.

## 3. Add the Adaptiv source and install

Source URL: `https://patrickmenninger.github.io/adaptiv-ios/source.json` (it exists only after the first release workflow has run).

1. In SideStore, open the Sources tab and add the URL above. **unverified**: the exact button names; the SideStore docs pages I read do not describe adding a source ([FAQ](https://docs.sidestore.io/docs/faq) only lists the community source).
2. Open the Adaptiv source and tap the install/Free button. Keep LocalDevVPN connected.
3. Run the checklist in `docs/checklists/T-101.md`.

## 4. How refresh works and the limits

Source: [SideStore FAQ](https://docs.sidestore.io/docs/faq), [architecture.md §3](../architecture.md).

- Free-account apps expire after 7 days. SideStore refreshes apps in the background to keep them from expiring; the FAQ gives no refresh frequency. A manual refresh is the counter next to an app in My Apps, with LocalDevVPN connected.
- Free account: **3 apps at a time including SideStore itself**, and **10 App IDs per week** (FAQ). Whether each app extension counts as one of the 3 is **unverified** in the docs (the FAQ does not address it); architecture.md assumes it does, so SideStore + Adaptiv + the widget extension is 3. The T-101 checklist item 4 tests this on the phone.
- Avoid changing bundle IDs and avoid repeated delete/reinstall, to stay inside the App ID limit.

## 5. When the pairing file breaks

Source: [SideStore common issues](https://docs.sidestore.io/docs/troubleshooting/common-issues), [install page](https://docs.sidestore.io/docs/installation/install).

The pairing file can expire after an update or reset, or at random. For refresh or connection failures (for example "AFC Connection Failure") try, in order, checking after each step:

1. Use LocalDevVPN, not WireGuard or StosVPN.
2. Turn off DNS blockers.
3. Make sure LocalDevVPN and Wi-Fi are both connected.
4. Restart SideStore, then restart LocalDevVPN.
5. Replace the pairing file with iloader (plug the phone in, open iloader, use its pairing file option; iloader can also "manage pairing files" for SideStore). **unverified**: exact menu labels in the current iloader.

For "pairing file format is ambiguous" errors the docs describe resetting the pairing files in SideStore (Settings > Pairing File Management > Reset Pairing Files), recreating the file with idevice_pair, and importing `ALTPairingFile.mobiledevicepairing`. Never commit a pairing file; `.gitignore` blocks them.

## Sources

- https://docs.sidestore.io/docs/installation/prerequisites
- https://docs.sidestore.io/docs/installation/install
- https://docs.sidestore.io/docs/faq
- https://docs.sidestore.io/docs/troubleshooting/common-issues
- https://github.com/nab138/iloader
