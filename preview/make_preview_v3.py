from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageChops
import math, os

W, H = 1240, 980
BG = (8, 8, 11)
CREAM = (243, 240, 231)
CREAM2 = (234, 230, 218)
INK = (23, 22, 27)
PERS = (88, 107, 58)
PINE = (44, 122, 91)
CORAL = (255, 122, 89)
SKY = (143, 216, 255)
LIME = (216, 255, 79)
MUTED = (111, 106, 96)
DIM = (140, 134, 123)

FB = "/usr/share/fonts/noto/NotoSansCJK-Bold.ttc"
FR = "/usr/share/fonts/noto/NotoSansCJK-Regular.ttc"
FS = "/usr/share/fonts/noto/NotoSerifCJK-Bold.ttc"

def font(size, bold=False, serif=False):
    if serif:
        return ImageFont.truetype(FS, size, index=0)
    return ImageFont.truetype(FB if bold else FR, size, index=0)

def measure(s, f):
    return sum(f.getlength(ch) for ch in s)

def text(d, xy, s, size=14, fill=INK, bold=False, anchor="la", serif=False):
    # Noto CJK + Pillow can hard-crash on longer strings in this sandbox.
    f = font(size, bold, serif)
    width = measure(s, f)
    ascent, descent = f.getmetrics()
    x, y = xy
    if anchor == "mm":
        x -= width / 2; y -= (ascent + descent) / 2
    elif anchor == "ma":
        x -= width / 2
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
    layer = layer.filter(ImageFilter.GaussianBlur(80))
    base.alpha_composite(layer)

def widget_base(w, h, radius=24):
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 0, w - 1, h - 1], radius=radius, fill=CREAM + (255,),
                        outline=(255, 255, 255, 55), width=1)
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ld = ImageDraw.Draw(layer)
    ld.ellipse([-w * .25, -h * .4, w * .8, h * .6], fill=(216, 255, 79, 30))
    ld.ellipse([w * .55, h * .45, w * 1.3, h * 1.3], fill=(88, 107, 58, 22))
    layer = layer.filter(ImageFilter.GaussianBlur(42))
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, w - 1, h - 1], radius=radius, fill=255)
    layer.putalpha(ImageChops.multiply(layer.getchannel("A"), mask))
    im.alpha_composite(layer)
    # small grain
    g = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    gd = ImageDraw.Draw(g)
    for yy in range(0, h, 7):
        for xx in range(0, w, 7):
            if (xx + yy) % 3 == 0:
                gd.point((xx, yy), fill=(23, 32, 26, 16))
    im.alpha_composite(g)
    return im

def draw_lock(d, cx, cy, s=18, open_=False):
    w = s * .7; h = s * .6
    d.rounded_rectangle([cx - w / 2, cy - h / 2 + 3, cx + w / 2, cy + h / 2 + 3],
                        radius=2.5, outline=PERS, width=2)
    if open_:
        d.arc([cx - w * .36, cy - h * .8, cx + w * .36, cy + h * .05], 180, 300, fill=PERS, width=2)
    else:
        d.arc([cx - w * .36, cy - h * .82, cx + w * .36, cy + h * .02], 180, 360, fill=PERS, width=2)
    d.ellipse([cx - 1.2, cy + 1, cx + 1.2, cy + 3.4], fill=PERS)

def draw_snow(d, cx, cy, s=18):
    r = s * .43
    for a in (90, 30, 150):
        rad = math.radians(a)
        x1, y1 = cx - math.cos(rad) * r, cy - math.sin(rad) * r
        x2, y2 = cx + math.cos(rad) * r, cy + math.sin(rad) * r
        d.line([x1, y1, x2, y2], fill=PERS, width=2)
        for t in (-.55, .55):
            bx, by = cx + math.cos(rad) * r * t, cy + math.sin(rad) * r * t
            for da in (-35, 35):
                rr = math.radians(a + da)
                d.line([bx, by, bx + math.cos(rr) * r * .22, by + math.sin(rr) * r * .22], fill=PERS, width=2)

def draw_power(d, cx, cy, s=18):
    r = s * .4
    d.arc([cx - r, cy - r + 2, cx + r, cy + r + 2], 305, 235, fill=PERS, width=2)
    d.line([cx, cy - r - 1, cx, cy + 1], fill=PERS, width=2)

def draw_locate(d, cx, cy, s=18):
    r = s * .28
    d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=PERS, width=2)
    d.ellipse([cx - 1.1, cy - 1.1, cx + 1.1, cy + 1.1], fill=PERS)
    for dx, dy in ((0, -1), (0, 1), (-1, 0), (1, 0)):
        d.line([cx + dx * r * .95, cy + dy * r * .95, cx + dx * r * 1.45, cy + dy * r * 1.45], fill=PERS, width=2)

def draw_bag(d, cx, cy, s=18):
    d.rounded_rectangle([cx - s * .36, cy - s * .2, cx + s * .36, cy + s * .43],
                        radius=2.5, outline=PERS, width=2)
    d.arc([cx - s * .2, cy - s * .52, cx + s * .2, cy - s * .02], 180, 360, fill=PERS, width=2)

def draw_bulb(d, cx, cy, s=18):
    r = s * .28
    d.ellipse([cx - r, cy - r - 1, cx + r, cy + r - 1], outline=PERS, width=2)
    d.line([cx - r * .6, cy + r * .9, cx + r * .6, cy + r * .9], fill=PERS, width=2)
    d.line([cx - r * .35, cy + r * 1.35, cx + r * .35, cy + r * 1.35], fill=PERS, width=2)

def draw_window(d, cx, cy, s=18):
    d.rounded_rectangle([cx - s * .38, cy - s * .32, cx + s * .38, cy + s * .32],
                        radius=2.5, outline=PERS, width=2)
    d.line([cx, cy - s * .32, cx, cy + s * .32], fill=PERS, width=2)
    d.line([cx - s * .38, cy + s * .04, cx + s * .38, cy + s * .04], fill=PERS, width=2)

def draw_vent(d, cx, cy, s=18):
    d.rounded_rectangle([cx - s * .38, cy - s * .3, cx + s * .38, cy + s * .3],
                        radius=2.5, outline=PERS, width=2)
    for k in (-.12, .04, .2):
        d.line([cx - s * .22, cy + s * k, cx + s * .22, cy + s * k], fill=PERS, width=2)

def draw_sunroof(d, cx, cy, s=18):
    d.rounded_rectangle([cx - s * .38, cy - s * .28, cx + s * .38, cy + s * .28],
                        radius=2.5, outline=PERS, width=2)
    r = s * .12
    d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=PERS, width=2)
    for a in (0, 90, 180, 270):
        rad = math.radians(a)
        d.line([cx + math.cos(rad) * r * 1.7, cy + math.sin(rad) * r * 1.7,
                cx + math.cos(rad) * r * 2.3, cy + math.sin(rad) * r * 2.3], fill=PERS, width=2)

def draw_tilt(d, cx, cy, s=18):
    d.rounded_rectangle([cx - s * .38, cy - s * .26, cx + s * .38, cy + s * .3],
                        radius=2.5, outline=PERS, width=2)
    d.line([cx - s * .3, cy + s * .12, cx + s * .3, cy - s * .12], fill=PERS, width=2)
    d.line([cx + s * .18, cy - s * .18, cx + s * .3, cy - s * .12], fill=PERS, width=2)

ICONS = {"lock": draw_lock, "unlock": lambda d, x, y, s=18: draw_lock(d, x, y, s, True),
         "snow": draw_snow, "power": draw_power, "locate": draw_locate,
         "bag": draw_bag, "bulb": draw_bulb, "window": draw_window,
         "vent": draw_vent, "sunroof": draw_sunroof, "tilt": draw_tilt}
def tile(d, box, icon, label, vertical=False):
    x, y, w, h = box
    d.rounded_rectangle([x, y, x + w, y + h], radius=11, fill=(237, 226, 211, 255),
                        outline=(216, 203, 185, 255), width=1)
    if vertical:
        ICONS[icon](d, x + w / 2, y + h * .37, 18)
        text(d, (x + w / 2, y + h - 15), label, 8.5, INK, True, "ma")
    else:
        ICONS[icon](d, x + 12, y + h / 2, 15)
        text(d, (x + 24, y + h / 2 + 0.5), label, 8.5, INK, True, "lm")

def metric(d, x, y, w, h, value, unit, label, big=False):
    d.rounded_rectangle([x, y, x + w, y + h], radius=10, fill=(242, 232, 218, 255),
                        outline=(218, 205, 187, 255), width=1)
    text(d, (x + w / 2, y + (8 if big else 5)), value, 23 if big else 16, INK, True, "ma")
    text(d, (x + w / 2, y + (31 if big else 22)), unit, 7, PERS, True, "ma")
    text(d, (x + w / 2, y + h - 13), label, 7, MUTED, False, "ma")

def header(d, x, y, w, greet, sub=None, icon="sun", size=18):
    text(d, (x, y), "CARDECK", 7, PERS, True)
    text(d, (x, y + (13 if size <= 21 else 16)), greet, size, INK, True, "la", True)
    if sub:
        text(d, (x, y + (39 if size <= 21 else 46)), sub, 8, MUTED)
    cx, cy, r = x + w - 14, y + 14, 14
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(247, 220, 205, 255))
    if icon == "moon":
        d.ellipse([cx - 6, cy - 7, cx + 5, cy + 4], fill=CREAM)
        d.ellipse([cx - 2, cy - 9, cx + 9, cy + 2], fill=(201, 78, 46, 0))
        d.arc([cx - 7, cy - 7, cx + 7, cy + 7], 60, 300, fill=PERS, width=2)
    else:
        d.ellipse([cx - 4, cy - 4, cx + 4, cy + 4], fill=PERS)
        for a in range(0, 360, 45):
            rad = math.radians(a)
            d.line([cx + math.cos(rad) * 7, cy + math.sin(rad) * 7,
                    cx + math.cos(rad) * 10, cy + math.sin(rad) * 10], fill=PERS, width=2)

def small_metric(d, x, y, w, value, unit, label):
    fv = font(12, True); fu = font(6, True)
    total = measure(value, fv) + measure(unit, fu) + 1
    sx = x + (w - total) / 2
    text(d, (sx, y), value, 12, INK, True)
    text(d, (sx + measure(value, fv) + 1, y + 6), unit, 6, PERS, True)
    text(d, (x + w / 2, y + 17), label, 6.5, MUTED, False, "ma")

img = Image.new("RGBA", (W, H), BG + (255,))
glow(img, 250, 110, 380, 300, (52, 70, 44), 95)
glow(img, 1080, 120, 360, 300, (216, 255, 79), 38)
glow(img, 620, 880, 380, 220, (88, 107, 58), 22)

grid = Image.new("RGBA", (W, H), (0, 0, 0, 0))
gd = ImageDraw.Draw(grid)
for x in range(0, W, 42):
    gd.line([(x, 0), (x, H)], fill=(241, 232, 214, 8), width=1)
for y in range(0, H, 42):
    gd.line([(0, y), (W, y)], fill=(241, 232, 214, 8), width=1)
img.alpha_composite(grid)

d = ImageDraw.Draw(img)
text(d, (56, 38), "CARDECK  /  WIDGET", 10, LIME, True)
text(d, (56, 62), "车况，抬眼就有。", 48, CREAM, True)
text(d, (56, 116), "早上好，中午好，晚上好。", 48, LIME, True)
text(d, (58, 184), "5 项信息一次给全；按钮按大小分层，大号 12 个明确动作。", 13, (190, 185, 173))
text(d, (58, 204), "整体沿用 App 的纸白、墨黑、橄榄、青柠与珊瑚色。", 13, (190, 185, 173))

# top-right meta
text(d, (1080, 54), "03", 24, CREAM, True, "ra")
text(d, (1176, 58), "sizes", 9, DIM, False, "ra")
text(d, (1080, 86), "05", 24, CREAM, True, "ra")
text(d, (1176, 90), "info", 9, DIM, False, "ra")
text(d, (1080, 118), "12 actions · 3 greetings", 9, DIM, False, "ra")

# home panel
hp = Image.new("RGBA", (1160, 470), (0, 0, 0, 0))
hd = ImageDraw.Draw(hp)
hd.rounded_rectangle([0, 0, 1159, 469], radius=36, fill=(12, 12, 16, 255),
                     outline=(236, 224, 205, 28), width=1)
layer = Image.new("RGBA", (1160, 470), (0, 0, 0, 0))
ld = ImageDraw.Draw(layer)
ld.ellipse([-130, -180, 560, 330], fill=(52, 70, 44, 80))
ld.ellipse([720, -180, 1300, 340], fill=(216, 255, 79, 45))
ld.ellipse([300, 280, 900, 720], fill=(88, 107, 58, 25))
layer = layer.filter(ImageFilter.GaussianBlur(80))
mask = Image.new("L", (1160, 470), 0)
ImageDraw.Draw(mask).rounded_rectangle([0, 0, 1159, 469], radius=36, fill=255)
hp.paste(layer, (0, 0), mask)
img.alpha_composite(hp, (40, 250))
d = ImageDraw.Draw(img)
text(d, (58, 268), "9:41", 11, (230, 219, 201), True)
text(d, (1140, 268), "5G   ▮▮▮", 9, (230, 219, 201), True, "ra")

for x, w, a, b in [(78, 170, "SMALL", "3 按钮"), (270, 360, "MEDIUM", "4 按钮"), (668, 360, "LARGE", "12 按钮")]:
    text(d, (x, 292), a, 9, (219, 205, 184), True)
    text(d, (x + w, 292), b, 9, (145, 132, 113), True, "ra")

def status_chip(d, x, y, label="已锁车", color=PINE, size=6.5):
    tw = measure(label, font(size, True))
    w = tw + 20
    d.rounded_rectangle([x, y, x + w, y + 18], radius=9, fill=(232, 244, 236, 255),
                        outline=(205, 229, 213, 255), width=1)
    d.ellipse([x + 7, y + 7, x + 11, y + 11], fill=color)
    text(d, (x + 15, y + 4), label, size, color, True)
    return w

def status_pair(d, x, y, size=6.5):
    w1 = status_chip(d, x, y, "已驻车", PINE, size)
    w2 = status_chip(d, x + w1 + 4, y, "已锁车", PINE, size)
    return w1 + 4 + w2

def greet_name(d, x, y, prefix, size=16):
    text(d, (x, y), prefix, size, INK, True)
    nx = x + measure(prefix, font(size, True))
    text(d, (nx, y), "车主", size, PERS, True)

def info_row(d, x, y, w, key, value, color=INK):
    text(d, (x, y), key, 6.5, MUTED)
    text(d, (x + w, y), value, 10.5, color, True, "ra")

def stat_block(d, x, y, w, h, key, value, unit="", color=INK):
    d.rounded_rectangle([x, y, x + w, y + h], radius=10, fill=(255, 253, 247, 255),
                        outline=(226, 221, 209, 255), width=1)
    text(d, (x + 10, y + 7), key, 6.5, MUTED)
    f = font(16, True)
    text(d, (x + 10, y + 20), value, 16, color, True)
    if unit:
        text(d, (x + 10 + measure(value, f) + 2, y + 27), unit, 7, MUTED, True)

def topline(d, x, y, w, greet, size=14):
    text(d, (x, y), "CARDECK", 6.5, PERS, True)
    text(d, (x, y + 9), greet, size, INK, True, "la", True)
    status_chip(d, x + w - 40, y + 1)

def info_rows(d, x, y, w, rows, small=False):
    for i, (k, v) in enumerate(rows):
        yy = y + i * (18 if small else 22)
        text(d, (x, yy), k, 6 if small else 6.5, (145, 132, 113))
        text(d, (x + w, yy), v, 9 if small else 11, INK, True, "ra")

def vline(d, x, y1, y2):
    d.line([x, y1, x, y2], fill=(216, 203, 185, 255), width=1)

def hero(d, x, y, value, unit, label, size=34, bar=False):
    f = font(size, True)
    text(d, (x, y), value, size, INK, True)
    ux = x + measure(value, f) + 4
    text(d, (ux, y + size * 0.54), unit, 9, PERS, True)
    text(d, (ux, y + size * 0.54 + 12), label, 7.5, MUTED)
    if bar:
        d.rounded_rectangle([x + 2, y + size + 7, x + 3 + min(50, size), y + size + 11],
                            radius=2, fill=PERS)

def color_tile(d, box, icon, label, bg, fg, vertical=True, icon_size=18, label_size=8):
    global PERS
    x, y, w, h = box
    d.rounded_rectangle([x, y, x + w, y + h], radius=12, fill=bg + (255,), outline=(226, 221, 209, 255), width=1)
    old = PERS
    PERS = fg
    if vertical:
        ICONS[icon](d, x + w / 2, y + h * .35, icon_size)
        text(d, (x + w / 2, y + h - 16), label, label_size, INK, True, "ma")
    else:
        ICONS[icon](d, x + 12, y + h / 2, 15)
        text(d, (x + 24, y + h / 2 + 0.5), label, 8, INK, True, "lm")
    PERS = old

# small
x, y, w, h = 78, 315, 170, 170
im = widget_base(w, h)
sd = ImageDraw.Draw(im)
greet_name(sd, 12, 8, "早上好，", 11)
hero(sd, 12, 26, "447", "km", "剩余续航", 32)
text(sd, (12, 72), "油 25.5 L", 7, CORAL, True)
text(sd, (90, 72), "电 33%", 7, PERS, True)
text(sd, (12, 84), "内 22° / 外 8°", 6.5, MUTED)
sd.ellipse([12, 98, 16, 102], fill=PINE)
text(sd, (20, 96), "已驻车", 6.5, PINE, True)
sd.ellipse([52, 98, 56, 102], fill=PINE)
text(sd, (60, 96), "已锁车", 6.5, PINE, True)
for i, (ic, label) in enumerate([("lock", "门锁"), ("snow", "空调"), ("bag", "尾门")]):
    color_tile(sd, (12 + i * 49, 108, 46, 36), ic, label, (255, 253, 247), PERS, icon_size=17, label_size=7.2)
sd.ellipse([14, 154, 21, 161], fill=PINE)
img.alpha_composite(im, (x, y))

# medium
x, y, w, h = 270, 315, 360, 170
im = widget_base(w, h)
md = ImageDraw.Draw(im)
greet_name(md, 14, 12, "中午好，", 16)
status_pair(md, 250, 13, 6.5)
hero(md, 14, 36, "447", "km", "剩余续航", 44)
vline(md, 206, 40, 98)
info_row(md, 218, 41, 128, "油量", "25.5 L", CORAL)
info_row(md, 218, 63, 128, "电量", "33%", PERS)
info_row(md, 218, 85, 128, "车内外温度", "22° / 8°", INK)
for i, (ic, label) in enumerate([("lock", "门锁"), ("snow", "空调"), ("bag", "尾门"), ("locate", "寻车")]):
    color_tile(md, (14 + i * 83, 104, 79, 38), ic, label, (255, 253, 247), PERS, False, 16, 7.5)
md.ellipse([14, 152, 21, 159], fill=PINE)
img.alpha_composite(im, (x, y))

# large
x, y, w, h = 668, 315, 360, 376
im = widget_base(w, h)
lg = ImageDraw.Draw(im)
greet_name(lg, 16, 16, "晚上好，", 24)
status_pair(lg, 250, 18, 7)
hero(lg, 16, 50, "447", "km", "剩余续航", 58)
stat_block(lg, 16, 122, 107, 44, "油量", "25.5", "L", CORAL)
stat_block(lg, 126, 122, 107, 44, "电量", "33", "%", PERS)
stat_block(lg, 236, 122, 107, 44, "车内外温度", "22° / 8°", "", INK)
large_actions = [
    ("unlock", "解锁"), ("lock", "闭锁"), ("snow", "开空调"), ("power", "关空调"),
    ("bag", "开尾门"), ("bag", "关尾门"), ("window", "开窗"), ("window", "关窗"),
    ("vent", "留缝"), ("locate", "寻车"), ("sunroof", "开关天窗"), ("tilt", "天窗起翘开关"),
]
for i, (ic, label) in enumerate(large_actions):
    tx = 16 + (i % 4) * 82
    ty = 174 + (i // 4) * 53
    color_tile(lg, (tx, ty, 77, 48), ic, label, (255, 253, 247), PERS, icon_size=15, label_size=7.2)
lg.ellipse([16, 346, 24, 354], fill=PINE)
text(lg, (344, 346), "刚刚同步", 6.5, (145, 140, 130), False, "ra")
img.alpha_composite(im, (x, y))

def panel(x, y, w, h):
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    pd = ImageDraw.Draw(layer)
    pd.rounded_rectangle([0, 0, w - 1, h - 1], radius=22, fill=(12, 12, 16, 255),
                         outline=(236, 224, 205, 26), width=1)
    img.alpha_composite(layer, (x, y))
    return ImageDraw.Draw(img)

pd = panel(40, 745, 700, 200)
text(pd, (60, 766), "FIVE THINGS / THREE SIZES", 8, LIME, True)
text(pd, (60, 786), "5 项信息，一次给全", 18, CREAM, True)
text(pd, (60, 814), "油量、电量、剩余续航、驻车/锁车、车内外温度，三种尺寸都保留。", 9.5, (176, 171, 159))
for i, (v, l) in enumerate([("25.5 L", "油量"), ("33%", "电量"), ("447 km", "续航"), ("22° / 8°", "内外温度"), ("驻车 · 锁车", "车辆状态")]):
    x = 60 + i * 134
    pd.rounded_rectangle([x, 842, x + 126, 886], radius=12, fill=(18, 18, 24, 255),
                         outline=(236, 232, 218, 38), width=1)
    text(pd, (x + 10, 850), v, 13, CREAM, True)
    text(pd, (x + 10, 872), l, 7, (160, 155, 143))
text(pd, (60, 902), "小/中号：门锁、空调、尾门是开关；大号：12 个明确动作。", 8.5, (154, 149, 137))

pd = panel(760, 745, 440, 200)
text(pd, (780, 766), "GREETING / SIRI", 8, LIME, True)
text(pd, (780, 786), "早上好，车主", 18, CREAM, True)
text(pd, (780, 814), "中午好，车主", 11, (190, 185, 173), True)
text(pd, (780, 833), "晚上好，车主", 11, (190, 185, 173), True)
text(pd, (780, 852), "05–11 / 11–17 / 17–05", 8, (145, 140, 128))
pd.line([780, 874, 1180, 874], fill=(42, 42, 50, 255), width=1)
pd.ellipse([780, 888, 787, 895], fill=PINE)
text(pd, (794, 886), "绿点：Siri 语音控制已接入", 9, (200, 195, 183), True)
text(pd, (790, 905), "小号 3 键 · 中号 4 键 · 大号 12 键", 7.5, (145, 140, 128))

img.convert("RGB").save("/workspace/app/preview/widget-preview-v3.png", quality=95)
print("saved", os.path.getsize("/workspace/app/preview/widget-preview-v3.png"))
