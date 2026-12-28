#!/bin/sh
# Install the Key Lento Safehouse mod into PengVIn's mods folder.
set -e
cd "$(dirname "$0")"

MODS="$HOME/.local/share/PengVIn/mods"
DEST="$MODS/key-lento"
SO="target/quick/libkey_lento.so"

if [ ! -f "$SO" ]; then
    echo "==> building $SO (cargo build --profile quick)"
    cargo build --profile quick
fi
[ -f "$SO" ] || { echo "build failed: $SO missing"; exit 1; }

echo "==> installing into $DEST"
mkdir -p "$DEST"
cp key-lento/mod.toml "$DEST/mod.toml"
cp "$SO" "$DEST/libkey_lento.so"
rm -rf "$DEST/scripts"
cp -r key-lento/scripts "$DEST/scripts"

# Make sure the mod is enabled in PengVIn's state (vise must be enabled too).
STATE="$MODS/.pengvin/state.toml"
if [ -f "$STATE" ]; then
    if grep -q '^key-lento' "$STATE" 2>/dev/null; then
        sed -i 's/^key-lento.*/key-lento = true/' "$STATE"
    else
        echo 'key-lento = true' >> "$STATE"
    fi
fi

echo "==> installed. Start the game, load a post-Chapter-1 save and walk to Jason's house (Key Lento)."
echo "    VISE log lines start with 'Key Lento Safehouse:'."
