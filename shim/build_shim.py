#!/usr/bin/env python3
import sys, struct, subprocess
from pathlib import Path

shim_bin, dtb_path, image_path, out_path = [Path(p) for p in sys.argv[1:5]]
stub = bytearray(shim_bin.read_bytes())
dtb = dtb_path.read_bytes()
img = image_path.read_bytes()

assert img[0x38:0x3c] == b"ARM\x64", "Input is not an ARM64 Linux Image!"
assert len(stub) <= 0x1000, f"Stub too big: {len(stub)}"
assert len(dtb) <= 0x1ff000, f"DTB too big: {len(dtb)}"

text_offset, image_size, flags = struct.unpack_from("<QQQ", img, 0x08)
new_image_size = image_size + 0x200000

# Patch 64-byte ARM64 header in stub
struct.pack_into("<QQQ", stub, 0x08, text_offset, new_image_size, flags)

prefix = bytearray(0x200000)
prefix[:len(stub)] = stub
prefix[0x1000:0x1000+len(dtb)] = dtb

out_path.write_bytes(bytes(prefix) + img)
print(f"Built shimmed ARM64 Image: {out_path} ({out_path.stat().st_size} bytes)")
print(f"  real text_offset=0x{text_offset:x}, real image_size=0x{image_size:x} -> new=0x{new_image_size:x}, flags=0x{flags:x}")
