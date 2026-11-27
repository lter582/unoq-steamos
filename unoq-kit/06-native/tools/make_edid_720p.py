#!/usr/bin/env python3
"""EDID 1.3 (128 bytes) with 1280x720@60 (CEA 720p, 74.25 MHz) as the preferred mode.

UNO Q: the monitor behind the USB-C dock returns no EDID, so the kernel only offers <=1024x768
fallback modes and gamescope (DRM backend) picks 640x480. Writing this blob to
/sys/kernel/debug/dri/*/DP-1/edid_override (root, runtime only) adds 1280x720 as preferred.
usage: make_edid_720p.py OUT.bin
"""
import sys


def edid_720p():
    e = bytearray(128)
    e[0:8] = b"\x00\xff\xff\xff\xff\xff\xff\x00"
    # manufacturer "UNQ" (5-bit letters), product 0x0720, serial 0, week 47 / year 2026
    m = ((ord("U") - 64) << 10) | ((ord("N") - 64) << 5) | (ord("Q") - 64)
    e[8], e[9] = m >> 8, m & 0xFF
    e[10:12] = (0x0720).to_bytes(2, "little")
    e[12:16] = (0).to_bytes(4, "little")
    e[16], e[17] = 47, 2026 - 1990
    e[18], e[19] = 1, 3                       # EDID 1.3
    e[20] = 0x80                              # digital input
    e[21], e[22] = 71, 40                     # 71 x 40 cm
    e[23] = 120                               # gamma 2.2
    e[24] = 0x0E                              # RGB colour, sRGB default, preferred timing = first DTD
    e[25:35] = bytes([0xEE, 0x91, 0xA3, 0x54, 0x4C, 0x99, 0x26, 0x0F, 0x50, 0x54])  # sRGB-ish chromaticity
    e[35], e[36], e[37] = 0x21, 0x08, 0x00    # established: 640x480@60, 800x600@60, 1024x768@60
    e[38:54] = b"\x01\x01" * 8                # no standard timings
    # DTD 1: CEA-861 1280x720@60 (same timing Xorg used on this monitor: 74.25 1280 1390 1430 1650 720 725 730 750)
    e[54:72] = bytes([0x01, 0x1D, 0x00, 0x72, 0x51, 0xD0, 0x1E, 0x20,
                      0x6E, 0x28, 0x55, 0x00, 0xC4, 0x8E, 0x21, 0x00, 0x00, 0x1E])
    # range limits: 50-75 Hz V, 30-80 kHz H, 170 MHz max
    e[72:90] = bytes([0, 0, 0, 0xFD, 0, 50, 75, 30, 80, 17, 0, 0x0A]) + b"\x20" * 6
    # monitor name
    e[90:108] = bytes([0, 0, 0, 0xFC, 0]) + b"UNOQ 720p\n".ljust(13, b"\x20")
    # dummy descriptor
    e[108:126] = bytes([0, 0, 0, 0x10, 0]) + b"\x00" * 13
    e[126] = 0                                # no extensions
    e[127] = (-sum(e[:127])) & 0xFF
    return bytes(e)


def check(e):
    assert len(e) == 128 and e[:8] == b"\x00\xff\xff\xff\xff\xff\xff\x00" and sum(e) % 256 == 0
    d = e[54:72]
    clk = int.from_bytes(d[0:2], "little") * 10_000
    ha = d[2] | ((d[4] & 0xF0) << 4); hb = d[3] | ((d[4] & 0x0F) << 8)
    va = d[5] | ((d[7] & 0xF0) << 4); vb = d[6] | ((d[7] & 0x0F) << 8)
    hso = d[8] | ((d[11] & 0xC0) << 2); hsw = d[9] | ((d[11] & 0x30) << 4)
    vso = (d[10] >> 4) | ((d[11] & 0x0C) << 2); vsw = (d[10] & 0x0F) | ((d[11] & 0x03) << 4)
    refresh = clk / ((ha + hb) * (va + vb))
    return (f"{ha}x{va} @{refresh:.2f}Hz clk {clk/1e6:.2f}MHz "
            f"h {ha} {ha+hso} {ha+hso+hsw} {ha+hb} v {va} {va+vso} {va+vso+vsw} {va+vb}")


if __name__ == "__main__":
    blob = edid_720p()
    print("preferred:", check(blob))
    if len(sys.argv) > 1:
        open(sys.argv[1], "wb").write(blob)
        print("written", sys.argv[1])
