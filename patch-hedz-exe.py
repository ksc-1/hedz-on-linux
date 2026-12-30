#!/usr/bin/env python3
"""Write a patched COPY of HEDZ.EXE. The input file is never changed.

    patch-hedz-exe.py IN OUT [--music] [--display]      (no option = both)

--music    Level music without any Wine or D7VK change. The game opens D:\\Hedz\\Music\\N.MUS
           with mmioOpenA(path, NULL, MMIO_EXCLUSIVE) and then opens the same file again
           with fopen to read its markers; outside Windows 9x's CD-ROM driver the second
           open is refused and the music never starts. One byte: the flags argument at
           0x48bbe7 (push 0x10 = MMIO_EXCLUSIVE) becomes push 0x40 (MMIO_DENYNONE).
--display  No registry tweak needed. The function at 0x490d60 reads the Windows 9x values
           HKLM\\Config\\0001\\Display\\Settings BitsPerPixel / Resolution into three globals
           (0x599004 bits, 0x599008 width, 0x59900c height); without them the game refuses
           to start ("16-bit desktop only"). The function is replaced by code that stores
           16, 800, 600 - the values we otherwise put into the registry - and returns.

Only the known executable is accepted (sha256 below; the copy on the CD and the installed
one are identical). Offsets: .text is file offset 0x400 = address 0x401000.
"""
import hashlib, struct, sys

SHA256 = "1a3034530112d5af9475416d698c52c45ebfa008a4ea3f681fb300932b8fcf7c"
def off(va): return va - 0x401000 + 0x400

MUSIC = (off(0x48bbe7), bytes([0x6a, 0x10]), bytes([0x6a, 0x40]))
def mov(addr, value): return b"\xc7\x05" + struct.pack("<II", addr, value)
DISPLAY_NEW = mov(0x599004, 16) + mov(0x599008, 800) + mov(0x59900c, 600) + b"\xc3"
DISPLAY = (off(0x490d60), bytes.fromhex("558becb83c000000e8a3c50100"), DISPLAY_NEW)

def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    opts = {a for a in sys.argv[1:] if a.startswith("--")}
    if len(args) != 2 or opts - {"--music", "--display"}:
        sys.exit(__doc__)
    if not opts: opts = {"--music", "--display"}
    data = bytearray(open(args[0], "rb").read())
    if hashlib.sha256(data).hexdigest() != SHA256:
        sys.exit("not the known HEDZ.EXE (sha256 differs); nothing written")
    for name, (o, old, new) in (("--music", MUSIC), ("--display", DISPLAY)):
        if name not in opts: continue
        if bytes(data[o:o + len(old)]) != old:
            sys.exit("%s: unexpected bytes at file offset 0x%x; nothing written" % (name, o))
        data[o:o + len(new)] = new
        print("%s: %d byte(s) at file offset 0x%x" % (name, len(new), o))
    open(args[1], "wb").write(data)
    print("wrote", args[1], "sha256", hashlib.sha256(data).hexdigest())

main()
