#!/usr/bin/env python3
"""mkimage.py - Build an application image (32-byte header + payload).

Usage:
  mkimage.py OUT BASE                      # built-in test payload (valid vector + 'b .')
  mkimage.py OUT BASE PAYLOAD [ENTRY_OFF]  # payload file, entry = BASE+32+ENTRY_OFF (Thumb)
"""
import struct
import sys
import zlib

HDR_SIZE = 32
MAGIC = 0x31474D49  # 'IMG1'
HDR_VER = 1
APP_STACK_TOP = 0x20020000


def crc32(data: bytes) -> int:
    return zlib.crc32(data) & 0xFFFFFFFF


def main(argv) -> int:
    if len(argv) < 3:
        print(__doc__)
        return 2

    out = argv[1]
    base = int(argv[2], 0)

    if len(argv) >= 4:
        with open(argv[3], "rb") as f:
            payload = f.read()
        entry_off = int(argv[4], 0) if len(argv) >= 5 else 0
    else:
        entry_off = 8
        payload = struct.pack("<2I", APP_STACK_TOP, (base + HDR_SIZE + 8) | 1)
        payload += b"\xFE\xE7\xFE\xE7"  # Thumb 'b .' x2

    entry = (base + HDR_SIZE + entry_off) | 1
    head = struct.pack("<7I", MAGIC, HDR_VER, len(payload), crc32(payload), entry, 1, 0)
    head += struct.pack("<I", crc32(head))
    assert len(head) == HDR_SIZE

    with open(out, "wb") as f:
        f.write(head + payload)

    print("mkimage: %s (%d bytes, payload crc 0x%08X, entry 0x%08X)"
          % (out, HDR_SIZE + len(payload), crc32(payload), entry))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
