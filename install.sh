#!/data/data/com.termux/files/usr/bin/bash
set -e
REPO="https://github.com/GiJorge/swingmusic-termux"
SWING_TAG="v2.1.14"

# wheels are built for one Python version, so check it
PYTAG=$(python -c 'import sys;print(f"cp{sys.version_info[0]}{sys.version_info[1]}")' 2>/dev/null || true)
if [ "$PYTAG" != "cp314" ]; then
  echo "Wheels are built for Python 3.14, you have: $PYTAG"
  echo "Run 'pkg upgrade' or see the README for building your own."
  exit 1
fi

pkg update -y
pkg install -y python git ffmpeg unzip curl python-pillow python-cryptography python-psutil

cd ~
git clone https://github.com/swingmx/swingmusic
cd swingmusic && git checkout "$SWING_TAG"
curl -L "$REPO/raw/main/termux.patch" | git apply

python -m venv --system-site-packages venv
. venv/bin/activate

mkdir -p ~/swing-wheels
for w in $(curl -s https://api.github.com/repos/GiJorge/swingmusic-termux/releases/latest \
    | grep browser_download_url | cut -d'"' -f4); do
  curl -L -o ~/swing-wheels/$(basename "$w") "$w"
done

curl -L -o req.txt "$REPO/raw/main/requirements-termux.txt"
pip install --find-links ~/swing-wheels -r req.txt

# web client + version file so Swing skips its own download
C=~/.config/swingmusic/client
mkdir -p "$C"
curl -L -o /tmp/client.zip https://github.com/swingmx/webclient/releases/download/v3.0.1/client.zip
unzip -o /tmp/client.zip -d "$C"
echo -n "2.1.14" > "$C/version.txt"

echo "Done. Start with: ~/swingmusic-termux/start.sh"
