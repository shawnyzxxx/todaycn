# -*- coding: utf-8 -*-
"""
Today 私人版 · 产品图标生成脚本 (R11 UI设计师)
设计：紫色渐变圆角底 + 拟人日历卡（豆豆眼/腮红/微笑）+ 薄荷绿对勾
风格：萌系（圆润、拟人、柔和）
输出：today.ico（16/24/32/48/64/128/256 共 7 档）+ preview_256.png
"""
import io, os, struct
from PIL import Image, ImageDraw

# ---------- 配色（对齐参考图：深色 UI + 薰衣草紫强调 #C0A0E0，柔化处理） ----------
C_BG_TOP   = (197, 180, 242)   # 顶部浅薰衣草紫
C_BG_MID   = (165, 138, 230)   # 中部紫
C_BG_BOT   = (126, 95, 222)    # 底部紫罗兰
C_CARD     = (255, 252, 243)   # 奶油白卡片
C_BIND     = (108, 78, 208)    # 装订条紫
C_EYE      = (74, 59, 102)     # 深紫灰眼睛/嘴
C_BLUSH    = (255, 159, 178)   # 蜜桃粉腮红
C_CHECK    = (91, 201, 143)    # 薄荷绿对勾徽章

def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))

def rounded_gradient(size, radius, top, mid, bot):
    """纵向三层渐变 + 圆角裁剪"""
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    h1 = int(size * 0.55)
    for y in range(size):
        if y < h1:
            c = lerp(top, mid, y / h1)
        else:
            t = (y - h1) / max(1, size - h1)
            c = lerp(mid, bot, t)
        d.line([(0, y), (size, y)], fill=c + (255,))
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, size - 1, size - 1], radius=radius, fill=255)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(img, (0, 0), mask)
    return out

def draw_icon(size):
    """按比例矢量绘制单个尺寸（S = 字形网格边长）；tiny<48px 启用简化保持可读"""
    S = size
    tiny = S < 48
    img = rounded_gradient(S, S * 0.225, C_BG_TOP, C_BG_MID, C_BG_BOT)
    d = ImageDraw.Draw(img)

    # 左上柔光（玻璃感）—— 同样裁切到圆角内，避免四角残留
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse(
        [-S * 0.30, -S * 0.30, S * 0.45, S * 0.45], fill=(255, 255, 255, 42))
    gm = Image.new("L", (S, S), 0)
    ImageDraw.Draw(gm).rounded_rectangle([0, 0, S - 1, S - 1], radius=S * 0.225, fill=255)
    glow2 = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    glow2.paste(glow, (0, 0), gm)
    img.alpha_composite(glow2)

    # 卡片投影
    sh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle(
        [S*0.158, S*0.165, S*0.158 + S*0.60, S*0.165 + S*0.64], radius=S*0.08,
        fill=(70, 52, 130, 60))
    img.alpha_composite(sh)

    # 拟人日历卡片（奶油白圆角卡，居中偏上留出下巴）
    cx, top, w, h = S*0.50, S*0.155, S*0.60, S*0.64
    card = [cx - w/2, top, cx + w/2, top + h]
    d.rounded_rectangle(card, radius=S*0.08, fill=C_CARD)

    # 顶部装订条（紫色"头箍"）+ 两个装订孔
    bw, bh = w*0.94, S*0.105
    bx0 = cx - bw/2
    d.rounded_rectangle([bx0, top - S*0.012, bx0 + bw, top - S*0.012 + bh],
                        radius=S*0.045, fill=C_BIND)
    for k in (-1, 1):
        hx = cx + k * w * 0.26
        d.ellipse([hx - S*0.018, top + bh*0.16 - S*0.018,
                   hx + S*0.018, top + bh*0.16 + S*0.018],
                  fill=C_BG_BOT)

    # 脸部：豆豆眼 + 高光（tiny 档放大眼睛、简化高光保证 16px 可读）
    ey = top + h * 0.285
    er = S * (0.075 if tiny else 0.045)
    for k in (-1, 1):
        ex = cx + k * S * 0.105
        d.ellipse([ex - er, ey - er, ex + er, ey + er], fill=C_EYE)
        if not tiny:
            gx, gy = ex + er*0.32, ey - er*0.36
            gr = er * 0.30
            d.ellipse([gx - gr, gy - gr, gx + gr, gy + gr], fill=(255, 255, 255, 235))
            gx2, gy2 = ex - er*0.10, ey + er*0.22
            gr2 = er * 0.16
            d.ellipse([gx2 - gr2, gy2 - gr2, gx2 + gr2, gy2 + gr2], fill=(255, 255, 255, 120))

    # 腮红（tiny 档省略避免糊成一团）
    if not tiny:
        for k in (-1, 1):
            bx = cx + k * S * 0.175
            by = ey + S * 0.058
            bw2, bh2 = S * 0.085, S * 0.048
            d.ellipse([bx - bw2/2, by - bh2/2, bx + bw2/2, by + bh2/2], fill=C_BLUSH + (170,))

    # 微笑嘴（圆润短弧；tiny 档加粗保底）
    mw, my = S * 0.075, ey + S * 0.115
    d.arc([cx - mw, my - S*0.015, cx + mw, my + S*0.042], start=15, end=165,
          fill=C_EYE, width=max(2, int(S*(0.026 if tiny else 0.014))))

    # 对勾徽章（绿圆 + 白色对勾，挂在卡片下方 → "今日已打卡"）
    br = S * (0.095 if tiny else 0.088)
    bcx, bcy = cx, top + h * 0.615
    d.ellipse([bcx - br, bcy - br, bcx + br, bcy + br], fill=C_CHECK)
    d.ellipse([bcx - br, bcy - br, bcx + br, bcy + br], outline=(255, 255, 255, 200),
              width=max(1, int(S*0.012)))
    lw = max(3, int(S * (0.048 if tiny else 0.036)))
    p1 = (bcx - br*0.42, bcy + br*0.02)
    p2 = (bcx - br*0.10, bcy + br*0.30)
    p3 = (bcx + br*0.50, bcy - br*0.32)
    d.line([p1, p2], fill=(255, 255, 255, 255), width=lw, joint="curve")
    d.line([p2, p3], fill=(255, 255, 255, 255), width=lw, joint="curve")
    # 对勾圆头
    d.ellipse([p1[0]-lw/2, p1[1]-lw/2, p1[0]+lw/2, p1[1]+lw/2], fill=(255,255,255,255))
    d.ellipse([p3[0]-lw/2, p3[1]-lw/2, p3[0]+lw/2, p3[1]+lw/2], fill=(255,255,255,255))
    return img

def supersample(size, ss=4):
    """超采样绘制 → 平滑缩小，保证边缘抗锯齿"""
    big = draw_icon(size * ss)
    return big.resize((size, size), Image.LANCZOS)

def make_dib(im):
    """RGBA → 32bpp BGRA DIB（自底向上 + AND mask），标准 ICO 图像块"""
    w, h = im.size
    px = im.convert("RGBA").transpose(Image.FLIP_TOP_BOTTOM)
    raw = px.tobytes()
    data = bytearray(w * h * 4)
    for i in range(w * h):
        data[i*4]   = raw[i*4+2]   # B
        data[i*4+1] = raw[i*4+1]   # G
        data[i*4+2] = raw[i*4]     # R
        data[i*4+3] = raw[i*4+3]   # A
    header = struct.pack("<IiiHHIIiiII", 40, w, h*2, 1, 32, 0,
                         w*h*4, 0, 0, 0, 0)
    mask_row = ((w + 31) // 32) * 4
    mask = b"\x00" * (mask_row * h)
    return header + bytes(data) + mask

def build_ico(sizes):
    """打包多尺寸 ICO（16→255 用实际尺寸，256 用 0 表示）"""
    imgs = [supersample(s) for s in sizes]
    count = len(sizes)
    blob = b""
    entries = b""
    offset = 6 + 16 * count
    for im in imgs:
        dib = make_dib(im)
        w, h = im.size
        entries += struct.pack("<BBBBHHII",
                               0 if w >= 256 else w,
                               0 if h >= 256 else h,
                               0, 0, 1, 32, len(dib), offset)
        offset += len(dib)
        blob += dib
    return struct.pack("<HHH", 0, 1, count) + entries + blob

def main():
    out_dir = r"C:\Users\28446\Documents\Craft Anything\todaycn\app\assets"
    os.makedirs(out_dir, exist_ok=True)
    ico_path = os.path.join(out_dir, "today.ico")
    png_path = r"C:\Users\28446\AppData\Local\Temp\today_ref\preview_256.png"

    sizes = [16, 24, 32, 48, 64, 128, 256]
    data = build_ico(sizes)
    with open(ico_path, "wb") as f:
        f.write(data)
    supersample(256).save(png_path)
    print("ICO bytes:", len(data))
    print("Saved:", ico_path)
    print("Preview:", png_path)

if __name__ == "__main__":
    main()