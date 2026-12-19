# GPSgo setup (Windows PC + iPhone on iOS 26.4 or newer)

You need the PC for the first setup and then once a week to reinstall (free Apple ID). Spoofing itself happens entirely on the iPhone.

## What you need

- A Windows PC and a USB cable for your iPhone.
- A free Apple ID. A throwaway one is fine, since iloader signs in with it.
- A passcode set on the iPhone.
- **WireGuard** from the App Store (free). This replaced LocalDevVPN, which Apple removed from the App Store in December 2026.

---

## Part A — On the PC

### 1. Install the iPhone drivers
Install **iTunes** or **Apple Devices** from Apple. iloader uses its USB driver. Plug the iPhone in, unlock it, and tap **Trust**.

### 2. Install iloader
Download the Windows build from https://github.com/nab138/iloader/releases, open it, and sign in with your Apple ID.

### 3. Export the pairing file
With the iPhone plugged in and unlocked, open **Manage Pairing File → Export** and save the file. Send it to the iPhone with iCloud Drive, OneDrive or email.

> iOS 26.4 and newer need a **Remote pairing (RPPairing)** file. iloader's export includes one. idevice_pair in **Remote pairing** mode works too.

### 4. Install GPSgo
1. Download **GPSgo.ipa** from the repo's **latest** release: https://github.com/randharrison1-png/GPSgo/releases/tag/latest
2. In iloader, choose the option to install/import an IPA and pick GPSgo.ipa.

---

## Part B — On the iPhone (one time)

### 5. Allow sideloaded apps
1. **Settings → Privacy & Security → Developer Mode** → on. The iPhone restarts; tap **Turn On** afterwards.
2. **Settings → General → VPN & Device Management** → tap your Apple ID → **Trust**.

### 6. Set up the WireGuard tunnel
1. Install **WireGuard** from the App Store.
2. Open GPSgo → **Setup** (gear icon) → **Add GPSgo tunnel to WireGuard**, and pick **WireGuard** in the share sheet. Tap **Allow** when iOS asks to add a VPN configuration.
   - If WireGuard isn't in the share sheet: choose **Save to Files**, then in WireGuard tap **+ → Create from file or archive** and pick `GPSgo.conf`.
   - Or tap **Copy tunnel config** and paste it into WireGuard's **+ → Create from scratch**.
3. In WireGuard, switch the **GPSgo** tunnel **on**.

The tunnel only carries GPSgo's connection to your own iPhone (10.7.0.x). Your internet traffic and IP address aren't affected. GPSgo itself is the other end of the tunnel, so it only works while GPSgo is running.

### 7. Finish setup in GPSgo
In **Setup**:
1. **Import pairing file** and pick the file from step 3. You can also save it into **Files → On My iPhone → GPSgo**, use **Share → GPSgo**, or copy the file's text and use **Paste**.
2. Check that **WireGuard tunnel on** shows a tick.
3. **Download now** fetches the developer disk image, about 20 MB, once.
4. Tap **Test connection**. Be on **Wi-Fi** for this. The log should end with "Test passed — ready to spoof".

### 8. Use it
- **Teleport:** tap the map, search a place, or type `lat, lon`. Then tap **Teleport here**. The star saves a favorite.
- **Joystick:** pick a speed, tap **Start joystick**, and drag the pad. Tap **Done moving** to hold your position.
- **Route:** tap the map to add stops and choose **Follow roads** and/or **Loop**. Set a speed and tap **Start route**. You can pause and resume.
- **Favorites & History:** use the star button at the top right.
- **Stop spoofing** returns the phone to your real GPS.

Each time: switch the GPSgo tunnel on in WireGuard, open GPSgo, and start spoofing on Wi-Fi. Once it's running it can carry on over cellular. Leave GPSgo running in the background; swiping it away stops the spoof.

### Leaving Wi-Fi
iOS lets an **existing** connection to the developer services keep running over cellular, but it won't let GPSgo **open a new one** unless the phone is on Wi-Fi or in Airplane Mode. So:
- **Start the spoof on Wi-Fi**, then leave. GPSgo keeps using the same connection and retries on it if the hand-off to cellular causes a hiccup.
- **To start (or restart) a spoof with no Wi-Fi around:** leave the WireGuard tunnel on, turn on **Airplane Mode**, open GPSgo and wait until it says **Spoofing**, then turn Airplane Mode off. GPSgo tells you this itself if the connection drops while you're off Wi-Fi.

---

## Spoofing for a long time (a day or more)

GPSgo has to stay running for the spoof to hold. Locking the phone is fine; these are what end it:

- **GPSgo is closed** — by swiping it away, or by iOS when it needs memory.
- **The WireGuard tunnel is turned off.**
- **The phone restarts** (including iOS updates).
- **The 7-day signature runs out.** Reinstall with iloader *before* a long session, so it can't expire in the middle.

**Failsafe alarm.** While spoofing, GPSgo keeps an alarm set about 2 minutes ahead and pushes it back every time the phone confirms the fake location. If the spoof stops for any reason, even if iOS closed GPSgo, the alarm goes off ("GPSgo stopped spoofing"), with reminders after 10 and 30 minutes. Opening GPSgo then resumes the spoof at the same spot.

iOS doesn't let any app turn off Location Services, so if you want location fully off when the alarm fires, that's a manual step: **Settings → Privacy & Security → Location Services**.

For the best chance of an unbroken run:
- Allow notifications for GPSgo (**Setup → Allow failsafe alerts**), and let them through Focus / Do Not Disturb.
- Allow GPSgo location access **Always**.
- Keep the phone charging, and keep **Low Power Mode off**.
- Avoid heavy apps (big games, long video recording) during the session; they're what make iOS close background apps.
- The map shows **"Confirmed Ns ago"** while spoofing. It turns red if the phone stops confirming.
- Test with a few hours first, then overnight, before relying on it for 36 hours.

---

## Weekly upkeep (free Apple ID)

Apps signed with a free Apple ID expire after **7 days**. Before then, plug into the PC and install GPSgo.ipa again with iloader. Your pairing file, favorites and history are kept. WireGuard is an App Store app, so it never expires.

---

## Troubleshooting

Open **Setup → Log** to see the exact step that failed.

| Log says | Fix |
|---|---|
| "Read pairing file" | Re-import. Use iloader's **Export** or an idevice_pair **Remote pairing** file. |
| "Connect through the tunnel (WireGuard)" | Make sure the GPSgo tunnel is on in WireGuard and you're on Wi-Fi. Turn the tunnel off and on, reopen GPSgo, and retry. If it still fails, export a new pairing file. |
| "Port 51820 is in use…" | Another app (usually SideStore) is running the same loopback. Close it from the app switcher and reopen GPSgo. |
| "Install disk image" / "Mount disk image" | Needs internet, because Apple signs the image for your phone. Try **Download again**, then Test. |
| "Open developer services" | Developer Mode is off, or the image didn't mount. Check step 5 and retry. |
| Location drops after a while | Allow GPSgo location access **Always** when asked, and don't force-quit it. |
| An app ignores the fake location | Some apps detect developer-simulated GPS. That's a limit of this method. |

After a phone restart the spoof is cleared and the disk image unmounts. GPSgo remounts it automatically the next time you teleport.

**Already have LocalDevVPN installed?** It still works. Connect it instead of WireGuard; GPSgo's Setup shows a **Use LocalDevVPN instead** button when it's installed. Don't delete it, and turn off **Settings → App Store → Offload Unused Apps** so iOS doesn't remove it.

---

## Good to know
- Apple is tightening this area: LocalDevVPN was removed from the App Store in December 2026, and some other apps dropped the same loopback feature. If WireGuard stops working, the fix would be another update to GPSgo.
- iOS updates can also break it. If one does, an updated idevice version (`IDEVICE_REF` in the workflow) usually follows.
- Using spoofed location in games or apps that forbid it can get accounts banned. Pokémon GO is one example.
