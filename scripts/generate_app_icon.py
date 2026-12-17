"""Generate the 1024px Personal Ledger app icon without external assets."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

S = 2048  # supersampled canvas
OUT = Path(__file__).resolve().parents[1] / "PersonalLedger/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
OUT.parent.mkdir(parents=True, exist_ok=True)

# Warm paper gradient.
bg = Image.new("RGB", (S, S))
pix = bg.load()
for y in range(S):
    t = y / (S - 1)
    a = (248, 244, 235)
    b = (231, 225, 211)
    c = tuple(round(a[i] * (1 - t) + b[i] * t) for i in range(3))
    for x in range(S):
        # Slight warm light from the top-left.
        d = max(0.0, 1.0 - ((x - S * .25) ** 2 + (y - S * .15) ** 2) ** .5 / (S * 1.15))
        pix[x, y] = tuple(min(255, round(c[i] + d * 8)) for i in range(3))

img = bg.convert("RGBA")
# Soft drop shadow under the ledger card.
shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
sd = ImageDraw.Draw(shadow)
sd.rounded_rectangle((422, 360, 1644, 1810), radius=224, fill=(20, 45, 37, 80))
shadow = shadow.filter(ImageFilter.GaussianBlur(55))
img = Image.alpha_composite(img, shadow)

d = ImageDraw.Draw(img)
# Deep forest ledger cover.
d.rounded_rectangle((416, 300, 1632, 1756), radius=220, fill=(24, 63, 55, 255))
# Subtle inset border.
d.rounded_rectangle((440, 324, 1608, 1732), radius=198, outline=(255, 250, 237, 28), width=5)

# A small gold binder mark at the top.
d.rounded_rectangle((866, 374, 1182, 434), radius=30, fill=(226, 181, 95, 255))
d.ellipse((1018, 384, 1030, 396), fill=(24, 63, 55, 255))

# Ledger rows: a soft category token, text skeleton, and amount skeleton.
row_colors = [(137, 203, 172), (234, 154, 132), (236, 199, 122), (140, 175, 220)]
for i, color in enumerate(row_colors):
    cy = 622 + i * 258
    # Category token.
    d.rounded_rectangle((594, cy - 84, 786, cy + 84), radius=74, fill=(248, 243, 230, 250))
    d.ellipse((650, cy - 28, 730, cy + 52), fill=color + (255,))
    # Text skeleton.
    d.rounded_rectangle((866, cy - 58, 1244 - i * 52, cy - 18), radius=20, fill=(246, 240, 225, 235))
    d.rounded_rectangle((866, cy + 26, 1136 - i * 30, cy + 60), radius=17, fill=(246, 240, 225, 105))
    # Amount skeleton aligned right.
    w = (166, 138, 118, 150)[i]
    d.rounded_rectangle((1464 - w, cy - 30, 1464, cy + 30), radius=22, fill=(246, 240, 225, 195))

# Fine baseline to close the ledger content naturally.
d.rounded_rectangle((866, 1664, 1420, 1682), radius=9, fill=(246, 240, 225, 50))

img = img.convert("RGB")
# The app icon itself must have no alpha channel.
img = img.resize((1024, 1024), Image.Resampling.LANCZOS)
img.save(OUT, "PNG", optimize=True)
print(f"wrote {OUT} ({OUT.stat().st_size} bytes)")
