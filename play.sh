#!/bin/sh
# Start H.E.D.Z. as installed by install.sh: HEDZP.EXE with D7VK, in a 640x480 Wine window.
#
#   ./play.sh [--iso FILE | --cd DIR] [--prefix DIR]
#
#   --iso FILE     an image of the game CD (.iso): mounted while the game runs, unmounted
#                  after (only if play.sh mounted it), and remembered for next time.
#                  install.sh --iso remembers it too, so a plain ./play.sh is enough.
#   --cd DIR       where the game CD is mounted now, if it moved since install.sh
#                  (the game checks for its CD at Start Game and plays the level music from it)
#   --prefix DIR   the prefix given to install.sh (default: ~/.local/share/hedz/prefix)
#
# On the proprietary NVIDIA driver, Wine's OpenGL side (used for the game's 2D menus) is
# switched to Mesa, because NVIDIA's OpenGL under Xwayland cannot show the game's 16-bit
# picture. D7VK's 3D still runs through Vulkan on the GPU. HEDZ_NO_MESA=1 turns that off.
# Wine's output goes to hedz.log in the prefix.
PREFIX=${XDG_DATA_HOME:-$HOME/.local/share}/hedz/prefix
CD= ISO=
while [ $# -gt 0 ]; do
    case $1 in
        --cd)     CD=$2; shift ;;
        --iso)    ISO=$2; shift ;;
        --prefix) PREFIX=$2; shift ;;
        -h|--help) sed -n '2,16p' "$0"; exit 0 ;;
        *) echo "play.sh: unknown argument: $1" >&2; exit 1 ;;
    esac
    shift
done
die() { echo "play.sh: $*" >&2; exit 1; }

# --- CD image handling (same code in install.sh) --------------------------
# udisksctl attaches and mounts without root. Only what this script attached or mounted
# is undone at exit; an image that was already mounted is left as it was.
ISO_DEV= ISO_ATTACHED= ISO_MOUNTED=
iso_loop_dev() {  # print the loop device whose backing file is $1, if there is one
    for f in /sys/block/loop*/loop/backing_file; do
        [ -r "$f" ] && [ "$(cat "$f")" = "$1" ] || continue
        f=${f#/sys/block/}; echo "/dev/${f%%/*}"; return 0
    done
    return 1
}
mount_iso() {  # mount image $1 (attach it first if needed); sets iso and CD (mount point)
    command -v udisksctl >/dev/null 2>&1 \
        || die "udisksctl not found (package udisks2) - mount the image yourself and use --cd DIR"
    iso=$(readlink -f -- "$1") && [ -f "$iso" ] || die "--iso $1: no such file"
    if ! ISO_DEV=$(iso_loop_dev "$iso"); then
        udisksctl loop-setup -r -f "$iso" >/dev/null || die "could not attach $iso"
        ISO_ATTACHED=1
        ISO_DEV=$(iso_loop_dev "$iso") || die "attached $iso but cannot find its loop device"
    fi
    # some desktops mount a new loop device by themselves a moment after it appears
    err=
    for _ in 1 2 3 4 5; do
        CD=$(findmnt -n -o TARGET --source "$ISO_DEV" 2>/dev/null | head -n 1)
        [ -n "$CD" ] && return 0
        err=$(udisksctl mount -b "$ISO_DEV" 2>&1 >/dev/null) && { ISO_MOUNTED=1; continue; }
        sleep 1
    done
    die "could not mount $ISO_DEV ($iso): $err"
}
unmount_iso() {  # undo what mount_iso did, and nothing more
    [ -n "$ISO_DEV" ] && { [ -n "$ISO_ATTACHED" ] || [ -n "$ISO_MOUNTED" ]; } || return 0
    if findmnt -n --source "$ISO_DEV" >/dev/null 2>&1; then
        udisksctl unmount -b "$ISO_DEV" >/dev/null || {
            echo "${0##*/}: could not unmount $ISO_DEV; do it later with: udisksctl unmount -b $ISO_DEV" >&2
            return 0; }
    fi
    # udisks usually removes the loop device by itself on unmount
    if [ -n "$ISO_ATTACHED" ] && [ -e "/sys/block/${ISO_DEV#/dev/}/loop/backing_file" ]; then
        udisksctl loop-delete -b "$ISO_DEV" >/dev/null 2>&1 || true
    fi
}
# ----------------------------------------------------------------------------------------

[ -z "$CD" ] || [ -z "$ISO" ] || die "give --iso or --cd, not both"
[ -d "$PREFIX" ] || die "no prefix at $PREFIX - run install.sh first"
export WINEPREFIX=$(cd "$PREFIX" && pwd)
GAME="$WINEPREFIX/drive_c/Program Files/Hasbro Interactive/HEDZ"
[ -f "$GAME/HEDZP.EXE" ] || die "$GAME/HEDZP.EXE missing - run install.sh first"
[ -f "$GAME/ddraw.dll" ] || die "$GAME/ddraw.dll (D7VK) missing - run install.sh again"

# without --cd or --iso: the image or folder used last time
if [ -z "$CD" ] && [ -z "$ISO" ]; then
    ISO=$(cat "$WINEPREFIX/hedz-iso-path" 2>/dev/null)
    [ -n "$ISO" ] || CD=$(cat "$WINEPREFIX/hedz-cd-path" 2>/dev/null)
fi
trap unmount_iso EXIT
# Ctrl+C: stop the game as well, so the image is free to unmount
trap 'wineserver -k 2>/dev/null; exit 130' INT TERM HUP
if [ -n "$ISO" ]; then
    mount_iso "$ISO"
    printf '%s\n' "$iso" > "$WINEPREFIX/hedz-iso-path"
else
    rm -f "$WINEPREFIX/hedz-iso-path"
fi
[ -n "$CD" ] && [ -d "$CD" ] && ls "$CD" | grep -qi '^hedz$' \
    || die "the game CD is not mounted at ${CD:-(unknown)} - mount it, or give --cd DIR or --iso FILE"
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
# let Wine close the CD's files before the EXIT trap unmounts it
wineserver -w
exit $status
