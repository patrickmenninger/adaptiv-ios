# SideStore setup (Windows + iPhone)

One-time setup to install Adaptiv with SideStore on a free Apple ID. Verified on 2026-12-17 against the pages linked in each step. Steps I could not verify in those pages are marked **unverified**.

> **2026-12-17: LocalDevVPN is gone.** Apple removed LocalDevVPN from the App Store around 2026-12-10 ([LocalDevVPN README](https://github.com/jkcoxson/LocalDevVPN), [maintainer reply](https://github.com/jkcoxson/LocalDevVPN/issues/42)). SideStore's own guidance is now to use the free **WireGuard** app with SideStore's built-in EMProxy ([SideStore issue #1826](https://github.com/SideStore/SideStore/issues/1826)); SideStore's current source code supports this and starts EMProxy automatically for background refreshes. The SideStore docs site pages linked below may still say LocalDevVPN; follow this guide instead.
>
> If your Apple ID ever downloaded LocalDevVPN before, it is still in App Store > your account > Purchased and keeps working, but it will get no updates. This guide uses WireGuard.

Claude never handles your Apple ID password. You type it into iloader and SideStore yourself.

## 1. Prerequisites

Source: [SideStore Windows prerequisites](https://docs.sidestore.io/docs/installation/prerequisites), [iloader README](https://github.com/nab138/iloader#how-to-use).

1. Windows 64-bit (32-bit and Windows on Arm are not supported), an iPhone with a passcode, a Wi-Fi connection (installs and refreshes need Wi-Fi; see §4).
2. **iTunes** on Windows, installed from Apple (recommended by the docs; the Microsoft Store version or the Apple Devices app are fallbacks). iloader needs it for usbmuxd.
3. **WireGuard** on the iPhone, free from the App Store ([WireGuard](https://apps.apple.com/app/wireguard/id1441195209), by the WireGuard project). You configure it in §2 after SideStore is installed. SideStore needs this tunnel on whenever it installs, updates or refreshes apps.
4. **iloader**: download the MSI from [github.com/nab138/iloader/releases](https://github.com/nab138/iloader/releases) (or [iloader.app](https://iloader.app)). These are the only official sources.

## 2. Install SideStore with iloader

Source: [SideStore install page](https://docs.sidestore.io/docs/installation/install), [iloader README](https://github.com/nab138/iloader#how-to-use).

1. Plug the iPhone into the PC with USB and tap Trust.
2. Open iloader, sign in with your Apple ID (the docs say it does not need to be the iPhone's own account), pick the device, and choose **Install SideStore (Stable)**. iloader also imports the pairing file.
3. On the iPhone: Settings > General > VPN & Device Management > your Apple ID under Developer App > Trust.
4. Settings > Privacy & Security > scroll to the bottom > **Developer Mode** on. The phone restarts.
5. Open SideStore and sign in with the same Apple ID (you type this yourself).
6. Set up WireGuard (steps from [SideStore issue #1826](https://github.com/SideStore/SideStore/issues/1826); setting names confirmed in SideStore's source):
   1. SideStore > Settings > User Customizations > **Export WireGuard Config**, and share it to the WireGuard app (or save it to Files and import it in WireGuard with **+** > Create from file). Allow the VPN configuration when iOS asks.
   2. SideStore > Settings > User Customizations > **EMProxy (WireGuard) Server**: on.
   3. Close SideStore fully (swipe it away) and open it again.
   4. SideStore > Settings > Developer Options > **Start EMProxy**.
   5. In WireGuard, turn the imported tunnel on.
7. In SideStore, My Apps: tap the "7 DAYS" counter next to SideStore to refresh it. Accept any prompt to revoke or create a signing certificate. If this works, the VPN setup is right.

## 3. Add the Adaptiv source and install

Source URL: `https://patrickmenninger.github.io/adaptiv-ios/source.json` (it exists only after the first release workflow has run).

1. In SideStore, open the Sources tab and add the URL above. **unverified**: the exact button names; the SideStore docs pages I read do not describe adding a source ([FAQ](https://docs.sidestore.io/docs/faq) only lists the community source).
2. Open the Adaptiv source and tap the install/Free button. Keep Wi-Fi and the WireGuard tunnel on.
3. If SideStore asks what to do with app extensions, choose **Keep App Extensions (Use Main Profile)**. Never remove them: the widget and Live Activities live in Adaptiv's extension. ([SideStore #1790](https://github.com/SideStore/SideStore/issues/1790) mentions this prompt for SideStore itself; **unverified** whether it also appears for Adaptiv and whether "Use Main Profile" stops the extension using its own app slot. Record what you see in checklist item 4.)
4. Run the checklist in `docs/checklists/T-101.md`.

## 3a. Sign-in errors (Apple changes, Nov–Dec 2026)

Errors such as **HTTP 401**, **HTTP 503**, **`ADIProvisioningStart failed` (-45063)** or **-22410** when signing in to SideStore are not about your Apple ID or password. On-Device Anisette currently fails, and since 2026-11-20 Apple rejects sign-ins whose client info says `macOS;`. Community fix ([#1790](https://github.com/SideStore/SideStore/issues/1790), [#1755](https://github.com/SideStore/SideStore/issues/1755), [#1765](https://github.com/SideStore/SideStore/issues/1765), [#1745](https://github.com/SideStore/SideStore/issues/1745)); a code fix is pending in [PR #1809](https://github.com/SideStore/SideStore/pull/1809). Do these in order:

**Reset adi.pb first.** Users report that resetting adi.pb *after* editing the headers puts `macOS;` back even with "keep header customizations" checked, which brings the 503 back ([#1745 comments](https://github.com/SideStore/SideStore/issues/1745)).

1. Settings → User Customizations → **On-Device Anisette: off**. Force-quit SideStore and reopen it.
2. Settings → Anisette Servers → **jkcoxson** (`https://mac-ani.jkcoxson.com`), or **SideStore (New)** (`https://new.ani.sidestore.io`). Scroll down and turn **Enable Auto-Rotation off**. Only these Mac-based servers pass Apple's checks; Android-based ones fail.
3. Settings → User Customizations → **Reset adi.pb** → Reset & Sign Out. Force-quit SideStore and reopen it.
4. Settings → User Customizations → Anisette Client Configuration → scroll to **Remote Server Sync** → tap the faint **Fetch** button → **Save as Overrides**.
5. Same screen: set **Client Info** to exactly `<MacBookPro13,3> <Mac OS X;26.6;25F84> <com.apple.AuthKit/1 (com.apple.akd/1.0)>`. The fetched value may say `Mac OS X;10.12.6;16G29`, which gets past the 503 but then fails with -22410. Keep the fetched User Agent. Tap **Save Overrides**.
6. Force-quit SideStore, reopen it, open Anisette Client Configuration and **check Client Info still says `Mac OS X;26.6;25F84`**. Then sign in.

After any later Reset adi.pb, repeat steps 4–6. If it still fails, try the other server from step 2. Don't retry sign-in over and over: each failure is another request to Apple.

**`-45061` "not provisioned for this server … adi_pb is not modern-profile state"** when refreshing (many reports since 2026-12-20, [#1836](https://github.com/SideStore/SideStore/issues/1836)): first only switch the Anisette server to **SideStore (New)** with Auto-Rotation off, then force-quit and refresh. Users report that this is often enough and it does not sign you out. Reset adi.pb signs you out, so leave it for last.

Never tap **Reset to Defaults** in Anisette Client Configuration (it brings `macOS;` back). If SideStore offers to **revoke certificates** after a failed sign-in, decline.

## 4. How refresh works and the limits

Source: [SideStore FAQ](https://docs.sidestore.io/docs/faq), [architecture.md §3](../architecture.md).

- Free-account apps expire after 7 days. SideStore refreshes apps in the background to keep them from expiring; the FAQ gives no refresh frequency. A manual refresh is the counter next to an app in My Apps, with the WireGuard tunnel on.
- With WireGuard, refreshes need **Wi-Fi**. SideStore refuses WireGuard together with its Cellular Refresh option, because iOS pauses the WireGuard tunnel when cellular data changes (SideStore source, `MinimuxerWrapper.swift`). Background refresh starts EMProxy on its own when the EMProxy setting is on (`BackgroundRefreshAppsOperation.swift`).
- The exported tunnel only carries SideStore's own traffic, so it can stay on all the time. SideStore's bundled config (`SideStore/SideStore.conf` in its source) has Address `10.7.0.10/24`, AllowedIPs `10.7.0.1/32` and Endpoint `127.0.0.1:51820`, which is EMProxy running inside SideStore. `10.7.0.1` is the "device" address SideStore talks to.
- Free account: **3 apps at a time including SideStore itself**, and **10 App IDs per week** (FAQ). Whether each app extension counts as one of the 3 is **unverified** in the docs (the FAQ does not address it); architecture.md assumes it does, so SideStore + Adaptiv + the widget extension is 3. The T-101 checklist item 4 tests this on the phone.
- Avoid changing bundle IDs and avoid repeated delete/reinstall, to stay inside the App ID limit.

## 5. When the pairing file breaks

Source: [SideStore common issues](https://docs.sidestore.io/docs/troubleshooting/common-issues), [install page](https://docs.sidestore.io/docs/installation/install).

The pairing file can expire after an update or reset, or at random. For refresh or connection failures (for example "AFC Connection Failure") try, in order, checking after each step:

1. Make sure Wi-Fi and the WireGuard tunnel are both on, and **EMProxy (WireGuard) Server** is on in SideStore.
2. Turn off DNS blockers and any other VPN.
3. Close SideStore, turn the WireGuard tunnel off and on, open SideStore, then Settings > Developer Options > **Start EMProxy**.
4. Export the WireGuard config from SideStore again and re-import it (replacing the old tunnel).
5. Replace the pairing file with iloader (plug the phone in, open iloader, use its pairing file option; iloader can also "manage pairing files" for SideStore). **unverified**: exact menu labels in the current iloader.

**Refresh fails with "unable to reach device endpoint: VPN tunnel iface is up but tunnel peer IP is not yet reachable … DeviceEndpointNotInitialized".** The tunnel is up, but SideStore could not work out or reach the device address `10.7.0.1` inside it (minimuxer `NetworkObserverService.swift`). Try, checking after each:

1. Make sure the WireGuard tunnel shows Active, then SideStore → Settings → Developer Options → **Start EMProxy**. Without EMProxy running, nothing answers at the far end of the tunnel.
2. SideStore → Settings → Connection Config → set **Device IP** to `10.7.0.1` → Confirm. Force-quit and reopen SideStore. This sets the address by hand instead of letting SideStore guess it from the tunnel. **unverified**: exact field names in your SideStore version.
3. Settings → Health Check: VPN Tunnel and Device Reachability should pass.
4. If it still fails, restart the iPhone (this resets the phone's pairing port to its default), turn the WireGuard tunnel on, open SideStore and try again. If SideStore has Settings → Experimental Features → Network Discovery, the `_remotepairing._tcp.` entry shows the current port; put it in Connection Config → RemotePair Port ([#1790](https://github.com/SideStore/SideStore/issues/1790)).

**"Developer Portal Error: SideStore could not determine this device's UDID."** SideStore asks the phone for its UDID through the VPN tunnel using the pairing file (SideStore source, `MinimuxerWrapper.swift` `fetchUDID`), so this error means the tunnel or the pairing file is not working, not the Apple ID. Steps users report working ([#1745](https://github.com/SideStore/SideStore/issues/1745), [#1790](https://github.com/SideStore/SideStore/issues/1790), [#1755](https://github.com/SideStore/SideStore/issues/1755)):

1. Settings → **Health Check**: Wi-Fi, VPN Tunnel, Device Reachability and Pairing File should all pass. A failing VPN or Reachability line → steps 1–4 above first.
2. If SideStore lists both a Lockdown and a Remote Pairing file, long-press **Remote Pairing → Set as Preferred** (iOS 17 and later need the Remote Pairing one), force-quit and reopen. One user fixed this error by importing the Lockdown file and then re-importing the Remote Pairing file.
3. Replace the pairing file with iloader (step 5 above).
4. Last resort: iPhone Settings → Developer → **Clear Trusted Computers**; Settings → Privacy & Security → Developer Mode off and on (restarts); plug in, tap Trust, and reinstall SideStore over the existing one with iloader (same Apple ID, keeps data).

**"Pairing required … valid pairing file".** SideStore has no usable pairing file. Any 64-bit Windows PC works, not only the one used for the first setup: install iTunes and iloader, connect the phone, tap Trust, and place the pairing file into SideStore with iloader. On 2026-12-22 both apps refreshed again after this, on a second PC.

For "pairing file format is ambiguous" errors the docs describe resetting the pairing files in SideStore (Settings > Pairing File Management > Reset Pairing Files), recreating the file with idevice_pair, and importing `ALTPairingFile.mobiledevicepairing`. Never commit a pairing file; `.gitignore` blocks them.

## If SideStore refreshing stops working altogether

Apple is removing apps that SideStore relies on (LocalDevVPN and sing-box MT on 2026-12-10). If WireGuard refreshes stop working too, the fallback is to reinstall Adaptiv from the PC with iloader before the 7 days run out. That needs the PC and a USB cable once a week. **unverified**: whether iloader gives the app the same re-signed bundle ID as SideStore; only then does installing over the existing app keep its data.

## Sources

- https://docs.sidestore.io/docs/installation/prerequisites
- https://docs.sidestore.io/docs/installation/install
- https://docs.sidestore.io/docs/faq
- https://docs.sidestore.io/docs/troubleshooting/common-issues
- https://github.com/nab138/iloader
- https://github.com/jkcoxson/LocalDevVPN (removal notice) and https://github.com/jkcoxson/LocalDevVPN/issues/42
- https://github.com/SideStore/SideStore/issues/1826 (WireGuard replacement steps)
- SideStore source: `SideStore/Core/DeviceApi/MinimuxerWrapper.swift`, `SideStore/Core/Operations/StandaloneOperations/BackgroundRefreshAppsOperation.swift`, `AltStore/Core/Extensions/UserDefaults+AltStore.swift` (`enableEMPforWireguard`)
