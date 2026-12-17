#!/usr/bin/env python3
"""Copy a Ferra Windows .exe and flip its PE subsystem to GUI (2).

The Ferra Windows target emits a console-subsystem PE (3), so a
console window opens next to the browser window. The entry point
does not require a console, so flipping the subsystem field is
enough to run window-only. Trade-off: stdout/stderr diagnostics
(including Win32 bootstrap failures) go nowhere in the GUI copy;
keep the console copy for debugging.

Usage: make-gui-subsystem.py <in.exe> <out.exe>
"""
import shutil
import struct
import sys


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__)
        return 2
    src, dst = sys.argv[1], sys.argv[2]
    shutil.copyfile(src, dst)
    with open(dst, "r+b") as f:
        data = f.read()
        if data[:2] != b"MZ":
            print("error: not a PE file (no MZ)")
            return 1
        pe_off = struct.unpack_from("<I", data, 0x3C)[0]
        if data[pe_off:pe_off + 4] != b"PE\0\0":
            print("error: not a PE file (no PE signature)")
            return 1
        # Optional header starts after signature (4) + COFF (20).
        # PE32+ subsystem field is at optional-header offset 68.
        opt = pe_off + 24
        magic = struct.unpack_from("<H", data, opt)[0]
        if magic != 0x20B:
            print("error: not PE32+")
            return 1
        old = struct.unpack_from("<H", data, opt + 68)[0]
        f.seek(opt + 68)
        f.write(struct.pack("<H", 2))  # IMAGE_SUBSYSTEM_WINDOWS_GUI
    print(f"{dst}: subsystem {old} -> 2 (GUI)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
