# dmgbuild settings for the Silver Minimal DMG (design C).
# Used in CI:  dmgbuild -s scripts/dmg-settings.py "SilverNotes" SilverNotes-vX.Y.Z.dmg
# Window 660x420pt; icon centres match the arrow drawn in
# scripts/make-assets.py (x=180/480, y=262).
import os

application = os.path.abspath("dist/SilverNotes.app")
background = os.path.abspath("dist/dmg-background.png")

format = "UDZO"
size = None
files = [application]
symlinks = {"Applications": "/Applications"}
icon_locations = {
    "SilverNotes.app": (180, 262),
    "Applications": (480, 262),
}
window_rect = ((200, 160), (660, 420))
icon_size = 128
text_size = 14
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
