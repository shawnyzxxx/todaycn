import sys, zlib, struct

p = sys.argv[1]
d = open(p, 'rb').read()
i = 8
ihdr = None
idat = b''
while i < len(d):
    ln = struct.unpack('>I', d[i:i+4])[0]
    typ = d[i+4:i+8]
    body = d[i+8:i+8+ln]
    if typ == b'IHDR':
        ihdr = body
    elif typ == b'IDAT':
        idat += body
    i += 12 + ln
W, H, bd, ct = struct.unpack('>IIBB', ihdr[:10])
ch = {0:1, 2:3, 3:1, 4:2, 6:4}[ct]
bpp = ch
raw = zlib.decompress(idat)
stride = W * bpp
rows = []
prev = bytearray(stride)
pos = 0
for y in range(H):
    f = raw[pos]; pos += 1
    line = bytearray(raw[pos:pos+stride]); pos += stride
    if f == 1:
        for x in range(bpp, stride):
            line[x] = (line[x] + line[x-bpp]) & 255
    elif f == 2:
        for x in range(stride):
            line[x] = (line[x] + prev[x]) & 255
    elif f == 3:
        for x in range(stride):
            a = line[x-bpp] if x >= bpp else 0
            line[x] = (line[x] + ((a + prev[x]) >> 1)) & 255
    elif f == 4:
        for x in range(stride):
            a = line[x-bpp] if x >= bpp else 0
            b = prev[x]
            c = prev[x-bpp] if x >= bpp else 0
            pp = a + b - c
            pa = abs(pp-a); pb = abs(pp-b); pc = abs(pp-c)
            pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
            line[x] = (line[x] + pr) & 255
    rows.append(bytes(line))
    prev = line

def px(x, y):
    o = x * bpp
    r = rows[y]
    return (r[o], r[o+1], r[o+2])

print('W=%d H=%d ct=%d' % (W, H, ct))
print('--- column x=200, rows 0..520, row mean over x=100..300 ---')
print('y    meanRGB        jump  hex@x200')
last = None
first_jump = -1
for y in range(0, min(521, H)):
    s = [0, 0, 0]
    n = 0
    for x in range(100, 301, 4):
        c = px(x, y)
        s[0] += c[0]; s[1] += c[1]; s[2] += c[2]
        n += 1
    m = (s[0]//n, s[1]//n, s[2]//n)
    j = 0
    if last is not None:
        j = abs(m[0]-last[0]) + abs(m[1]-last[1]) + abs(m[2]-last[2])
    if j >= 12 and first_jump < 0 and y > 2:
        first_jump = y
    c200 = px(200, y)
    print('%3d  (%3d,%3d,%3d)  %4d  #%02x%02x%02x' % (y, m[0], m[1], m[2], j, c200[0], c200[1], c200[2]))
    last = m
print('FIRST_JUMP_ROW=%d' % first_jump)
