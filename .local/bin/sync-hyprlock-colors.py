import json
import os
import pathlib

cache_home = pathlib.Path(os.environ.get("XDG_CACHE_HOME") or (pathlib.Path.home() / ".cache"))
colors_path = cache_home / "arfshell" / "colors.json"
if not colors_path.exists():
    raise SystemExit(f"colors.json not found at {colors_path}")

pairs = json.loads(colors_path.read_text())

def to_rgba(name, alpha=0.9):
    h = str(pairs.get(name, "d0bcff")).lstrip("#")
    if len(h) == 8:
        r, g, b = int(h[2:4], 16), int(h[4:6], 16), int(h[6:8], 16)
    else:
        r, g, b = int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)
    return f"rgba({r}, {g}, {b}, {alpha})"

lines = [
    "$qs_primary = " + to_rgba("primary", 0.95),
    "$qs_primary_container = " + to_rgba("primaryContainer", 0.70),
    "$qs_bg = " + to_rgba("bg", 0.75),
    "$qs_bg_alt = " + to_rgba("bgAlt", 0.65),
    "$qs_fg = " + to_rgba("fg", 0.95),
    "$qs_urgent = " + to_rgba("urgent", 0.95),
]
out = pathlib.Path.home() / ".config/hypr/hyprlock-colors.conf"
out.write_text("\n".join(lines) + "\n")
