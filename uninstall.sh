#!/bin/sh
# Remove the Key Lento Safehouse mod from PengVIn's mods folder.
#
# The mod has no hotkeys. For a clean removal: disable the mod in PengVIn's mod list (or set
# ENABLED = false in its script), SAVE in game, quit, then run this.
set -e
MODS="$HOME/.local/share/PengVIn/mods"
DEST="$MODS/key-lento"

if [ -d "$DEST" ]; then
    rm -rf "$DEST"
    echo "==> removed $DEST"
else
    echo "==> $DEST not present"
fi

# Drop the enable flag if PengVIn's state file has one (the loader rewrites .last-load itself).
STATE="$MODS/.pengvin/state.toml"
if [ -f "$STATE" ] && grep -q '^key-lento' "$STATE" 2>/dev/null; then
    sed -i '/^key-lento/d' "$STATE"
    echo "==> cleared key-lento from $STATE"
fi

LAST="$MODS/.last-load"
if [ -f "$LAST" ] && grep -q 'key-lento' "$LAST" 2>/dev/null; then
    sed -i '/key-lento/d' "$LAST"
    echo "==> cleared key-lento from $LAST"
fi

echo "==> done. (If the safehouse icon ever lingers on a save, that save was made while the mod was on.)"
