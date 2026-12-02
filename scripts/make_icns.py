import os
import struct
import sys

# Apple ICNS PNG-based icon type codes:
# ic11: 32x32 (16x16@2x)
# ic12: 64x64 (32x32@2x)
# ic07: 128x128
# ic13: 256x256 (128x128@2x)
# ic08: 256x256
# ic14: 512x512 (256x256@2x)
# ic09: 512x512
# ic10: 1024x1024 (512x512@2x)
ICON_MAP = [
    (b"ic11", "icon_16x16@2x.png"),
    (b"ic12", "icon_32x32@2x.png"),
    (b"ic07", "icon_128x128.png"),
    (b"ic13", "icon_128x128@2x.png"),
    (b"ic08", "icon_256x256.png"),
    (b"ic14", "icon_256x256@2x.png"),
    (b"ic09", "icon_512x512.png"),
    (b"ic10", "icon_512x512@2x.png"),
]


def main():
    iconset_dir = sys.argv[1]
    out_icns = sys.argv[2]
    chunks = bytearray()

    for code, filename in ICON_MAP:
        path = os.path.join(iconset_dir, filename)
        if not os.path.exists(path):
            continue
        with open(path, "rb") as f:
            data = f.read()
        chunks.extend(code)
        chunks.extend(struct.pack(">I", 8 + len(data)))
        chunks.extend(data)

    total_len = 8 + len(chunks)
    with open(out_icns, "wb") as f:
        f.write(b"icns")
        f.write(struct.pack(">I", total_len))
        f.write(chunks)


if __name__ == "__main__":
    main()
