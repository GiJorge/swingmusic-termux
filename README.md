# Swing Music for Termux (native, no proot)

Run [Swing Music](https://github.com/swingmx/swingmusic) directly in Termux on Android, without proot-distro.

Swing depends on a few compiled libraries (granian, pydantic-core, rapidfuzz and others) that have no Android wheels on PyPI. Building them on a phone takes a long time (granian alone took about 39 minutes). This repo ships them prebuilt in the [Releases](../../releases) so you can skip the compiling.

## Requirements

| Requirement | Details |
|---|---|
| Termux | From F-Droid or GitHub (not the Play Store version) |
| CPU | arm64 (aarch64) |
| Android | Tested on several versions (see below). The installer checks that everything loads |
| Python | 3.14 (check with `python --version`) |
| Storage | about 1 GB free |

## Tested devices

| Device | Android | Result |
|---|---|---|
| Samsung Galaxy S20 Ultra | 13 (wheels built here) | Works |
| Samsung Galaxy M30 | FILL IN | Works |
| Samsung Galaxy A06 | FILL IN | Works |

The wheels were built on Android 13 (API 33) but also run on older versions. If it fails on your device, open an issue with the output of the import test at the end of the installer.

## Install

```bash
pkg install -y curl
curl -fsSL https://raw.githubusercontent.com/GiJorge/swingmusic-termux/main/install.sh | bash
```

The script will:

1. Install the needed Termux packages (ffmpeg, cryptography, psutil, image libraries)
2. Clone Swing Music `v2.1.14` and apply a one-line patch
3. Download the prebuilt wheels from this repo's latest release
4. Create a virtual environment and install the Python dependencies
5. Download the web client and create `~/swing.sh`

## Run

```bash
~/swing.sh
```

Then open `http://localhost:1970` in your phone's browser, or `http://<phone-ip>:1970` from another device on the same Wi-Fi.

Run `termux-setup-storage` once so Swing can read your music folder (for example `~/storage/music`).

### Keep it running in the background

- Set Termux's battery usage to **Unrestricted** in Android settings (important on Samsung One UI).
- `~/swing.sh` already holds a wake lock.
- Optional: run it inside `tmux` so it survives closing the terminal.

## What was changed

- **`showinfm` patch**: `show-in-file-manager` raises `NotImplementedError` on Android. The installer wraps its import in `try/except` in `api/folder.py`. The "show in file manager" button does nothing on a phone anyway.
- **`audioop-lts`**: Python 3.13 removed `audioop`, which Swing's bundled pydub needs.
- **Web client**: installed manually with a matching `version.txt` so Swing doesn't hang trying to download it on first start.
- **Wheel tags**: the wheels were built on Android API 33 and relabelled `android_24` so pip on Termux accepts them. This is on purpose.
- **Not included**: Swing's premium modules. You will see `Premium features unavailable` in the log; it is harmless.

## Building your own wheels

Use this if your Python is not 3.14 or you want a newer Swing version.

```bash
pkg install python rust clang make binutils maturin libffi openssl
export ANDROID_API_LEVEL=$(getprop ro.build.version.sdk)
export CARGO_BUILD_JOBS=3
export CARGO_PROFILE_RELEASE_LTO=off
export CARGO_PROFILE_RELEASE_CODEGEN_UNITS=16
export CFLAGS_aarch64_linux_android="--target=aarch64-linux-android$ANDROID_API_LEVEL"
```

Notes from building granian:

1. Download the sdist from PyPI and build it with `maturin build --release -i python`. Do not use `pip download`, because pip tries to build maturin itself and fails.
2. If a stray `~/Cargo.toml` exists, cargo picks it up as a workspace. Append `[workspace]` to granian's `Cargo.toml`.
3. The `ring` crate needs the versioned target triple, which the `CFLAGS` line above provides.
4. Rename `android_33` in the wheel filename to `android_24` so pip accepts it.

## Troubleshooting

| Problem | Fix |
|---|---|
| Hangs on "No release found... Trying latest" | The web client was not installed. Re-run `install.sh` |
| `ModuleNotFoundError: audioop` | `pip install audioop-lts` inside `~/swingmusic/venv` |
| Killed during a build | Lower `CARGO_BUILD_JOBS` to 1 |
| Wheels refuse to install | Your Python is not 3.14. Build your own wheels |

## Credits

All credit for Swing Music goes to the [swingmx](https://github.com/swingmx) team. This repo only contains an installer and prebuilt Android wheels, and is not affiliated with the Swing Music project.
