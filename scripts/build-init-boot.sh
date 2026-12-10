#!/usr/bin/env bash
# Build bare-metal init_boot.img (Android Boot Header v4, LZ4 Legacy) for Motorola Razr 2024 (aito / MT6878)
# Uses collision-free /omarchy/bin/busybox layout so vendor_boot's /bin -> /system/bin symlink never breaks PID 1.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
OUT_DIR="${1:-$REPO_DIR/out}"
BUSYBOX_BIN="${2:-}"

mkdir -p "$OUT_DIR/initboot-root/omarchy/bin" \
         "$OUT_DIR/initboot-root/proc" \
         "$OUT_DIR/initboot-root/sys" \
         "$OUT_DIR/initboot-root/dev" \
         "$OUT_DIR/initboot-root/tmp" \
         "$OUT_DIR/initboot-root/run"

if [ -z "$BUSYBOX_BIN" ]; then
  echo "Downloading Alpine static aarch64 busybox..."
  TMP_APK="$OUT_DIR/busybox-static.apk"
  curl -fsSL "https://dl-cdn.alpinelinux.org/alpine/v3.21/main/aarch64/busybox-static-1.37.0-r12.apk" -o "$TMP_APK" 2>/dev/null || \
    { echo "ERROR: Pass a static aarch64 busybox binary as \$2 if Alpine URL changed."; exit 1; }
  tar -xzf "$TMP_APK" -C "$OUT_DIR" bin/busybox.static
  BUSYBOX_BIN="$OUT_DIR/bin/busybox.static"
fi

cp "$BUSYBOX_BIN" "$OUT_DIR/initboot-root/omarchy/bin/busybox"
chmod 755 "$OUT_DIR/initboot-root/omarchy/bin/busybox"

# Create essential applet symlinks under /omarchy/bin
for app in sh ash ls cat echo mount umount mkdir mknod ln rm cp mv chmod sleep grep sed awk cut wc head tail ps pidof kill pkill insmod rmmod lsmod ip ifconfig route ping nc tar gzip gunzip dmesg uptime df free clear reboot poweroff sync chroot env tr find basename dirname readlink; do
  ln -sf busybox "$OUT_DIR/initboot-root/omarchy/bin/$app"
done

cp "$REPO_DIR/initramfs/init" "$OUT_DIR/initboot-root/init"
chmod 755 "$OUT_DIR/initboot-root/init"

echo "Packing cpio..."
(cd "$OUT_DIR/initboot-root" && find . | cpio -o -H newc --quiet) > "$OUT_DIR/omarchy-init_boot.cpio"

echo "Compressing with LZ4 Legacy (0x184c2102) and wrapping in Android Header v4..."
python3 - "$OUT_DIR/omarchy-init_boot.cpio" "$OUT_DIR/omarchy-init_boot.img" <<'PY'
import ctypes, struct, sys

raw = open(sys.argv[1], "rb").read()
lib = ctypes.CDLL("liblz4.so.1")
out = bytearray(struct.pack("<I", 0x184c2102))
BLK = 8 * 1024 * 1024
pos = 0
while pos < len(raw):
    chunk = raw[pos:pos+BLK]
    pos += len(chunk)
    bound = lib.LZ4_compressBound(len(chunk))
    dst = ctypes.create_string_buffer(bound)
    csize = lib.LZ4_compress_default(chunk, dst, len(chunk), bound)
    assert csize > 0
    out += struct.pack("<I", csize) + dst.raw[:csize]

# Round-trip verify
off = 4
dec = bytearray()
while off < len(out):
    csz = struct.unpack_from("<I", out, off)[0]
    off += 4
    cblk = bytes(out[off:off+csz])
    off += csz
    dbuf = ctypes.create_string_buffer(BLK)
    dsz = lib.LZ4_decompress_safe(cblk, dbuf, csz, BLK)
    assert dsz > 0
    dec += dbuf.raw[:dsz]
assert bytes(dec) == raw, "LZ4 Legacy round-trip failed!"

rd = bytes(out)
hdr = struct.pack("<8sIIII4II1536sI", b"ANDROID!", 0, len(rd), 0, 1584, 0, 0, 0, 0, 4, b"", 0)
hdr = hdr.ljust(4096, b"\x00")
pad = (-len(rd)) % 4096
img = hdr + rd + b"\x00" * pad
open(sys.argv[2], "wb").write(img)
print(f"Built {sys.argv[2]} ({len(img)} bytes, LZ4 Legacy round-trip verified)")
PY
