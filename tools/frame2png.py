#!/usr/bin/env python3
"""frame2png.py frame.hex out.png -- turn a tb_frames dump (12-bit RGB per line) into a PNG."""
import sys, zlib, struct
vals = [int(l, 16) for l in open(sys.argv[1]) if l.strip()]   # sampled after the output register: already aligned
W, H = 640, 480
vals = (vals + [0] * (W * H))[:W * H]
raw = b''
for y in range(H):
    row = bytearray([0])
    for v in vals[y * W:(y + 1) * W]:
        row += bytes((((v >> 8) & 15) * 17, ((v >> 4) & 15) * 17, (v & 15) * 17))
    raw += bytes(row)
def chunk(t, d):
    return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', W, H, 8, 2, 0, 0, 0)) + \
      chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b'')
open(sys.argv[2], 'wb').write(png)
print('wrote', sys.argv[2])
