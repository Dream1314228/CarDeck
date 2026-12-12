"""CarDeck 新图标：深海蓝 + 斜切紫粉流光 + 白色几何 C。
低内存版：64x64 生成渐变底再放大，1024 上画字母。
"""
import numpy as np, math
from PIL import Image, ImageDraw

M = 64
y = np.linspace(0, 1, M, dtype=np.float32)[:, None]
x = np.linspace(0, 1, M, dtype=np.float32)[None, :]
base = np.zeros((M, M, 3), np.float32)
g = x * 0.55 + y * 0.45
base[..., 0] = 0x0A + (0x0D - 0x0A) * g
base[..., 1] = 0x18 + (0x25 - 0x18) * g
base[..., 2] = 0x2C + (0x3D - 0x2C) * g
vig = 1 - 0.30 * np.sqrt((x - 0.5) ** 2 + (y - 0.5) ** 2) * 1.5
base *= np.clip(vig, 0.55, 1)[..., None]

t = (x * 0.7071 + (1 - y) * 0.7071)
lo, hi = 0.28, 0.74
band = (np.clip((t - lo) / 0.13, 0, 1) * np.clip((hi - t) / 0.20, 0, 1)) ** 0.85
u = np.clip((t - lo) / (hi - lo), 0, 1)[..., None]
c1 = np.array([0x53, 0x3A, 0xFD], np.float32)
c2 = np.array([0x8A, 0x6B, 0xFF], np.float32)
c3 = np.array([0xFF, 0x6B, 0xC1], np.float32)
col = np.where(u < 0.55, c1 + (c2 - c1) * (u / 0.55), c2 + (c3 - c2) * ((u - 0.55) / 0.45))
base = base * (1 - band[..., None] * 0.96) + col * band[..., None] * 0.96

img = Image.fromarray(np.clip(base, 0, 255).astype(np.uint8), 'RGB')
img = img.resize((1024, 1024), Image.BICUBIC).convert('RGBA')

d = ImageDraw.Draw(img)
S = 1024
cx, cy, r, w = S * 0.5, S * 0.5, S * 0.245, S * 0.088
box = [cx - r, cy - r, cx + r, cy + r]
d.arc(box, 38, 322, fill=(255, 255, 255, 255), width=int(w))
for a in (38, 322):
    px = cx + r * math.cos(math.radians(a))
    py = cy + r * math.sin(math.radians(a))
    d.ellipse([px - w / 2, py - w / 2, px + w / 2, py + w / 2], fill=(255, 255, 255, 255))
a = 38
px = cx + r * math.cos(math.radians(a))
py = cy + r * math.sin(math.radians(a))
d.ellipse([px - w * 0.72, py - w * 0.72, px + w * 0.72, py + w * 0.72], fill=(0xFF, 0x6B, 0xC1, 255))

img.save('/workspace/app/Icon-1024-new.png')
print('saved 1024')
