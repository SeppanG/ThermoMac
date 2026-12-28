# Genera l'icona di ThermoMac (serve: pip install cairosvg).
# Uso: python3 scripts/make_icons.py Resources
import os
import re
import sys

import cairosvg

out = sys.argv[1]
# Il simbolo in alto a destra, uguale per tutte le app di SeppanG: disegno originale, 200x200 centrato in (0,0).
with open(os.path.join(out, "Badge.svg")) as file:
    badge = re.search(r"<svg[^>]*>(.*)</svg>", file.read(), re.S).group(1)
blade = '<path d="M0 -46 C-30 -130 -20 -250 70 -262 C150 -270 170 -190 120 -130 C90 -92 60 -70 40 -30 Z"/>'
blades = "".join(f'<g transform="rotate({angle})">{blade}</g>' for angle in range(0, 360, 72))
svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
<defs>
 <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#23B5C9"/><stop offset="1" stop-color="#1B4F9C"/></linearGradient>
 <linearGradient id="hot" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFB03A"/><stop offset="1" stop-color="#F2452F"/></linearGradient>
</defs>
<rect x="100" y="100" width="824" height="824" rx="185" fill="url(#bg)"/>
<g transform="translate(440 512)">
 <circle r="290" fill="#fff" fill-opacity="0.14"/>
 <g fill="#fff" fill-opacity="0.95">{blades}</g>
 <circle r="52" fill="#fff"/><circle r="22" fill="#1F6FB0"/>
</g>
<g>
 <path d="M718 390 a52 52 0 0 1 104 0 V600 a92 92 0 1 1 -104 0 Z" fill="#fff" stroke="#1B4F9C" stroke-width="22"/>
 <path d="M752 480 a18 18 0 0 1 36 0 V622 a58 58 0 1 1 -36 0 Z" fill="url(#hot)"/>
</g>
<g transform="translate(818 206)">{badge}</g>
</svg>'''
iconset = os.path.join(out, "ThermoMac.iconset")
os.makedirs(iconset, exist_ok=True)
with open(os.path.join(out, "AppIcon.svg"), "w") as file:
    file.write(svg)
for size in (16, 32, 128, 256, 512):
    for scale in (1, 2):
        suffix = "@2x" if scale == 2 else ""
        cairosvg.svg2png(svg.encode(), output_width=size * scale, output_height=size * scale,
                         write_to=os.path.join(iconset, f"icon_{size}x{size}{suffix}.png"))
