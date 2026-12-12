from PIL import Image, ImageDraw, ImageFilter, ImageFont
import math, os

W, H = 1240, 980
BG = (7, 7, 11)
INK = (13, 13, 20)
LIME = (200, 245, 106)
VIOLET = (139, 108, 255)
MUTED = (164, 157, 179)
WHITE = (245, 242, 250)
DIM = (120, 113, 135)

FONT_B = "/usr/share/fonts/noto/NotoSansCJK-Bold.ttc"
FONT_R = "/usr/share/fonts/noto/NotoSansCJK-Regular.ttc"

def font(size, bold=False):
    return ImageFont.truetype(FONT_B if bold else FONT_R, size, index=0)

def rounded(size, radius, fill, outline=None, width=1):
    im = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 0, size[0] - 1, size[1] - 1], radius=radius,
                        fill=fill, outline=outline, width=width)
    return im

def paste_center(base, im, box):
    x, y, w, h = box
    base.alpha_composite(im, (x + (w - im.width) // 2, y + (h - im.height) // 2))

def measure(s, f):
    return sum(f.getlength(ch) for ch in s)

def text(d, xy, s, size=14, fill=WHITE, bold=False, anchor="la"):
    # Pillow + Noto CJK can hard-crash on longer strings in this sandbox;
    # draw one glyph at a time and handle the few anchors used by the mockup.
    f = font(size, bold)
    width = measure(s, f)
    ascent, descent = f.getmetrics()
    x, y = xy
    if anchor == "mm":
        x -= width / 2; y -= (ascent + descent) / 2
    elif anchor == "lm":
        y -= (ascent + descent) / 2
    elif anchor == "ra":
        x -= width
    elif anchor == "rm":
        x -= width; y -= (ascent + descent) / 2
    for ch in s:
        d.text((x, y), ch, font=f, fill=fill)
        x += f.getlength(ch)

def glow(base, cx, cy, rx, ry, color, alpha=80):
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=color + (alpha,))
    layer = layer.filter(ImageFilter.GaussianBlur(70))
    base.alpha_composite(layer)

def widget_base(w, h, radius=24):
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 0, w - 1, h - 1], radius=radius, fill=INK + (255,),
                        outline=(255, 255, 255, 30), width=1)
    # warm violet wash from top-left
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ld = ImageDraw.Draw(layer)
    ld.ellipse([-w * .25, -h * .35, w * .75, h * .65], fill=VIOLET + (78,))
    ld.ellipse([w * .55, -h * .4, w * 1.25, h * .45], fill=LIME + (28,))
    layer = layer.filter(ImageFilter.GaussianBlur(38))
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, w - 1, h - 1], radius=radius, fill=255)
    im.paste(layer, (0, 0), mask)
    # top accent line
    line = Image.new("RGBA", (w, 2), (0, 0, 0, 0))
    ld = ImageDraw.Draw(line)
    for x in range(w):
        t = x / max(1, w - 1)
        c = (int(VIOLET[0] + (LIME[0] - VIOLET[0]) * t),
             int(VIOLET[1] + (LIME[1] - VIOLET[1]) * t),
             int(VIOLET[2] + (LIME[2] - VIOLET[2]) * t), 190)
        ld.line([(x, 0), (x, 1)], fill=c)
    im.alpha_composite(line, (0, 0))
    return im

def draw_lock(d, cx, cy, s=18, open_=False):
    w = s * .72; h = s * .62
    d.rounded_rectangle([cx - w / 2, cy - h / 2 + 3, cx + w / 2, cy + h / 2 + 3],
                        radius=3, outline=LIME, width=2)
    if open_:
        d.arc([cx - w * .36, cy - h * .78, cx + w * .36, cy + h * .05], 180, 300, fill=LIME, width=2)
    else:
        d.arc([cx - w * .36, cy - h * .82, cx + w * .36, cy + h * .02], 180, 360, fill=LIME, width=2)
    d.ellipse([cx - 1.3, cy + 1, cx + 1.3, cy + 3.6], fill=LIME)

def draw_snow(d, cx, cy, s=18):
    r = s * .45
    for a in (90, 30, 150):
        rad = math.radians(a)
        x1, y1 = cx - math.cos(rad) * r, cy - math.sin(rad) * r
        x2, y2 = cx + math.cos(rad) * r, cy + math.sin(rad) * r
        d.line([x1, y1, x2, y2], fill=LIME, width=2)
        for t in (-.55, .55):
            bx, by = cx + math.cos(rad) * r * t, cy + math.sin(rad) * r * t
            for da in (-35, 35):
                rr = math.radians(a + da)
                d.line([bx, by, bx + math.cos(rr) * r * .24, by + math.sin(rr) * r * .24], fill=LIME, width=2)

def draw_power(d, cx, cy, s=18):
    r = s * .42
    d.arc([cx - r, cy - r + 2, cx + r, cy + r + 2], 305, 235, fill=LIME, width=2)
    d.line([cx, cy - r - 1, cx, cy + 1], fill=LIME, width=2)

def draw_bag(d, cx, cy, s=18):
    d.rounded_rectangle([cx - s * .38, cy - s * .22, cx + s * .38, cy + s * .45],
                        radius=3, outline=LIME, width=2)
    d.arc([cx - s * .22, cy - s * .55, cx + s * .22, cy - s * .05], 180, 360, fill=LIME, width=2)
    d.line([cx - s * .38, cy - s * .1, cx + s * .38, cy - s * .1], fill=LIME, width=2)

def draw_locate(d, cx, cy, s=18):
    r = s * .3
    d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=LIME, width=2)
    d.ellipse([cx - 1.2, cy - 1.2, cx + 1.2, cy + 1.2], fill=LIME)
    for dx, dy in ((0, -1), (0, 1), (-1, 0), (1, 0)):
        d.line([cx + dx * r * .95, cy + dy * r * .95, cx + dx * r * 1.45, cy + dy * r * 1.45], fill=LIME, width=2)

def draw_bulb(d, cx, cy, s=18):
    r = s * .3
    d.ellipse([cx - r, cy - r - 1, cx + r, cy + r - 1], outline=LIME, width=2)
    d.line([cx - r * .6, cy + r * .9, cx + r * .6, cy + r * .9], fill=LIME, width=2)
    d.line([cx - r * .35, cy + r * 1.35, cx + r * .35, cy + r * 1.35], fill=LIME, width=2)

def draw_horn(d, cx, cy, s=18):
    d.polygon([cx - s * .45, cy - s * .12, cx - s * .2, cy - s * .12, cx + s * .15, cy - s * .4,
               cx + s * .15, cy + s * .4, cx - s * .2, cy + s * .12, cx - s * .45, cy + s * .12],
              outline=LIME, width=2)
    d.arc([cx + s * .05, cy - s * .3, cx + s * .45, cy + s * .3], 300, 60, fill=LIME, width=2)
    d.arc([cx + s * .15, cy - s * .45, cx + s * .6, cy + s * .45], 300, 60, fill=LIME, width=2)

ICONS = {"lock": draw_lock, "unlock": lambda d, x, y, s=18: draw_lock(d, x, y, s, True),
         "snow": draw_snow, "power": draw_power, "bag": draw_bag,
         "locate": draw_locate, "bulb": draw_bulb, "horn": draw_horn}

def tile(d, box, icon, label, vertical=False, size=44):
    x, y, w, h = box
    d.rounded_rectangle([x, y, x + w, y + h], radius=12, fill=(255, 255, 255, 20),
                        outline=(255, 255, 255, 18), width=1)
    if vertical:
        ICONS[icon](d, x + w / 2, y + h * .36, 19)
        text(d, (x + w / 2, y + h - 15), label, 9, WHITE, True, "mm")
    else:
        ICONS[icon](d, x + 13, y + h / 2, 16)
        text(d, (x + 25, y + h / 2 + 0.5), label, 9, WHITE, True, "lm")

def widget_header(d, x, y, w, title="快捷控车", sub=None, small=False):
    text(d, (x, y), "CARDECK", 8, LIME, True)
    text(d, (x, y + 12), title, 16 if not small else 14, WHITE, True)
    if sub:
        text(d, (x, y + 33), sub, 8, MUTED)
    # car badge
    cx, cy, r = x + w - 13, y + 12, 13
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(200, 245, 106, 25))
    # simple car glyph
    d.line([cx - 7, cy + 1, cx + 7, cy + 1], fill=LIME, width=2)
    d.line([cx - 5, cy - 3, cx + 5, cy - 3], fill=LIME, width=2)
    d.line([cx - 7, cy + 1, cx - 5, cy - 3], fill=LIME, width=2)
    d.line([cx + 7, cy + 1, cx + 5, cy - 3], fill=LIME, width=2)
    d.ellipse([cx - 5, cy + 2, cx - 3, cy + 4], fill=LIME)
    d.ellipse([cx + 3, cy + 2, cx + 5, cy + 4], fill=LIME)

img = Image.new("RGBA", (W, H), BG + (255,))
glow(img, 210, 80, 360, 280, VIOLET, 100)
glow(img, 1110, 140, 360, 300, (25, 110, 82), 85)
glow(img, 620, 860, 400, 220, LIME, 24)

# fine grid
grid = Image.new("RGBA", (W, H), (0, 0, 0, 0))
gd = ImageDraw.Draw(grid)
for x in range(0, W, 42):
    gd.line([(x, 0), (x, H)], fill=(255, 255, 255, 8), width=1)
for y in range(0, H, 42):
    gd.line([(0, y), (W, y)], fill=(255, 255, 255, 8), width=1)
img.alpha_composite(grid)

d = ImageDraw.Draw(img)
text(d, (56, 38), "CARDECK  /  WIDGET & SIRI", 10, LIME, True)
text(d, (56, 64), "把车钥匙", 52, WHITE, True)
text(d, (56, 120), "放到桌面。", 52, LIME, True)
text(d, (58, 190), "电量、续航、油量直接放在桌面。组件按钮点按会拉起 CarDeck 执行；", 13, (182, 174, 194))
text(d, (58, 210), "Siri 只在角落留一句提示，不占组件版面。", 13, (182, 174, 194))
text(d, (1084, 54), "03", 24, WHITE, True, "ra")
text(d, (1180, 58), "sizes", 9, DIM, False, "ra")
text(d, (1084, 86), "08", 24, WHITE, True, "ra")
text(d, (1180, 90), "actions", 9, DIM, False, "ra")
text(d, (1084, 118), "iOS 16.1+", 9, DIM, False, "ra")

# home panel
hp = Image.new("RGBA", (1160, 470), (0, 0, 0, 0))
hd = ImageDraw.Draw(hp)
hd.rounded_rectangle([0, 0, 1159, 469], radius=36, fill=(13, 11, 22, 255),
                     outline=(255, 255, 255, 30), width=1)
layer = Image.new("RGBA", (1160, 470), (0, 0, 0, 0))
ld = ImageDraw.Draw(layer)
ld.ellipse([-120, -170, 600, 340], fill=VIOLET + (92,))
ld.ellipse([700, -160, 1280, 330], fill=(35, 120, 94, 95))
ld.ellipse([320, 300, 900, 700], fill=LIME + (16,))
layer = layer.filter(ImageFilter.GaussianBlur(80))
mask = Image.new("L", (1160, 470), 0)
ImageDraw.Draw(mask).rounded_rectangle([0, 0, 1159, 469], radius=36, fill=255)
hp.paste(layer, (0, 0), mask)
img.alpha_composite(hp, (40, 250))
d = ImageDraw.Draw(img)
text(d, (58, 268), "9:41", 11, (225, 220, 235), True)
text(d, (1140, 268), "5G   ▮▮▮", 9, (225, 220, 235), True, "ra")

# labels
for x, w, a, b in [(78, 170, "SMALL", "2 × 2"), (270, 360, "MEDIUM", "3 × 2"), (668, 360, "LARGE", "4 × 2 + SIRI")]:
    text(d, (x, 292), a, 9, (185, 178, 200), True)
    text(d, (x + w, 292), b, 9, (125, 118, 142), True, "ra")

# metric helpers
def small_metric(d, x, y, w, value, label):
    text(d, (x + w / 2, y), value, 13, WHITE, True, "ma")
    text(d, (x + w / 2, y + 16), label, 7, (150, 143, 166), False, "ma")

def metric_card(d, x, y, w, h, value, unit, label):
    d.rounded_rectangle([x, y, x + w, y + h], radius=10, fill=(255, 255, 255, 14),
                        outline=(255, 255, 255, 18), width=1)
    text(d, (x + w / 2, y + 6), value, 17, WHITE, True, "ma")
    if unit:
        text(d, (x + w / 2, y + 24), unit, 7, LIME, True, "ma")
    text(d, (x + w / 2, y + h - 12), label, 7, (150, 143, 166), False, "ma")

# small: 3 metrics + 4 actions
x, y, w, h = 78, 315, 170, 170
im = widget_base(w, h)
sd = ImageDraw.Draw(im)
widget_header(sd, 14, 12, w - 28, small=True)
small_metric(sd, 14, 50, 48, "33%", "电量")
small_metric(sd, 62, 50, 48, "447", "续航 km")
small_metric(sd, 110, 50, 46, "25.5", "油量 L")
for dx in (59, 107):
    sd.line([dx, 48, dx, 71], fill=(255, 255, 255, 24), width=1)
for i, (ic, label) in enumerate([("lock", "锁车"), ("unlock", "解锁"), ("snow", "开空调"), ("locate", "寻车")]):
    tx = 14 + (i % 2) * 73
    ty = 84 + (i // 2) * 37
    tile(sd, (tx, ty, 70, 33), ic, label, False, 33)
img.alpha_composite(im, (x, y))

# medium: 3 metrics + 6 actions + tiny Siri hint
x, y, w, h = 270, 315, 360, 170
im = widget_base(w, h)
md = ImageDraw.Draw(im)
widget_header(md, 14, 12, w - 28)
for i, (val, unit, label) in enumerate([("33", "%", "电量"), ("447", "km", "续航"), ("25.5", "L", "油量")]):
    metric_card(md, 14 + i * 111, 47, 107, 39, val, unit, label)
for i, (ic, label) in enumerate([("lock", "锁车"), ("unlock", "解锁"), ("snow", "开空调"),
                                 ("power", "关空调"), ("bag", "尾门"), ("locate", "寻车")]):
    tx = 14 + (i % 3) * 111
    ty = 94 + (i // 3) * 32
    tile(md, (tx, ty, 107, 27), ic, label, False, 27)
md.ellipse([14, 157, 18, 161], fill=LIME)
text(md, (23, 155), "Siri 已接入", 6.5, (143, 136, 157))
img.alpha_composite(im, (x, y))

# large: 4 metrics + 8 actions + Siri hint
x, y, w, h = 668, 315, 360, 376
im = widget_base(w, h)
lg = ImageDraw.Draw(im)
widget_header(lg, 16, 14, w - 32, sub="电量 · 续航 · 油量 · 里程")
for i, (val, unit, label) in enumerate([("33", "%", "电量"), ("447", "km", "续航"), ("25.5", "L", "油量"), ("2846", "km", "总里程")]):
    metric_card(lg, 16 + i * 82, 66, 77, 62, val, unit, label)
for i, (ic, label) in enumerate([("lock", "锁车"), ("unlock", "解锁"), ("snow", "开空调"), ("power", "关空调"),
                                 ("bag", "开尾门"), ("locate", "寻车"), ("bulb", "闪灯"), ("horn", "鸣笛")]):
    tx = 16 + (i % 4) * 82
    ty = 146 + (i // 4) * 57
    tile(lg, (tx, ty, 77, 52), ic, label, True, 52)
lg.line([16, 326, 344, 326], fill=(255, 255, 255, 22), width=1)
lg.ellipse([16, 344, 20, 348], fill=LIME)
text(lg, (25, 342), "Siri 已接入", 7.5, (170, 163, 188), True)
text(lg, (344, 342), "刚刚同步", 7, (116, 109, 132), False, "ra")
img.alpha_composite(im, (x, y))

# bottom panels
def panel_box(x, y, w, h):
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    pd = ImageDraw.Draw(layer)
    pd.rounded_rectangle([0, 0, w - 1, h - 1], radius=22, fill=(255, 255, 255, 9),
                         outline=(255, 255, 255, 24), width=1)
    img.alpha_composite(layer, (x, y))
    return ImageDraw.Draw(img)

pd = panel_box(40, 745, 700, 200)
text(pd, (60, 766), "SHORTCUTS / SIRI", 8, LIME, True)
text(pd, (60, 786), "不用找 App，说完就执行", 18, WHITE, True)
text(pd, (60, 812), "每个动作都会出现在「快捷指令」的 CarDeck 分类里，也可以直接对 Siri 说。", 10, (165, 157, 178))
text(pd, (60, 829), "执行时读取本机控车码，走和 App 内一样的下发链路。", 10, (165, 157, 178))
chips = ["锁车", "解锁", "开空调", "关空调", "开尾门", "寻车", "闪灯", "鸣笛"]
cx, cy = 60, 850
for i, c in enumerate(chips):
    tw = measure(c, font(9, True))
    cw = tw + 18
    if cx + cw > 710:
        cx = 60; cy += 27
    fill = LIME if i == 0 else (255, 255, 255, 14)
    fg = (13, 13, 20) if i == 0 else (205, 198, 218)
    pd.rounded_rectangle([cx, cy, cx + cw, cy + 21], radius=7, fill=fill)
    text(pd, (cx + 9, cy + 10.5), c, 9, fg, True, "lm")
    cx += cw + 6
# phrase
pd.rounded_rectangle([60, 890, 700, 928], radius=12, fill=(38, 52, 24, 255),
                     outline=(200, 245, 106, 150), width=1)
pd.ellipse([70, 900, 88, 918], fill=LIME)
text(pd, (79, 909), "◉", 10, (12, 12, 18), True, "mm")
text(pd, (97, 897), "“用 CarDeck 锁车”", 10, WHITE, True)
text(pd, (97, 911), "App Intents · 不打开 App · 需要先设控车码", 8, (160, 152, 175))

pd = panel_box(760, 745, 440, 200)
text(pd, (780, 766), "INTERACTION", 8, LIME, True)
text(pd, (780, 786), "两种点法，边界说清楚", 18, WHITE, True)
text(pd, (780, 813), "组件通过 App Group 读主 App 写下的车况快照；", 10, (165, 157, 178))
text(pd, (780, 830), "签名需要保留 App Groups，否则只显示占位。", 10, (165, 157, 178))
text(pd, (780, 847), "按钮仍点按拉起 App 执行，Siri 不打开界面。", 10, (165, 157, 178))
text(pd, (780, 878), "01", 9, LIME, True)
text(pd, (802, 875), "组件：点按 → 打开 CarDeck", 10, (200, 193, 213), True)
text(pd, (802, 891), "顶部 Toast 显示正在执行 / 成功。", 9, (146, 139, 162))
text(pd, (780, 915), "02", 9, LIME, True)
text(pd, (802, 912), "Siri：后台下发，语音回报结果。", 10, (200, 193, 213), True)

img.convert("RGB").save("/workspace/app/preview/widget-preview.png", quality=95)
print("saved", os.path.getsize("/workspace/app/preview/widget-preview.png"))
