# H.E.D.Z. on Linux

Play **H.E.D.Z.** (Hasbro Interactive / VIS, 1998) on Linux with Wine and D7VK,
using your own copy of the game CD. This repository has no game files: you need 
the original CD or an image of it.

## What you need

| | Version | Why |
|---|---|---|
| **Wine** | **11.20 or newer** | 11.20 is the first Wine that keeps the game's system-memory depth buffers current; on older Wine the characters have no heads. |
| **D7VK** | **2.4 or newer** ([release page](https://github.com/WinterSnowfall/d7vk/releases/tag/v2.4)) | Direct3D on Vulkan for this game. 2.4 fixes the crash in a level / at level quit (a viewport released while still in use). |
| **The game CD** | English 1998 release | Mounted as a disc or as an image. The installer copies the game from it; the game checks for it and plays the level music from it. |
| A GPU with Vulkan | | D7VK runs the 3D through Vulkan. |
| `python3`, `file`, `findmnt` | | Used by the scripts; present on most distributions. |
| `udisksctl` (package `udisks2`) | | Only for a CD image: the scripts use it to mount the image without root. |

Your `HEDZ.EXE` must be the known one (SHA-256
`1a3034530112d5af9475416d698c52c45ebfa008a4ea3f681fb300932b8fcf7c`); the patcher checks it
and refuses any other version.

## Steps

1. **Install Wine 11.20 or newer.** Wine development releases come from
   [WineHQ's packages](https://gitlab.winehq.org/wine/wine/-/wikis/Download) (`winehq-devel`)
   or your distribution. Check with `wine --version`.

2. **Get D7VK 2.4 or newer.** Download `d7vk-v2.x.zip` from its
   [release page](https://github.com/WinterSnowfall/d7vk/releases/tag/v2.5) and unpack it.
   You need `d7vk-v2.x/x32/ddraw.dll`. Only the initial installation needs the file. 

3. **Have the game CD ready.** A disc is usually mounted by your desktop, at a path such
   as `/media/$USER/HEDZ` or `/run/media/$USER/HEDZ`. For an image (`.iso`) there is
   nothing to do: the scripts mount it themselves with `--iso`. Put the image
   somewhere permanent before installing as the script mounts it every play session. 

4. **Install the game into a Wine prefix:**

   Download this repository first:

   ```bash
   git clone https://github.com/ksc-1/hedz-on-linux
   cd hedz-on-linux
   ```

   ```bash
   # from an image of the CD
   ./install.sh --iso ~/hedz.iso --d7vk ~/Downloads/d7vk-v2.5/x32/ddraw.dll
   # or from a mounted disc
   ./install.sh --cd /media/$USER/HEDZ --d7vk ~/Downloads/d7vk-v2.5/x32/ddraw.dll
   ```

   It creates `~/.local/share/hedz/prefix` (change with `--prefix DIR`), copies the game,
   writes `HEDZP.EXE` (see below) and puts D7VK's `ddraw.dll` next to it. 
   `libEGL warning: egl: failed to create dri2 screen` may appear several times. The install still works.
   The `SETUP.EXE` on the HEDZ disk is not used: it is a 16-bit program newer Wine versions won't run.

5. **Play:**

   ```bash
   ./play.sh
   ```

   The game starts in a 640x480 window. If you installed from an image, `play.sh` mounts it
   while you play and unmounts it when the game closes (only if it mounted the image in the 
   first place). If you move the image, give `./play.sh --iso FILE` once; it is remembered. 
   With a real disk, keep it in the drive; if it is mounted somewhere else
   later, give `./play.sh --cd DIR`. If you installed with `--prefix DIR`, use the same 
   here: `./play.sh --prefix DIR`.

## What the exe patch does

`patch-hedz-exe.py IN OUT` writes a patched **copy**; the original `HEDZ.EXE` is never
changed. Two changes, both explained in the script:

- **Level music** (1 byte). The game opens each music file on the CD exclusively and then
  opens the same file a second time to read its markers. Windows 98's CD-ROM driver
  allowed that; Wine (like modern Windows) refuses the second open, so the music never
  starts. The patch opens the file without the exclusive flag.
- **Display check** (31 bytes). The game reads Windows 98's display settings from the
  registry and refuses to start ("16-bit desktop only") without them. The patch replaces
  that read with the values the game expects (16-bit, 800x600). The actual screen mode the
  game uses is unaffected; the same patched file also runs on Windows 98.

## Known limits

- **The CD must be a mounted disc or image** (`--iso` mounts an image for you). A plain folder with a copy of the CD's files
  fails at Start Game with "Please insert the HEDZ CD".
- **English CD only.** Other language releases are not handled (and their `HEDZ.EXE` may
  differ, which the patcher would refuse).
- **NVIDIA (proprietary driver):** `play.sh` switches Wine's OpenGL side to Mesa
  (software), because NVIDIA's OpenGL under Xwayland cannot show the game's 16-bit
  menus. The 3D stays on the GPU through Vulkan. `HEDZ_NO_MESA=1 ./play.sh` turns this off.
- **Runs in a window.** The menus are 640x480; levels use the resolution you pick in the
  game's first menu. For full screen, a scaler such as
  [gamescope](https://github.com/ValveSoftware/gamescope) may work (not tested).

## Tested on

- Wine 12.0-rc3 (WineHQ `winehq-devel`) + D7VK 2.5 + HEDZP.EXE, Debian 13,
  Sway/Xwayland, NVIDIA RTX 4070.

## Where the fixes came from

- Wine: "ddraw: Fill system memory depth buffers on the CPU." (in Wine 11.20).
- D7VK 2.4: "Fixed a viewport detachment bug causing null pointer dereferencing, which has
  fixed crashing in H.E.D.Z." (release notes).
- The exe patch: this repository.

H.E.D.Z. is a trademark of its owners. This project is not affiliated with them and
distributes none of the game's files.
