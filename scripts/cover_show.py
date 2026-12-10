#!/usr/bin/env python3
"""
Single-shot clean DRM cover-screen renderer for Motorola Razr 2024 (DSI-2 / CRTC 3).
Writes one clean XRGB8888 (or RGB565) frame via drmModeSetCrtc without page-flipping,
preventing csot_nt37705's column-latch artifact on bare-metal mediatek-drm.
"""
import ctypes, fcntl, mmap, os, signal, struct, sys, time

libdrm = ctypes.CDLL("libdrm.so.2")

class drmModeModeInfo(ctypes.Structure):
    _fields_ = [
        ("clock", ctypes.c_uint32),
        ("hdisplay", ctypes.c_uint16), ("hsync_start", ctypes.c_uint16),
        ("hsync_end", ctypes.c_uint16), ("htotal", ctypes.c_uint16), ("hskew", ctypes.c_uint16),
        ("vdisplay", ctypes.c_uint16), ("vsync_start", ctypes.c_uint16),
        ("vsync_end", ctypes.c_uint16), ("vtotal", ctypes.c_uint16), ("vscan", ctypes.c_uint16),
        ("vrefresh", ctypes.c_uint32), ("flags", ctypes.c_uint32),
        ("type", ctypes.c_uint32), ("name", ctypes.c_char * 32)
    ]

class drmModeConnector(ctypes.Structure):
    _fields_ = [
        ("connector_id", ctypes.c_uint32), ("encoder_id", ctypes.c_uint32),
        ("connector_type", ctypes.c_uint32), ("connector_type_id", ctypes.c_uint32),
        ("connection", ctypes.c_uint32), ("mmWidth", ctypes.c_uint32),
        ("mmHeight", ctypes.c_uint32), ("subpixel", ctypes.c_uint32),
        ("count_modes", ctypes.c_int), ("modes", ctypes.POINTER(drmModeModeInfo)),
        ("count_props", ctypes.c_int), ("props", ctypes.POINTER(ctypes.c_uint32)),
        ("prop_values", ctypes.POINTER(ctypes.c_uint64)),
        ("count_encoders", ctypes.c_int), ("encoders", ctypes.POINTER(ctypes.c_uint32))
    ]

libdrm.drmModeGetConnector.restype = ctypes.POINTER(drmModeConnector)
libdrm.drmModeSetCrtc.argtypes = [
    ctypes.c_int, ctypes.c_uint32, ctypes.c_uint32, ctypes.c_uint32, ctypes.c_uint32,
    ctypes.POINTER(ctypes.c_uint32), ctypes.c_int, ctypes.POINTER(drmModeModeInfo)
]
libdrm.drmModeSetCrtc.restype = ctypes.c_int
libdrm.drmModeAddFB.argtypes = [
    ctypes.c_int, ctypes.c_uint32, ctypes.c_uint32, ctypes.c_uint8, ctypes.c_uint8,
    ctypes.c_uint32, ctypes.c_uint32, ctypes.POINTER(ctypes.c_uint32)
]
libdrm.drmModeAddFB.restype = ctypes.c_int

def main():
    raw_path = sys.argv[1] if len(sys.argv) > 1 else "/tmp/omarchy-cover-clean.raw"
    conn_num = int(sys.argv[2]) if len(sys.argv) > 2 else 38
    crtc_num = int(sys.argv[3]) if len(sys.argv) > 3 else 209

    fd = os.open("/dev/dri/card0", os.O_RDWR)
    conn = libdrm.drmModeGetConnector(fd, conn_num)
    if not conn or conn.contents.count_modes < 1:
        raise RuntimeError(f"Connector {conn_num} has no modes")
    w = conn.contents.modes[0].hdisplay
    h = conn.contents.modes[0].vdisplay

    # Create single XRGB8888 dumb buffer (DRM_IOCTL_MODE_CREATE_DUMB = 0xc02064b2)
    dumb = bytearray(struct.pack("<IIIIIIQ", h, w, 32, 0, 0, 0, 0))
    fcntl.ioctl(fd, 0xc02064b2, dumb, True)
    _, _, _, _, handle, pitch, size = struct.unpack("<IIIIIIQ", dumb)

    # Map dumb buffer (DRM_IOCTL_MODE_MAP_DUMB = 0xc01064b3)
    md = bytearray(struct.pack("<IIQ", handle, 0, 0))
    fcntl.ioctl(fd, 0xc01064b3, md, True)
    _, _, offset = struct.unpack("<IIQ", md)

    fb_id = ctypes.c_uint32(0)
    r = libdrm.drmModeAddFB(fd, w, h, 24, 32, pitch, handle, ctypes.byref(fb_id))
    if r != 0:
        raise RuntimeError(f"drmModeAddFB failed: {r}")

    raw = open(raw_path, "rb").read()
    mm = mmap.mmap(fd, size, flags=mmap.MAP_SHARED, prot=mmap.PROT_READ | mmap.PROT_WRITE, offset=offset)
    n = min(len(raw), len(mm))
    mm[0:n] = raw[0:n]

    conn_id = ctypes.c_uint32(conn_num)
    r = libdrm.drmModeSetCrtc(fd, crtc_num, fb_id.value, 0, 0, ctypes.byref(conn_id), 1, conn.contents.modes)
    print(f"cover_show: {w}x{h} pitch={pitch} fb={fb_id.value} SetCrtc={r}", flush=True)
    if r != 0:
        sys.exit(1)

    # Stay alive holding framebuffer open until SIGTERM
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    if "--daemon" in sys.argv:
        if os.fork() > 0:
            os._exit(0)
        os.setsid()
        devnull = os.open("/dev/null", os.O_RDWR)
        for s in (0, 1, 2):
            os.dup2(devnull, s)
        os.close(devnull)
    while True:
        time.sleep(60)

if __name__ == "__main__":
    main()
