# GPSgo setup (Windows PC + iPhone on iOS 26.4 or newer)

You use the PC once, about 30–45 minutes the first time. After that everything happens on the iPhone.

## What you need

- A Windows PC and a USB cable for your iPhone.
- A free Apple ID. A throwaway one is fine, since SideStore signs in with it.
- A free GitHub account, which builds the app for you.
- A passcode set on the iPhone.

---

## Part A — On the PC (one time)

### 1. Install the iPhone drivers
Install **iTunes** from apple.com/itunes, not the Microsoft Store version, if you can. iloader and idevice_pair use its USB driver. Plug the iPhone in, unlock it, and tap **Trust**.

### 2. Install SideStore with iloader
1. Download the Windows build of **iloader** from https://github.com/nab138/iloader/releases.
2. Open it and sign in with your Apple ID.
3. Choose **Install SideStore**.
   - If it offers a choice of build, pick **nightly**. On iOS 26.4+, SideStore's on-phone refresh fix was in nightly builds at the time of writing.
   - **LiveContainer + SideStore** also works, but plain SideStore is simpler here.
4. When iloader asks about pairing files, let it place them. It sets up SideStore's own pairing file.

### 3. Turn on Developer Mode on the iPhone
1. Go to **Settings → Privacy & Security → Developer Mode** and turn it on.
2. The iPhone restarts. Confirm **Turn On** after the restart.
3. Go to **Settings → General → VPN & Device Management**, tap your Apple ID, then **Trust**.

### 4. Get GPSgo's pairing file
This step is the reason you need a PC at all. iloader's **Place** buttons only fill in apps on its own list (SideStore, StikDebug…), not GPSgo, so GPSgo's copy is exported by hand.

**Easiest — from iloader:** with the iPhone plugged in, open **Manage Pairing File → Export** and save the file. It contains the Remote-pairing keys GPSgo needs. Send it to your iPhone (iCloud Drive, OneDrive, email) and skip to Part B.

**Or with idevice_pair:**
1. Download **idevice_pair** for Windows from https://github.com/jkcoxson/idevice_pair/releases.
2. With the iPhone plugged in and unlocked, open idevice_pair and select your iPhone.
3. Choose **Remote pairing (RPPairing)**, *not* Lockdown. Click **Generate/Create** and keep the phone unlocked until it finishes. Tap **Trust** if asked.
4. Click **Save to file**.
5. Send the file to your iPhone with iCloud Drive, OneDrive, Google Drive or email to yourself.

> iOS 26.4 and newer reject the older "lockdown" pairing files over LocalDevVPN, so the file must be an RPPairing one.

The PC part is done. You can unplug the phone.

---

## Part B — Build the app on GitHub (one time, from any browser)

1. On github.com, create a new repository, for example `GPSgo`. Private is fine.
2. Upload this project's files, keeping the folder layout.
   - **Watch out for the `.github` folder.** Windows hides it and browser drag-and-drop often skips it. If it's missing after upload, use **Add file → Create new file**, type `.github/workflows/build.yml` as the name, and paste in the contents of that file.
3. Open the repo's **Actions** tab. The **Build GPSgo** run starts by itself. The first run takes about 15–25 minutes, mostly compiling the idevice library. Later runs are quicker.
4. When it finishes with a green check, the repo's **Releases** section has a **latest** release with **GPSgo.ipa** attached.

---

## Part C — On the iPhone

### 5. LocalDevVPN
Install **LocalDevVPN** (free) from the App Store. Open it, allow the VPN configuration, and tap **Connect**.

It isn't a normal VPN. It only routes traffic to the iPhone's own developer services, so your internet traffic and IP are unaffected. Both SideStore and GPSgo need it on.

### 6. Install GPSgo with SideStore
1. In Safari, open your repo's **latest** release and download **GPSgo.ipa**. Sign in to GitHub first if the repo is private.
2. Open **SideStore → My Apps → +** and pick GPSgo.ipa from Files → Downloads.

### 7. First run of GPSgo
GPSgo opens to **Setup**:
1. **Import pairing file** and pick the file from step 4. Other ways: save it into **Files → On My iPhone → GPSgo** (picked up automatically when you open GPSgo), use **Share → GPSgo**, or copy the file's text and use **Paste**.
2. Check that **LocalDevVPN connected** shows a tick.
3. **Download now** fetches the developer disk image, about 20 MB, once.
4. Tap **Test connection**. The log should end with "Test passed — ready to spoof".

### 8. Use it
- **Teleport:** tap the map, search a place, or type `lat, lon`. Then tap **Teleport here**. The star saves a favorite.
- **Joystick:** pick a speed, tap **Start joystick**, and drag the pad. Tap **Done moving** to hold your position.
- **Route:** tap the map to add stops and choose **Follow roads** and/or **Loop**. Set a speed and tap **Start route**. You can pause and resume.
- **Favorites & History:** use the star button at the top right.
- **Stop spoofing** returns the phone to your real GPS.

Leave GPSgo running in the background while spoofing; swiping it away stops the location updates. Keep LocalDevVPN connected the whole time.

---

## Weekly upkeep (free Apple ID)

Apps signed with a free Apple ID expire after **7 days**. Before then, with LocalDevVPN connected, open **SideStore → My Apps → Refresh All**. You can automate this with a Shortcuts automation that runs SideStore's "Refresh All" action daily.

If refreshing fails on your iOS version, make sure you're on SideStore's latest nightly. As a fallback, run iloader on the PC again.

---

## Troubleshooting

Open **Setup → Log** to see the exact step that failed.

| Log says | Fix |
|---|---|
| "Read pairing file" | Re-import. Make sure it's the **RPPairing** file from idevice_pair. |
| "Connect through LocalDevVPN" | Open LocalDevVPN and tap Connect. Connecting on Wi-Fi the first time helps. If it still fails, make a new RPPairing file. |
| "Install disk image" / "Mount disk image" | Needs internet, because Apple signs the image for your phone. Try **Download again**, then Test. |
| "Open developer services" | Developer Mode is off, or the image didn't mount. Check step 3 and retry. |
| Location drops after a while | Allow GPSgo location access **Always** when asked, and don't force-quit it. |
| An app ignores the fake location | Some apps detect developer-simulated GPS. That's a limit of this method. |

After a phone restart the spoof is cleared and the disk image unmounts. GPSgo remounts it automatically the next time you teleport.

---

## Good to know
- Apple can change iOS in ways that break this. If an update breaks it, an updated idevice version (`IDEVICE_REF` in the workflow) usually follows.
- Using spoofed location in games or apps that forbid it can get accounts banned. Pokémon GO is one example.
