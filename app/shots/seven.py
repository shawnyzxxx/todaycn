import sys, zlib, struct

PATH = sys.argv[1] if len(sys.argv) > 1 else r"C:\Users\28446\round-8-p1.png"
OUT  = r"C:\Users\28446\Documents\Craft Anything\todaycn\app\shots\seven.txt"

POINTS = [
    (605,  40, (0xaf, 0xce, 0xec), "mid-top"),
    (605, 190, (0xbf, 0xd7, 0xee), "mid-upper"),
    (605, 400, (0xdb, 0xe4, 0xf2), "mid-middle"),
    (605, 700, (0xf8, 0xe1, 0xca), "mid-bottom"),
    (900,  40, (0xa8, 0xc9, 0xe8), "right-top"),
    (400,  70, (0xde, 0xe7, 0xee), "left-panel-top"),
    (200,  10, (0xdd, 0xe7, 0xee), "window-top-edge"),
]

def main():
    data = open(PATH, "rb").read()
    lines = []
    lines.append("file=%s" % PATH)
    lines.append("bytes=%d" % len(data))
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        lines.append("BAD SIGNATURE")
        write(lines); return
    pos = 8
    w = h = bd = ct = 0
    idat = []
    while pos + 8 <= len(data):
        ln = struct.unpack(">I", data[pos:pos+4])[0]
        typ = data[pos+4:pos+8]
        body = data[pos+8:pos+8+ln]
        if typ == b"IHDR":
            w, h, bd, ct = struct.unpack(">IIBB", body[:10])
        elif typ == b"IDAT":
            idat.append(body)
        pos += 12 + ln
        if typ == b"IEND":
            break
    lines.append("W=%d H=%d bitdepth=%d colortype=%d" % (w, h, bd, ct))

    raw = zlib.decompress(b"".join(idat))
    channels = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}.get(ct, 4)
    bpp = channels * (bd // 8)
    stride = w * bpp
    lines.append("channels=%d bpp=%d rows=%d raw=%d" % (channels, bpp, h, len(raw)))

    out = bytearray(h * stride)
    prev = bytearray(stride)
    p = 0
    for y in range(h):
        ft = raw[p]; p += 1
        cur = bytearray(raw[p:p+stride]); p += stride
        if ft == 0:
            pass
        elif ft == 1:
            for i in range(bpp, stride):
                cur[i] = (cur[i] + cur[i-bpp]) & 0xFF
        elif ft == 2:
            for i in range(stride):
                cur[i] = (cur[i] + prev[i]) & 0xFF
        elif ft == 3:
            for i in range(stride):
                a = cur[i-bpp] if i >= bpp else 0
                cur[i] = (cur[i] + ((a + prev[i]) >> 1)) & 0xFF
        elif ft == 4:
            for i in range(stride):
                a = cur[i-bpp] if i >= bpp else 0
                b = prev[i]
                c = prev[i-bpp] if i >= bpp else 0
                pp = a + b - c
                pa = abs(pp - a); pb = abs(pp - b); pc = abs(pp - c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                cur[i] = (cur[i] + pr) & 0xFF
        out[y*stride:(y+1)*stride] = cur
        prev = cur

    def px(x, y):
        o = y * stride + x * bpp
        return out[o], out[o+1], out[o+2]

    hits = 0
    lines.append("")
    lines.append("idx  x    y    expect    actual    diff   ok  note")
    for i, (x, y, e, note) in enumerate(POINTS, 1):
        if x >= w or y >= h:
            lines.append("%d  %4d %4d  OOB" % (i, x, y))
            continue
        a = px(x, y)
        d = abs(a[0]-e[0]) + abs(a[1]-e[1]) + abs(a[2]-e[2])
        ok = d <= 30
        if ok:
            hits += 1
        lines.append("%d  %4d %4d  #%02x%02x%02x    #%02x%02x%02x    %3d   %s  %s"
                     % (i, x, y, e[0], e[1], e[2], a[0], a[1], a[2], d, "Y" if ok else "n", note))
    lines.append("")
    lines.append("HITS=%d/7" % hits)
    write(lines)

def write(lines):
    txt = "\r\n".join(lines) + "\r\n"
    open(OUT, "w", encoding="utf-8", newline="").write(txt)
    sys.stdout.write(txt)

main()
