#!/usr/bin/env python3
"""Build the repository social-preview draft from existing in-repo assets.

Uses only the app icon, current app screenshots and macOS system fonts.
Run from the repository root:

    python3 scripts/generate_social_preview.py
"""

from __future__ import annotations

import glob
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps


ROOT = Path(__file__).resolve().parents[1]
SCREENSHOTS = ROOT / "docs/screenshots/app-store"
ICON = ROOT / "PersonalLedger/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
OUT = ROOT / "docs/marketing/social-preview.png"

W, H = 1280, 640
BG = "#F5EFE2"
INK = "#1C2A24"
MUTED = "#54645B"
ACCENT = "#1E5C4A"


def find_font(candidates: list[str]) -> str:
    for candidate in candidates:
        if Path(candidate).exists():
            return candidate
    raise FileNotFoundError("No usable system font found")


PINGFANG = find_font(
    glob.glob(
        "/System/Library/AssetsV2/com_apple_MobileAsset_Font8/*/AssetData/PingFang.ttc"
    )
    + ["/System/Library/Fonts/PingFang.ttc", "/System/Library/Fonts/Hiragino Sans GB.ttc"]
)
HELVETICA = find_font(
    ["/System/Library/Fonts/HelveticaNeue.ttc", "/System/Library/Fonts/Helvetica.ttc"]
)


def pingfang(size: int, semibold: bool = False) -> ImageFont.FreeTypeFont:
    # PingFang.ttc: 3 = SC Regular, 11 = SC Semibold.
    return ImageFont.truetype(PINGFANG, size, index=11 if semibold else 3)


def helvetica(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(HELVETICA, size, index=1 if bold else 0)


def rounded(image: Image.Image, radius: int) -> Image.Image:
    mask = Image.new("L", image.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, image.width, image.height), radius, fill=255)
    result = image.convert("RGB").copy()
    result.putalpha(mask)
    return result


def phone(path: Path, height: int, radius: int = 34) -> Image.Image:
    src = Image.open(path).convert("RGB")
    width = round(src.width * height / src.height)
    shot = src.resize((width, height), Image.Resampling.LANCZOS)
    return rounded(shot, radius)


def main() -> None:
    canvas = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(canvas)

    # A quiet paper-like rule and accent block keep this readable at small sizes.
    d.rounded_rectangle((64, 56, 116, 62), 3, fill=ACCENT)

    icon = rounded(Image.open(ICON).convert("RGB").resize((92, 92), Image.Resampling.LANCZOS), 22)
    canvas.paste(icon, (64, 88), icon)

    d.text((176, 90), "账页 / Ledger", font=pingfang(64, semibold=True), fill=INK)
    d.text((179, 167), "本地优先的 iPhone 个人账本", font=pingfang(29), fill=MUTED)

    d.text((64, 264), "Your ledger stays", font=helvetica(52, bold=True), fill=INK)
    d.text((64, 326), "on your iPhone.", font=helvetica(52, bold=True), fill=INK)
    d.text((64, 402), "No account · No ads · No tracking", font=helvetica(29), fill=ACCENT)

    # Thin rule, then the factual scope line.
    d.line((64, 460, 640, 460), fill="#CFC7B5", width=2)
    d.text((64, 480), "One-page entry · Category charts · Manual multi-currency", font=helvetica(23), fill=MUTED)
    d.text((64, 516), "JSON and .plbackup backups · App Lock", font=helvetica(23), fill=MUTED)
    d.text((64, 580), "github.com/skago/personal-ledger", font=helvetica(21), fill=ACCENT)

    # Two current screenshots, kept at their real aspect ratio.
    home_path = SCREENSHOTS / "01-ledger-home.png"
    pie_path = SCREENSHOTS / "03-category-pie.png"
    if not home_path.exists() or not pie_path.exists():
        raise SystemExit("Run the UI screenshot capture first; expected current screenshots are missing")

    home = phone(home_path, 540)
    pie = phone(pie_path, 540)

    def paste_with_shadow(img: Image.Image, x: int, y: int) -> None:
        shadow = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
        shadow.paste((20, 30, 25, 70), (x + 8, y + 12), img.getchannel("A"))
        shadow = shadow.filter(ImageFilter.GaussianBlur(16))
        canvas.paste(Image.alpha_composite(canvas.convert("RGBA"), shadow).convert("RGB"), (0, 0))
        canvas.paste(img, (x, y), img)

    paste_with_shadow(home, 752, 56)
    paste_with_shadow(pie, 1002, 70)

    OUT.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(OUT, optimize=True)
    print(f"Wrote {OUT.relative_to(ROOT)} ({canvas.width}x{canvas.height})")


if __name__ == "__main__":
    main()
