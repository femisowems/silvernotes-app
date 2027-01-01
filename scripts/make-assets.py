#!/usr/bin/env python3
"""SilverNotes 'Silver Minimal' (design C, picked Jan 1 2027) asset generator.

Generates, deterministically and with no network access:
  - IconSource/AppIcon-master-1024.png   stacked-sheets app icon master
  - IconSource/AppIcon.iconset/*.png     16..512 @1x/@2x
  - AppIcon.icns                         all sizes embedded
  - dist/dmg-background.png (+ @2x)      typographic silver DMG background

Requires Pillow. Run from the repo root:  python3 scripts/make-assets.py
The .b64 copies in the repo are regenerated from these outputs; CI restores
them before building (see .github/workflows/build.yml).
"""
import io
import os
import struct
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SS = 4  # supersampling factor for the icon master

FONT_CANDIDATES = [
    ("/System/Library/Fonts/HelveticaNeue.ttc", 0),
    ("/System/Library/Fonts/SFNS.ttf", 0),
    ("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 0),
    ("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 0),
]
FONT_REGULAR = [
    ("/System/Library/Fonts/HelveticaNeue.ttc", 0),
    ("/System/Library/Fonts/SFNS.ttf", 0),
    ("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 0),
]


def font(size, bold=True):
    for path, idx in (FONT_CANDIDATES if bold else FONT_REGULAR):
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size, index=idx)
            except Exception:
                continue
    return ImageFont.load_default()


def vgradient(size, top, bottom):
    w, h = size
    base = Image.new("RGB", (1, h))
    for y in range(h):
        t = y / max(h - 1, 1)
        base.putpixel((0, y), tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)))
    return base.resize((w, h))


def rounded_mask(size, radius):
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size[0] - 1, size[1] - 1], radius, fill=255)
    return m


# ---------------------------------------------------------------- icon
def draw_icon(px=1024):
    """Stacked silver/white note sheets on a silver squircle."""
    S = px * SS
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    # macOS icon grid: 824/1024 squircle centred, corner radius ~185/1024
    inset = int(S * 100 / 1024)
    box = [inset, inset, S - inset, S - inset]
    side = box[2] - box[0]
    radius = int(side * 0.225)
    bg = vgradient((side, side), (246, 247, 249), (198, 202, 211)).convert("RGBA")
    # soft top sheen
    sheen = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    ImageDraw.Draw(sheen).ellipse([-side * 0.3, -side * 0.75, side * 1.3, side * 0.35],
                                  fill=(255, 255, 255, 70))
    bg.alpha_composite(sheen.filter(ImageFilter.GaussianBlur(side // 18)))
    img.paste(bg, (box[0], box[1]), rounded_mask((side, side), radius))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle(box, radius, outline=(158, 163, 175, 255), width=SS * 3)

    # three stacked sheets, back -> front, offset up-left -> down-right
    sheet_w, sheet_h = int(S * 0.46), int(S * 0.56)
    cx, cy = S // 2, S // 2
    sheets = [
        (-0.085, -0.075, (176, 181, 193), (140, 146, 160)),   # back, darkest silver
        (-0.028, -0.025, (214, 218, 226), (168, 173, 185)),   # middle
        (0.030, 0.028, (255, 255, 255), (178, 183, 195)),     # front, white
    ]
    for i, (ox, oy, fill, edge) in enumerate(sheets):
        x0 = cx - sheet_w // 2 + int(S * ox)
        y0 = cy - sheet_h // 2 + int(S * oy)
        x1, y1 = x0 + sheet_w, y0 + sheet_h
        # shadow
        sh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        ImageDraw.Draw(sh).rounded_rectangle(
            [x0, y0 + SS * 10, x1, y1 + SS * 10], SS * 26, fill=(60, 64, 78, 90))
        img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(SS * 12)))
        d = ImageDraw.Draw(img)
        d.rounded_rectangle([x0, y0, x1, y1], SS * 26, fill=fill + (255,),
                            outline=edge + (255,), width=SS * 3)
        if i == 2:  # front sheet: note lines + folded corner
            lx0, lx1 = x0 + int(sheet_w * 0.16), x1 - int(sheet_w * 0.16)
            ly = y0 + int(sheet_h * 0.24)
            # title bar (charcoal) then silver-grey lines
            d.rounded_rectangle([lx0, ly, lx0 + int(sheet_w * 0.52), ly + SS * 22],
                                SS * 11, fill=(62, 66, 78, 255))
            for j, frac in enumerate((1.0, 1.0, 0.68)):
                yy = ly + int(sheet_h * (0.17 + 0.145 * j))
                d.rounded_rectangle([lx0, yy, lx0 + int((lx1 - lx0) * frac), yy + SS * 17],
                                    SS * 8, fill=(176, 181, 193, 255))
            # folded top-right corner
            fold = int(sheet_w * 0.20)
            d.polygon([(x1 - fold, y0), (x1, y0 + fold), (x1 - fold, y0 + fold)],
                      fill=(222, 225, 232, 255), outline=(178, 183, 195, 255))
    return img.resize((px, px), Image.LANCZOS)


ICNS_TYPES = [  # (ostype, pixel size)
    (b"icp4", 16), (b"icp5", 32), (b"icp6", 64),
    (b"ic07", 128), (b"ic08", 256), (b"ic09", 512), (b"ic10", 1024),
    (b"ic11", 32), (b"ic12", 64), (b"ic13", 256), (b"ic14", 512),
]


def write_icns(master, path):
    chunks = b""
    for ostype, px in ICNS_TYPES:
        buf = io.BytesIO()
        master.resize((px, px), Image.LANCZOS).save(buf, "PNG")
        data = buf.getvalue()
        chunks += ostype + struct.pack(">I", len(data) + 8) + data
    with open(path, "wb") as f:
        f.write(b"icns" + struct.pack(">I", len(chunks) + 8) + chunks)


# ------------------------------------------------------- DMG background
def draw_dmg_background(scale=2):
    """Typographic silver background, 660x420pt window (x scale for @2x)."""
    W, H = 660 * scale, 420 * scale
    img = vgradient((W, H), (248, 249, 251), (216, 219, 227)).convert("RGBA")
    d = ImageDraw.Draw(img)
    ink, grey = (44, 47, 58), (122, 127, 140)
    # hairline frame
    m = 14 * scale
    d.rounded_rectangle([m, m, W - m, H - m], 18 * scale,
                        outline=(188, 192, 202, 255), width=max(scale, 2))
    # wordmark
    title = "SilverNotes"
    tf = font(64 * scale, bold=True)
    tw = d.textlength(title, font=tf)
    d.text(((W - tw) / 2, 44 * scale), title, font=tf, fill=ink + (255,))
    sub = "Drag SilverNotes into Applications"
    sf = font(19 * scale, bold=False)
    sw = d.textlength(sub, font=sf)
    d.text(((W - sw) / 2, 128 * scale), sub, font=sf, fill=grey + (255,))
    # arrow between the two icon slots (centres x=180/480, y=262 pt)
    ay = 262 * scale
    x0, x1 = 262 * scale, 398 * scale
    d.line([x0, ay, x1 - 16 * scale, ay], fill=(150, 155, 168, 255), width=5 * scale)
    d.polygon([(x1, ay), (x1 - 22 * scale, ay - 13 * scale),
               (x1 - 22 * scale, ay + 13 * scale)], fill=(150, 155, 168, 255))
    foot = "StarterDev  ·  macOS 13 or later"
    ff = font(13 * scale, bold=False)
    fw = d.textlength(foot, font=ff)
    d.text(((W - fw) / 2, H - 44 * scale), foot, font=ff, fill=grey + (255,))
    return img.convert("RGB")


def main():
    if "--backgrounds-only" in sys.argv:
        dist = os.path.join(ROOT, "dist")
        os.makedirs(dist, exist_ok=True)
        draw_dmg_background(1).save(os.path.join(dist, "dmg-background.png"))
        draw_dmg_background(2).save(os.path.join(dist, "dmg-background@2x.png"))
        print("DMG backgrounds written")
        return
    icon_dir = os.path.join(ROOT, "IconSource")
    iconset = os.path.join(icon_dir, "AppIcon.iconset")
    os.makedirs(iconset, exist_ok=True)
    master = draw_icon(1024)
    master.save(os.path.join(icon_dir, "AppIcon-master-1024.png"))
    for px, name in [(16, "icon_16x16"), (32, "icon_16x16@2x"), (32, "icon_32x32"),
                     (64, "icon_32x32@2x"), (128, "icon_128x128"), (256, "icon_128x128@2x"),
                     (256, "icon_256x256"), (512, "icon_256x256@2x"), (512, "icon_512x512"),
                     (1024, "icon_512x512@2x")]:
        master.resize((px, px), Image.LANCZOS).save(os.path.join(iconset, name + ".png"))
    write_icns(master, os.path.join(ROOT, "AppIcon.icns"))
    dist = os.path.join(ROOT, "dist")
    os.makedirs(dist, exist_ok=True)
    draw_dmg_background(1).save(os.path.join(dist, "dmg-background.png"))
    draw_dmg_background(2).save(os.path.join(dist, "dmg-background@2x.png"))
    print("assets written: icon master, iconset, AppIcon.icns, DMG backgrounds")


if __name__ == "__main__":
    sys.exit(main())
