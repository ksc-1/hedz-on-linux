#!/bin/sh
# Install H.E.D.Z. (1998) into its own Wine prefix from YOUR copy of the game CD,
# without the game's installer (SETUP.EXE is a 16-bit program that current Wine cannot run).
#
#   ./install.sh (--iso FILE | --cd DIR) --d7vk FILE [--prefix DIR]
#
#   --iso FILE     an image of the game CD (.iso): mounted for the install and unmounted
#                  after (only if install.sh mounted it); play.sh then mounts it by itself
#   --cd DIR       the mounted game CD (the folder that contains "Hedz")
#   --d7vk FILE    D7VK's 32-bit ddraw.dll (x32/ddraw.dll from the d7vk-v2.4.zip release)
#   --prefix DIR   Wine prefix to create or reuse (default: ~/.local/share/hedz/prefix)
#
# What it does: creates the prefix, copies the game folder from the CD (the level music
# stays on the CD, as with the original installer), writes the installer's registry keys,
# makes the CD drive D: (a CD-ROM drive), writes HEDZP.EXE (a patched copy of HEDZ.EXE, see
# patch-hedz-exe.py) and puts D7VK's ddraw.dll next to it. HEDZ.EXE itself is not changed.
# Wine is taken from PATH: wine, wineboot, wineserver.
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
PREFIX=${XDG_DATA_HOME:-$HOME/.local/share}/hedz/prefix
CD= ISO= D7VK=
while [ $# -gt 0 ]; do
    case $1 in
        --cd)     CD=$2; shift ;;
        --iso)    ISO=$2; shift ;;
        --d7vk)   D7VK=$2; shift ;;
        --prefix) PREFIX=$2; shift ;;
        -h|--help) sed -n '2,18p' "$0"; exit 0 ;;
        *) echo "install.sh: unknown argument: $1" >&2; exit 1 ;;
    esac
    shift
done
die() { echo "install.sh: $*" >&2; exit 1; }

# --- CD image handling (same code in play.sh) --------------------------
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
{ [ -n "$CD" ] || [ -n "$ISO" ]; } && [ -n "$D7VK" ] \
    || die "usage: install.sh (--iso FILE | --cd DIR) --d7vk FILE [--prefix DIR]"
[ -z "$CD" ] || [ -z "$ISO" ] || die "give --iso or --cd, not both"
for cmd in wine wineboot wineserver python3; do
    command -v $cmd >/dev/null 2>&1 || die "$cmd not found"
done

# Wine 11.20 is the first release that fills system-memory depth buffers on the CPU;
# without that the characters have no heads.
VER=$(wine --version 2>/dev/null | sed -n 's/^wine-\([0-9]*\)\.\([0-9]*\).*/\1 \2/p')
set -- $VER
if [ -z "$1" ] || [ "$1" -lt 11 ] || { [ "$1" -eq 11 ] && [ "$2" -lt 20 ]; }; then
    echo "install.sh: WARNING: $(wine --version 2>/dev/null) is older than Wine 11.20; the game will run but the characters will have no heads." >&2
fi

trap unmount_iso EXIT
trap 'exit 130' INT TERM HUP
if [ -n "$ISO" ]; then
    echo "== mounting $ISO"
    mount_iso "$ISO"
    echo "   mounted at $CD"
fi
[ -d "$CD" ] || die "--cd $CD is not a folder"
CD=$(cd "$CD" && pwd)
SRC=$(find "$CD" -mindepth 1 -maxdepth 1 -iname hedz -type d | head -n 1)
[ -n "$SRC" ] || die "$CD has no Hedz folder - is it the H.E.D.Z. CD?"
EXE=$(find "$SRC" -mindepth 1 -maxdepth 1 -iname hedz.exe | head -n 1)
[ -n "$EXE" ] || die "no Hedz.exe in $SRC"
[ -f "$D7VK" ] || die "--d7vk $D7VK does not exist"
file -b "$D7VK" 2>/dev/null | grep -q 'PE32 executable' \
    || die "$D7VK is not a 32-bit DLL (use x32/ddraw.dll from the D7VK release)"

unset NoDefaultCurrentDirectoryInExePath
mkdir -p "$(dirname "$PREFIX")"
export WINEPREFIX=$(cd "$(dirname "$PREFIX")" && pwd)/$(basename "$PREFIX")
export WINEDEBUG=${WINEDEBUG:--all}
echo "== creating the Wine prefix $WINEPREFIX"
# no Mono / Gecko download dialogs: the game needs neither
WINEDLLOVERRIDES="mscoree,mshtml=" wineboot -i
wineserver -w

DEST="$WINEPREFIX/drive_c/Program Files/Hasbro Interactive/HEDZ"
mkdir -p "$DEST"
echo "== copying the game to $DEST"
(cd "$SRC" && find . -type d) | while read -r d; do mkdir -p "$DEST/$d"; done
# everything except the level music (*.MUS), which the game reads from the CD
(cd "$SRC" && find . -type f ! -iname '*.mus') | while read -r f; do cp "$SRC/$f" "$DEST/$f"; done
mv "$DEST/$(basename "$EXE")" "$DEST/HEDZ.EXE.tmp" && mv "$DEST/HEDZ.EXE.tmp" "$DEST/HEDZ.EXE"
for f in "$CD"/ENGLISH/Hints.txt "$CD"/ENGLISH/Readme.txt; do
    [ -f "$f" ] && cp "$f" "$DEST/"
done
chmod -R u+w "$DEST"

echo "== patching a copy of the executable"
python3 "$HERE/patch-hedz-exe.py" "$DEST/HEDZ.EXE" "$DEST/HEDZP.EXE" \
    || die "the patcher refused HEDZ.EXE (only the English 1998 CD release is known)"

echo "== writing the registry"
REG=$(mktemp)
cat > "$REG" <<'EOR'
REGEDIT4

[HKEY_LOCAL_MACHINE\Software\Vis Interactive\Hedz]
"ExecutableLocation"="C:\\Program Files\\Hasbro Interactive\\HEDZ\\"
"InstalledFromDrive"="D:"
"InstallType"=dword:00000002
"Language"=dword:00000009
"ClipPlane"="0"
"Difficulty"="0"
"FullScreen"="0"
"Lighting"="1"
"LoadLast"="0"
"Models"="1"
"MusicLevel"="100"
"ResMode"="0"
"Restrict"="0"
"SoundLevel"="90"

[HKEY_LOCAL_MACHINE\Software\Hasbro Interactive\HEDZ\B.02.98.a]

EOR
# /reg:32: in a 64-bit prefix a 32-bit program sees HKLM\Software through Wow6432Node
wine reg import "$REG" /reg:32
rm -f "$REG"
wine reg add 'HKCU\Software\Vis Interactive\Hedz' /v ExecutableLocation /d 'C:\windows\' /f >/dev/null
wine reg add 'HKCU\Software\Vis Interactive\Hedz' /v Language /t REG_DWORD /d 9 /f >/dev/null

echo "== drive D: = $CD (CD-ROM)"
ln -sfn "$CD" "$WINEPREFIX/dosdevices/d:"
DEV=$(findmnt -n -o SOURCE --mountpoint "$CD" 2>/dev/null || true)
if [ -n "$DEV" ] && [ -b "$DEV" ]; then ln -sfn "$DEV" "$WINEPREFIX/dosdevices/d::"; else rm -f "$WINEPREFIX/dosdevices/d::"; fi
wine reg add 'HKLM\Software\Wine\Drives' /v d: /d cdrom /f >/dev/null

echo "== D7VK: $D7VK"
cp "$D7VK" "$DEST/ddraw.dll"
# remember the CD folder, or the image, for play.sh
printf '%s\n' "$CD" > "$WINEPREFIX/hedz-cd-path"
if [ -n "$ISO" ]; then printf '%s\n' "$iso" > "$WINEPREFIX/hedz-iso-path"; else rm -f "$WINEPREFIX/hedz-iso-path"; fi
wineserver -w
echo "installed: $(find "$DEST" -type f | wc -l) files. Start the game with: $HERE/play.sh"
[ "$PREFIX" = "${XDG_DATA_HOME:-$HOME/.local/share}/hedz/prefix" ] || echo "(with --prefix $PREFIX)"
