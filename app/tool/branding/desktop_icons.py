"""Asztali app ikonok (Windows .ico, macOS AppIcon) az ikon.py rajzából.

Futtatás az app mappából:  python3 tool/branding/desktop_icons.py
"""
import os, sys
from PIL import Image, ImageDraw
sys.path.insert(0, os.path.dirname(__file__))
from ikon import icon

# Windows: teljes, négyzetes ikon (a tálcán és az asztalon így szokásos).
full = icon(1024)
full.save('windows/runner/resources/app_icon.ico',
          sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])

# macOS: lekerekített négyzet, körben átlátszó margóval (Apple ikonrács: 824/1024).
def mac(S):
    N = 1024
    inner = 824
    canvas = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    tile = icon(inner)
    mask = Image.new('L', (inner * 4, inner * 4), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, inner * 4 - 1, inner * 4 - 1], radius=int(inner * 4 * 0.225), fill=255)
    tile.putalpha(mask.resize((inner, inner), Image.LANCZOS))
    off = (N - inner) // 2
    canvas.paste(tile, (off, off), tile)
    return canvas.resize((S, S), Image.LANCZOS)

d = 'macos/Runner/Assets.xcassets/AppIcon.appiconset'
for s in (16, 32, 64, 128, 256, 512, 1024):
    mac(s).save(f'{d}/app_icon_{s}.png')

# Linux: az ablak ikonja.
os.makedirs('linux/runner/resources', exist_ok=True)
full.resize((256, 256), Image.LANCZOS).save('linux/runner/resources/app_icon.png')
print('ok')
