#!/usr/bin/env python3
"""Animated install GIF for the README (Silver Minimal, design C).

Flow: DMG window -> drag SilverNotes.app onto Applications -> installed,
with the first-launch right-click-Open note. Rendered from the shipped
assets (DMG background + stacked-sheets icon). Output:
dist/SilverNotes-install.gif (660x420, loops).

Run from repo root: python3 scripts/make-install-gif.py
"""
import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def font(size, bold=True):
    candidates = [
        "/System/Library/Fonts/HelveticaNeue.ttc",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf" if bold
        else "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    ]
    for path in candidates:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size)
            except Exception:
                pass
    return ImageFont.load_default()


def ease(t):
    return t * t * (3 - 2 * t)


def main():
    bg = Image.open(os.path.join(ROOT, "dist/dmg-background.png")).convert("RGB")
    icon = Image.open(os.path.join(
        ROOT, "IconSource/AppIcon-master-1024.png")).resize((128, 128), Image.LANCZOS)
    W, H = bg.size
    app_home = (180, 262)       # icon centres, matches DMG layout
    apps_home = (480, 262)
    frames, durations = [], []

    def folder(d, cx, cy, highlight=False):
        # Applications folder, drawn to match docs/install-dmg.svg
        x, y = cx - 64, cy - 48
        if highlight:
            d.rounded_rectangle([x - 10, y - 18, x + 138, y + 118], 16,
                                outline=(120, 160, 220), width=4)
        d.polygon([(x + 6, y + 22), (x + 6, y + 14), (x + 48, y + 14),
                           (x + 62, y + 28), (x + 114, y + 28), (x + 122, y + 36),
                           (x + 122, y + 46), (x + 6, y + 46)], fill=(169, 198, 232), outline=(127, 166, 212), width=2)
        d.rounded_rectangle([x + 2, y + 42, x + 126, y + 100], 8,
                            fill=(196, 220, 245), outline=(127, 166, 212), width=2)

    def label(d, cx, y, text):
        f = font(14, bold=False)
        tw = d.textlength(text, font=f)
        d.text((cx - tw / 2, y), text, font=f, fill=(44, 47, 58))

    def frame(app_pos, highlight=False, banner=None, ghost=False):
        img = bg.copy()
        d = ImageDraw.Draw(img, "RGBA")
        folder(d, *apps_home, highlight=highlight)
        if ghost:  # faint copy left at home while dragging
            g = icon.copy()
            alpha = g.getchannel("A").point(lambda a: a * 70 // 255)
            g.putalpha(alpha)
            img.paste(g, (app_home[0] - 64, app_home[1] - 64), g)
        img.paste(icon, (int(app_pos[0] - 64), int(app_pos[1] - 64)), icon)
        label(d, app_home[0], 340, "SilverNotes.app")
        label(d, apps_home[0], 340, "Applications")
        if banner:
            f = font(20, bold=True)
            tw = d.textlength(banner, font=f)
            x0 = (W - tw) / 2 - 18
            d.rounded_rectangle([x0, H - 86, W - x0, H - 40], 12, fill=(44, 47, 58, 235))
            d.text(((W - tw) / 2, H - 74), banner, font=f, fill=(255, 255, 255))
        return img

    # hold on the DMG window
    frames.append(frame(app_home)); durations.append(900)
    # drag across (lift slightly, ease in-out)
    steps = 18
    for i in range(1, steps + 1):
        t = ease(i / steps)
        x = app_home[0] + (apps_home[0] - app_home[0]) * t
        y = app_home[1] - 26 * (1 - abs(2 * t - 1))
        frames.append(frame((x, y), highlight=t > 0.75, ghost=True))
        durations.append(55)
    # drop + installed banner
    frames.append(frame(apps_home, highlight=True)); durations.append(350)
    frames.append(frame(apps_home, banner="Installed — find SilverNotes in Applications"))
    durations.append(1400)
    frames.append(frame(apps_home, banner="First launch: right-click the app, then Open"))
    durations.append(1600)

    out = os.path.join(ROOT, "dist/SilverNotes-install.gif")
    frames[0].save(out, save_all=True, append_images=frames[1:],
                   duration=durations, loop=0, optimize=True)
    print(f"{out}: {os.path.getsize(out)} bytes, {len(frames)} frames")


if __name__ == "__main__":
    main()
