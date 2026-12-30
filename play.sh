#!/bin/sh
# Start H.E.D.Z. as installed by install.sh: HEDZP.EXE with D7VK, in a 640x480 Wine window.
#
#   ./play.sh [--cd DIR] [--prefix DIR]
#
#   --cd DIR       where the game CD is mounted now, if it moved since install.sh
#                  (the game checks for its CD at Start Game and plays the level music from it)
#   --prefix DIR   the prefix given to install.sh (default: ~/.local/share/hedz/prefix)
#
# On the proprietary NVIDIA driver, Wine's OpenGL side (used for the game's 2D menus) is
# switched to Mesa, because NVIDIA's OpenGL under Xwayland cannot show the game's 16-bit
# picture. D7VK's 3D still runs through Vulkan on the GPU. HEDZ_NO_MESA=1 turns that off.
# Wine's output goes to hedz.log in the prefix.
PREFIX=${XDG_DATA_HOME:-$HOME/.local/share}/hedz/prefix
CD=
while [ $# -gt 0 ]; do
    case $1 in
        --cd)     CD=$2; shift ;;
        --prefix) PREFIX=$2; shift ;;
        -h|--help) sed -n '2,13p' "$0"; exit 0 ;;
        *) echo "play.sh: unknown argument: $1" >&2; exit 1 ;;
    esac
    shift
done
die() { echo "play.sh: $*" >&2; exit 1; }
[ -d "$PREFIX" ] || die "no prefix at $PREFIX - run install.sh first"
export WINEPREFIX=$(cd "$PREFIX" && pwd)
GAME="$WINEPREFIX/drive_c/Program Files/Hasbro Interactive/HEDZ"
[ -f "$GAME/HEDZP.EXE" ] || die "$GAME/HEDZP.EXE missing - run install.sh first"
[ -f "$GAME/ddraw.dll" ] || die "$GAME/ddraw.dll (D7VK) missing - run install.sh again"

[ -n "$CD" ] || CD=$(cat "$WINEPREFIX/hedz-cd-path" 2>/dev/null)
[ -n "$CD" ] && [ -d "$CD" ] && ls "$CD" | grep -qi '^hedz$' \
    || die "the game CD is not mounted at ${CD:-(unknown)} - mount it, or give --cd DIR"
CD=$(cd "$CD" && pwd)
ln -sfn "$CD" "$WINEPREFIX/dosdevices/d:"
DEV=$(findmnt -n -o SOURCE --mountpoint "$CD" 2>/dev/null || true)
if [ -n "$DEV" ] && [ -b "$DEV" ]; then ln -sfn "$DEV" "$WINEPREFIX/dosdevices/d::"; else rm -f "$WINEPREFIX/dosdevices/d::"; fi
printf '%s\n' "$CD" > "$WINEPREFIX/hedz-cd-path"

if [ -e /proc/driver/nvidia/version ] && [ -z "$HEDZ_NO_MESA" ]; then
    export __GLX_VENDOR_LIBRARY_NAME=mesa
    for f in /usr/share/glvnd/egl_vendor.d/50_mesa.json /etc/glvnd/egl_vendor.d/50_mesa.json; do
        [ -f "$f" ] && { export __EGL_VENDOR_LIBRARY_FILENAMES=$f; break; }
    done
fi
# Wine would otherwise not find HEDZP.EXE in the current folder if this is set
unset NoDefaultCurrentDirectoryInExePath
export WINEDEBUG=${WINEDEBUG:--all}
cd "$GAME" || die "cannot enter $GAME"
WINEDLLOVERRIDES="ddraw=n,b" wine explorer /desktop=hedz,640x480 HEDZP.EXE >"$WINEPREFIX/hedz.log" 2>&1
status=$?
wineserver -w
exit $status
