# GPSgo

On-device GPS spoofing for iPhone. After a one-time PC setup, GPSgo sets your iPhone's location from the phone itself. It works the way Xcode's "Simulate Location" does, so every app that reads GPS sees the new location.

**Features**
- **Teleport:** tap the map, search a place, or type coordinates.
- **Joystick:** walk or drive around manually at any speed from 1 to 150 km/h.
- **Route simulation:** multi-stop routes that can follow real roads, with loop and pause.
- **Favorites and history.**
- **Stays active in the background,** with automatic reconnect.

**Setup:** see [SETUP.md](SETUP.md).

## How it works

```
GPSgo ──▶ LocalDevVPN loopback (10.7.0.1) ──▶ RemotePairing tunnel :49152 (RPPairing file)
      ──▶ RSD ──▶ developer disk image (auto-mounted; cryptex on iOS 26.4+)
      ──▶ Instruments LocationSimulation ──▶ locationd
```

- The connection code is in `GPSgo/Engine/DeviceLink.swift`. It uses
  [idevice](https://github.com/jkcoxson/idevice) (MIT), which the CI workflow compiles from source.
- `LinkWorker` keeps one connection open, sends only the newest coordinate, and reconnects once if the connection goes stale.
- `SpoofController` handles the modes: teleport, joystick, routes, and a 4-second heartbeat. iOS drops a simulated location that goes quiet.
- Background running uses near-silent audio plus a low-accuracy location session.

## Project layout

```
GPSgo/App        app entry, file-open handling
GPSgo/Engine     device link, worker, controller, routing, storage, keep-alive
GPSgo/Views      map screen, joystick, places sheet, setup screen
Vendor/idevice   module map (CI adds libidevice_ffi.a + idevice.h)
project.yml      XcodeGen spec
.github/workflows/build.yml   builds the unsigned GPSgo.ipa on a macOS runner
```

## Building on a Mac instead

1. `brew install xcodegen` and set up Rust with `rustup target add aarch64-apple-ios`.
2. Run the "Build idevice for iOS" commands from the workflow, then `xcodegen generate`.
3. Open `GPSgo.xcodeproj` and set your team.

## Credits
Built on idevice by Jackson Coxson (MIT). The approach follows open-source on-device tools such as StikDebug and Locus. The developer disk image is downloaded at runtime from doronz88/DeveloperDiskImage.
