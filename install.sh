#!/data/data/com.termux/files/usr/bin/bash
# Swing Music native installer for Termux (no proot)
# Needs: arm64, Android 13+ (API 33), Python 3.14
set -e

OWNER="GiJorge"
REPO="swingmusic-termux"
SWING_TAG="v2.1.14"
SWING_VERSION="${SWING_TAG#v}"
# Commit your working setup used (run: cd ~/swingmusic && git rev-parse HEAD)
SWING_COMMIT="7f5a66023fe731f29856246a4d8f5cc4c36d252f"

say() { printf '\n==> %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

# ---------- checks ----------
[ "$(uname -m)" = "aarch64" ] || die "Only arm64 (aarch64) devices are supported."
SDK=$(getprop ro.build.version.sdk)
if ! [ "$SDK" -ge 33 ] 2>/dev/null; then
  echo "WARNING: The wheels were built on Android 13 (API 33). You have API $SDK."
  echo "It may still work. The script will test it at the end. Continuing in 5 seconds (Ctrl+C to cancel)..."
  sleep 5
fi

say "Installing system packages"
pkg update -y
pkg install -y python git curl unzip ffmpeg \
  python-cryptography python-psutil \
  libjpeg-turbo libpng freetype libwebp zlib libffi openssl

PYTAG=$(python -c 'import sys;print(f"cp{sys.version_info[0]}{sys.version_info[1]}")')
[ "$PYTAG" = "cp314" ] || die "Prebuilt wheels are for Python 3.14, you have $PYTAG. See README: 'Building your own wheels'."

# ---------- Swing Music source ----------
say "Getting Swing Music $SWING_TAG"
cd "$HOME"
if [ ! -d swingmusic ]; then
  git clone https://github.com/swingmx/swingmusic
fi
cd swingmusic
git fetch --tags
git checkout -- . 2>/dev/null || true
if [ -n "$SWING_COMMIT" ]; then
  git checkout "$SWING_COMMIT"
elif git rev-parse -q --verify "refs/tags/$SWING_TAG" >/dev/null; then
  git checkout "$SWING_TAG"
elif git rev-parse -q --verify "refs/tags/$SWING_VERSION" >/dev/null; then
  git checkout "$SWING_VERSION"
else
  echo "WARNING: no tag for $SWING_TAG found, using the default branch."
fi

# Use the version the checked-out code really reports
FOUND=$(grep -m1 -E '^version *= *"' pyproject.toml 2>/dev/null | cut -d'"' -f2 || true)
[ -n "$FOUND" ] && SWING_VERSION="$FOUND"
echo "Swing Music version: $SWING_VERSION"

# Patch: showinfm raises NotImplementedError on Android; make it harmless
say "Applying Termux patch"
python - <<'EOF'
import pathlib
p = pathlib.Path("src/swingmusic/api/folder.py")
s = p.read_text()
old = "from showinfm import show_in_file_manager"
new = (
    "try:\n"
    "    from showinfm import show_in_file_manager\n"
    "except NotImplementedError:\n"
    "    def show_in_file_manager(*args, **kwargs):\n"
    "        pass"
)
if "except NotImplementedError" not in s:
    assert old in s, "folder.py changed upstream, patch needs updating"
    p.write_text(s.replace(old, new, 1))
EOF

# ---------- prebuilt wheels ----------
say "Downloading prebuilt wheels"
mkdir -p "$HOME/swing-wheels"
URLS=$(curl -fsSL "https://api.github.com/repos/$OWNER/$REPO/releases/latest" \
  | grep browser_download_url | cut -d'"' -f4)
[ -n "$URLS" ] || die "No wheels found in the latest release of $OWNER/$REPO."
for u in $URLS; do
  f="$HOME/swing-wheels/$(basename "$u")"
  [ -f "$f" ] || curl -fL -o "$f" "$u"
done

# ---------- python environment ----------
say "Creating virtual environment"
python -m venv --system-site-packages venv
. venv/bin/activate
pip install --upgrade pip >/dev/null 2>&1 || true

say "Building requirements list"
# Drop dev/desktop/test-only packages, and packages supplied by pkg
grep -vE '^(locust|nuitka|memory-profiler|pystray|python-xlib|show-in-file-manager|pyxdg|pyzmq|msgpack|gevent|geventhttpclient|zope-|configargparse|flask-login|pytest|pluggy|iniconfig|pygments|pywin32|pyobjc|colorama|cryptography|psutil|pillow|cffi)(==| )' \
  requirements.txt > "$HOME/req-termux.txt"
# Versions matching the prebuilt wheels
cat >> "$HOME/req-termux.txt" <<'EOF'
pillow==13.0.0
cffi==2.1.1
audioop-lts
EOF

say "Installing Python packages"
pip install --find-links "$HOME/swing-wheels" -r "$HOME/req-termux.txt"
pip install show-in-file-manager --no-deps

say "Installing Swing Music itself"
pip install -e . --no-deps || echo "Editable install failed, the launcher will use PYTHONPATH instead."

say "Testing compiled packages"
if ! python -c "import granian, pydantic_core, rapidfuzz, PIL, xxhash, greenlet, audioop" 2>"$HOME/swing-import-test.log"; then
  echo "ERROR: A compiled package failed to load:"
  tail -n 5 "$HOME/swing-import-test.log"
  if ! [ "$SDK" -ge 33 ] 2>/dev/null; then
    echo "This is most likely because your Android (API $SDK) is older than 13 (API 33)."
    echo "Build your own wheels instead, see the README."
  fi
  exit 1
fi

# ---------- web client ----------
say "Installing web client"
CLIENT="$HOME/.config/swingmusic/client"
rm -rf "$CLIENT"
mkdir -p "$CLIENT"
CLIENT_URL=$(curl -fsSL https://api.github.com/repos/swingmx/webclient/releases/latest \
  | grep browser_download_url | grep client.zip | cut -d'"' -f4 | head -n1)
[ -n "$CLIENT_URL" ] || CLIENT_URL="https://github.com/swingmx/webclient/releases/download/v3.0.1/client.zip"
curl -fL -o "$HOME/client.zip" "$CLIENT_URL"
unzip -o "$HOME/client.zip" -d "$CLIENT" >/dev/null
# Swing re-downloads the client if this doesn't match the app version
printf '%s' "$SWING_VERSION" > "$CLIENT/version.txt"

# ---------- launcher ----------
cat > "$HOME/swing.sh" <<'EOF'
#!/data/data/com.termux/files/usr/bin/bash
termux-wake-lock
cd "$HOME/swingmusic" && . venv/bin/activate
export PYTHONPATH="$HOME/swingmusic/src${PYTHONPATH:+:$PYTHONPATH}"
exec python -m swingmusic --host 0.0.0.0 --port 1970
EOF
chmod +x "$HOME/swing.sh"

say "Done!"
echo "Run:   ~/swing.sh"
echo "Open:  http://localhost:1970"
echo "Tip:   run 'termux-setup-storage' once so Swing can see your music folder."
