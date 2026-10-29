# Vendor/idevice

Only `module.modulemap` is committed here. The GitHub Actions workflow compiles
[jkcoxson/idevice](https://github.com/jkcoxson/idevice) (MIT) from source for iOS and
drops two files next to it before building the app:

- `libidevice_ffi.a` — the static library
- `idevice.h` — its generated C header (libplist functions are appended to it)

The version is pinned by `IDEVICE_REF` in `.github/workflows/build.yml`. The Swift code
in `GPSgo/Engine/DeviceLink.swift` was written against v0.1.68's function signatures,
so bump the pin deliberately and rebuild if you change it.
