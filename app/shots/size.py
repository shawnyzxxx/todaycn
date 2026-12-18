import struct, sys, os

p = sys.argv[1] if len(sys.argv) > 1 else r"C:\Users\28446\round-8-p1.png"
out = []
if not os.path.exists(p):
    out.append("MISSING " + p)
else:
    with open(p, "rb") as f:
        head = f.read(33)
    out.append("bytes=%d" % os.path.getsize(p))
    out.append("sig=%s" % head[:8].hex())
    if head[:8] == b"\x89PNG\r\n\x1a\n" and head[12:16] == b"IHDR":
        w, h = struct.unpack(">II", head[16:24])
        out.append("W=%d H=%d" % (w, h))
    else:
        out.append("NOT_PNG")

txt = "\n".join(out) + "\n"
with open(r"C:\Users\28446\Documents\Craft Anything\todaycn\app\shots\size.txt", "w", encoding="utf-8") as f:
    f.write(txt)
print(txt)
