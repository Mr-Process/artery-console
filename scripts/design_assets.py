#!/usr/bin/env python3
# Copyright (c) 2026 NovaTerra Ventures LLC
# SPDX-License-Identifier: MIT
"""Generates Artery's visual identity assets: logos, app icons, menu-bar
template, and the 24-icon set. SVG sources live in docs/logo and docs/icons;
PNG renders are produced by scripts/svg2png.swift."""
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LOGO = os.path.join(ROOT, "docs", "logo")
ICON_DIR = os.path.join(ROOT, "docs", "icons")
os.makedirs(LOGO, exist_ok=True)
os.makedirs(ICON_DIR, exist_ok=True)

# ---------------------------------------------------------------- marks ----

# Artery: an open vessel (ring with a gap), a pulse flowing through its lumen
# and out the opening, and the agent as a gold droplet leaving the vessel.
ARTERY_BODY = """  <path d="M50.4 40.24 A22 22 0 1 1 50.4 23.76" stroke="url(#vessel)" stroke-width="6" stroke-linecap="round"/>
  <path d="M13 32 H22 L26.5 21 L32 44 L36.5 29 H44 C47 29 48.4 24.6 50.4 21.2" stroke="{pulse}" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M55.2 7.2 C55.2 7.2 60.6 13.6 60.6 17.2 A5.4 5.4 0 0 1 49.8 17.2 C49.8 13.6 55.2 7.2 55.2 7.2 Z" fill="url(#agent)"/>"""

ARTERY_DEFS_DARK = """    <linearGradient id="vessel" x1="10" y1="8" x2="56" y2="58" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#FF8A9E"/><stop offset="0.5" stop-color="#FF3B5C"/><stop offset="1" stop-color="#A3132F"/>
    </linearGradient>
    <linearGradient id="agent" x1="50" y1="7" x2="61" y2="23" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#FFE3A6"/><stop offset="1" stop-color="#F2B84B"/>
    </linearGradient>"""

ARTERY_DEFS_LIGHT = """    <linearGradient id="vessel" x1="10" y1="8" x2="56" y2="58" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#E2355A"/><stop offset="0.55" stop-color="#C9183E"/><stop offset="1" stop-color="#7C0E26"/>
    </linearGradient>
    <linearGradient id="agent" x1="50" y1="7" x2="61" y2="23" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#E0A02E"/><stop offset="1" stop-color="#A8690A"/>
    </linearGradient>"""

ARTERY_DARK = f"""<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64" fill="none" role="img" aria-label="Artery">
  <defs>
{ARTERY_DEFS_DARK}
  </defs>
{ARTERY_BODY.format(pulse="#F4EFEA")}
</svg>
"""

ARTERY_LIGHT = f"""<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64" fill="none" role="img" aria-label="Artery">
  <defs>
{ARTERY_DEFS_LIGHT}
  </defs>
{ARTERY_BODY.format(pulse="#1B1417")}
</svg>
"""

# Blood: the agentic surface — a droplet whose lumen carries the hash-chained
# journal: three nodes strung on a vein, each linked to the last.
BLOOD_BODY = """  <path d="M32 5.5 C32 5.5 51 25.2 51 38.4 A19 19 0 0 1 13 38.4 C13 25.2 32 5.5 32 5.5 Z" stroke="url(#bdrop)" stroke-width="4.6" stroke-linejoin="round"/>
  <path d="M32 20 V37 M24 44 L29.2 39.2 M34.8 39.2 L40 44" stroke="{vein}" stroke-width="2.6" stroke-linecap="round"/>
  <circle cx="32" cy="17.4" r="2.9" fill="{node}"/>
  <circle cx="32" cy="41" r="3.3" fill="{node}"/>
  <circle cx="21.2" cy="46.6" r="2.9" fill="{node}"/>
  <circle cx="42.8" cy="46.6" r="2.9" fill="{node}"/>"""

BLOOD_DEFS_DARK = """    <linearGradient id="bdrop" x1="14" y1="8" x2="50" y2="58" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#FF8A9E"/><stop offset="0.55" stop-color="#FF3B5C"/><stop offset="1" stop-color="#8F1129"/>
    </linearGradient>"""
BLOOD_DEFS_LIGHT = """    <linearGradient id="bdrop" x1="14" y1="8" x2="50" y2="58" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#E2355A"/><stop offset="0.55" stop-color="#C9183E"/><stop offset="1" stop-color="#7C0E26"/>
    </linearGradient>"""

BLOOD_DARK = f"""<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64" fill="none" role="img" aria-label="Blood">
  <defs>
{BLOOD_DEFS_DARK}
  </defs>
{BLOOD_BODY.format(vein="#F9D9B0", node="#F2B84B")}
</svg>
"""
BLOOD_LIGHT = f"""<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64" fill="none" role="img" aria-label="Blood">
  <defs>
{BLOOD_DEFS_LIGHT}
  </defs>
{BLOOD_BODY.format(vein="#7C0E26", node="#C2841A")}
</svg>
"""

# Lockup: mark + wordmark + subtitle, 360×88.
def lockup(mark_inner, mark_defs, word, sub, ink, accent, width=420, height=88, mark_scale=1.0):
    m = 56 * mark_scale
    ty = (height - m) / 2
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}" fill="none" role="img" aria-label="{word}">
  <defs>
{mark_defs}
  </defs>
  <g transform="translate(8 {ty:.1f}) scale({mark_scale})">
{mark_inner}
  </g>
  <text x="{8 + m + 14:.1f}" y="{height / 2 - 4:.1f}" font-family="Helvetica Neue, Helvetica, Arial, sans-serif" font-size="34" font-weight="700" letter-spacing="-0.5" fill="{ink}">{word}</text>
  <text x="{8 + m + 15:.1f}" y="{height / 2 + 18:.1f}" font-family="Helvetica Neue, Helvetica, Arial, sans-serif" font-size="12.5" letter-spacing="1.4" fill="{accent}">{sub}</text>
</svg>
"""

ARTERY_LOCKUP_DARK = lockup(ARTERY_BODY.format(pulse="#F4EFEA"), ARTERY_DEFS_DARK, "Artery",
                            "BLOOD AGENT CONSOLE", "#F4EFEA", "#FF7A91")
ARTERY_LOCKUP_LIGHT = lockup(ARTERY_BODY.format(pulse="#1B1417"), ARTERY_DEFS_LIGHT, "Artery",
                             "BLOOD AGENT CONSOLE", "#1B1417", "#C9183E")
BLOOD_LOCKUP_DARK = lockup(BLOOD_BODY.format(vein="#F9D9B0", node="#F2B84B"), BLOOD_DEFS_DARK, "Blood",
                           "AGENT SURFACE", "#F4EFEA", "#FF7A91")
BLOOD_LOCKUP_LIGHT = lockup(BLOOD_BODY.format(vein="#7C0E26", node="#C2841A"), BLOOD_DEFS_LIGHT, "Blood",
                            "AGENT SURFACE", "#1B1417", "#C9183E")

# Menu-bar template: monochrome, 18×18, same vessel + pulse + agent, tuned
# heavier so it stays legible at 16–18 px.
TEMPLATE = """<svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="0 0 18 18" fill="none">
  <path d="M14.1 11.6 A6.1 6.1 0 1 1 14.1 6.4" stroke="#000" stroke-width="1.75" stroke-linecap="round"/>
  <path d="M3.4 9 H5.6 L6.9 5.9 L8.4 12.1 L9.6 8.1 H11.9 C12.7 8.1 13.1 7 14 5.6" stroke="#000" stroke-width="1.15" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M15.5 2 C15.5 2 17.3 4.1 17.3 5.3 A1.8 1.8 0 0 1 13.7 5.3 C13.7 4.1 15.5 2 15.5 2 Z" fill="#000"/>
</svg>
"""


def app_icon_svg(dark: bool) -> str:
    """1024 macOS icon: rounded square (824 inset, 185 radius) with the mark."""
    if dark:
        bg1, bg2 = "#241318", "#0A0708"
        edge = "#3A222B"
        glow = "#FF3B5C"
        defs_mark = ARTERY_DEFS_DARK
        body = ARTERY_BODY.format(pulse="#F6F0EC")
        halo = 0.30
    else:
        bg1, bg2 = "#FCF8F5", "#EAE0DC"
        edge = "#D3C3BE"
        glow = "#FF8A9E"
        defs_mark = ARTERY_DEFS_LIGHT
        body = ARTERY_BODY.format(pulse="#1B1417")
        halo = 0.18
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024" fill="none">
  <defs>
{defs_mark}
    <linearGradient id="bg" x1="0" y1="0" x2="1024" y2="1024" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="{bg1}"/><stop offset="1" stop-color="{bg2}"/>
    </linearGradient>
    <radialGradient id="halo" cx="0.30" cy="0.20" r="0.85">
      <stop offset="0" stop-color="{glow}" stop-opacity="{halo}"/><stop offset="0.65" stop-color="{glow}" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="sheen" x1="0" y1="92" x2="0" y2="932" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#FFFFFF" stop-opacity="{0.10 if dark else 0.55}"/><stop offset="0.45" stop-color="#FFFFFF" stop-opacity="0"/>
    </linearGradient>
  </defs>
  <rect x="100" y="100" width="824" height="824" rx="185" fill="url(#bg)"/>
  <rect x="100" y="100" width="824" height="824" rx="185" fill="url(#halo)"/>
  <rect x="100" y="100" width="824" height="824" rx="185" fill="url(#sheen)"/>
  <rect x="101.5" y="101.5" width="821" height="821" rx="183.5" stroke="{edge}" stroke-width="3"/>
  <g transform="translate(212 212) scale(9.375)">
{body}
  </g>
</svg>
"""


# ---------------------------------------------------------------- icons ----
# One set: 24×24 grid, 1.75 stroke, round caps and joins, currentColor.
ICON_NAMES = [
    "chat", "sessions", "runs", "tasks", "evals", "approvals", "tools", "models",
    "subagents", "schedules", "board", "channels", "memory", "config", "logs",
    "settings", "skills", "mcp", "sandboxes",
    "state-running", "state-done", "state-failed", "state-waiting", "state-timeout",
]

ICONS = {
    "chat": '<path d="M4 6.8A2.8 2.8 0 0 1 6.8 4h10.4A2.8 2.8 0 0 1 20 6.8v5.9a2.8 2.8 0 0 1-2.8 2.8h-6.3L6.5 19v-3.5h-.2A2.3 2.3 0 0 1 4 13.2z"/><path d="M8.2 8.6h7.6M8.2 11.4h4.8"/>',
    "sessions": '<path d="M4.6 12a7.4 7.4 0 1 0 2.2-5.3"/><path d="M4 4.2v3.4h3.4"/><path d="M12 8v4.2l2.8 1.8"/>',
    "runs": '<path d="M2.8 12h3.6l2.3-5.6 3.2 11.2L14.3 12h6.9"/>',
    "tasks": '<path d="M3.8 7.2l2 2 3.2-3.6"/><path d="M3.8 17l2 2 3.2-3.6"/><path d="M11.8 7.4h8.4M11.8 17.2h8.4"/>',
    "evals": '<circle cx="12" cy="9.6" r="5.6"/><path d="M9.6 9.6l1.7 1.7 3.2-3.4"/><path d="M8.7 14.6l-1 5.2 4.3-2.1 4.3 2.1-1-5.2"/>',
    "approvals": '<path d="M12 3.2l7 2.5v5.1c0 4.3-2.8 7.6-7 9.3-4.2-1.7-7-5-7-9.3V5.7z"/><path d="M9 11.6l2.1 2.1 4-4.2"/>',
    "tools": '<path d="M14.7 6.3a1 1 0 0 0 0 1.4l1.6 1.6a1 1 0 0 0 1.4 0l3.1-3.1a5.5 5.5 0 0 1-7.4 7.4l-6.9 6.9a2.1 2.1 0 0 1-3-3l6.9-6.9a5.5 5.5 0 0 1 7.4-7.4z"/>',
    "models": '<rect x="7" y="7" width="10" height="10" rx="2.2"/><rect x="10.2" y="10.2" width="3.6" height="3.6" rx="0.6"/><path d="M9.6 3v4M14.4 3v4M9.6 17v4M14.4 17v4M3 9.6h4M3 14.4h4M17 9.6h4M17 14.4h4"/>',
    "subagents": '<circle cx="12" cy="5.2" r="2.3"/><circle cx="5.6" cy="18" r="2.3"/><circle cx="18.4" cy="18" r="2.3"/><path d="M10.9 7.1l-3.9 8.8M13.1 7.1l3.9 8.8"/>',
    "schedules": '<rect x="3.6" y="5.2" width="16.8" height="14.8" rx="2.6"/><path d="M3.6 9.6h16.8M8 3.2v4M16 3.2v4"/><path d="M12 12.4v3l2.2 1.4"/>',
    "board": '<rect x="3.6" y="4" width="7" height="16" rx="2"/><rect x="13.4" y="4" width="7" height="9" rx="2"/><path d="M13.4 17.4h7"/>',
    "channels": '<circle cx="12" cy="12" r="1.9"/><path d="M7.9 7.9a5.8 5.8 0 0 0 0 8.2M16.1 16.1a5.8 5.8 0 0 0 0-8.2M4.9 19.1a10 10 0 0 1 0-14.2M19.1 4.9a10 10 0 0 1 0 14.2"/>',
    "memory": '<path d="M6.4 4.6A1.6 1.6 0 0 1 8 3h8a1.6 1.6 0 0 1 1.6 1.6V21L12 17.1 6.4 21z"/><path d="M9.2 8.2h5.6"/><circle cx="12" cy="12" r="1.5" fill="currentColor" stroke="none"/>',
    "config": '<path d="M4 6.4h15.6M4 12h15.6M4 17.6h15.6"/><circle cx="15.2" cy="6.4" r="2.3"/><circle cx="8.4" cy="12" r="2.3"/><circle cx="12.6" cy="17.6" r="2.3"/>',
    "logs": '<rect x="4" y="4" width="16" height="16" rx="3"/><path d="M8.2 9h7.6M8.2 12.4h7.6M8.2 15.8h4.4"/>',
    "settings": '<circle cx="12" cy="12" r="3.1"/><circle cx="12" cy="12" r="6.6"/><path d="M12 2.9v2.6M12 18.5v2.6M2.9 12h2.6M18.5 12h2.6M5.6 5.6l1.8 1.8M16.6 16.6l1.8 1.8M18.4 5.6l-1.8 1.8M7.4 16.6l-1.8 1.8"/>',
    "skills": '<path d="M5.4 5.6A2.4 2.4 0 0 1 7.8 3.2H19v14.6H7.8a2.4 2.4 0 0 0-2.4 2.4z"/><path d="M5.4 20.2a2.4 2.4 0 0 1 2.4-2.4H19v2.4z"/><path d="M9.4 7.6h5.6"/>',
    "mcp": '<path d="M9 3v5M15 3v5"/><path d="M7 8h10v3.2a5 5 0 0 1-10 0z"/><path d="M12 16.2V21"/>',
    "sandboxes": '<path d="M12 3.2l7.8 4.3v8.6L12 20.4l-7.8-4.3V7.5z"/><path d="M12 12l7.8-4.3M12 12L4.2 7.7M12 12v8.4"/>',
    "state-running": '<circle cx="12" cy="12" r="8.4"/><path d="M10 8.7l5 3.3-5 3.3z"/>',
    "state-done": '<circle cx="12" cy="12" r="8.4"/><path d="M8 12.4l2.7 2.7 5.3-5.6"/>',
    "state-failed": '<circle cx="12" cy="12" r="8.4"/><path d="M9 9l6 6M15 9l-6 6"/>',
    "state-waiting": '<circle cx="12" cy="12" r="8.4"/><path d="M9.4 8.8h5.2M9.4 15.2h5.2M9.4 8.8a2.6 2.6 0 0 0 5.2 0M9.4 15.2a2.6 2.6 0 0 1 5.2 0"/>',
    "state-timeout": '<circle cx="12" cy="12.4" r="8"/><path d="M12 7.8v4.6l3 1.9"/><path d="M9.4 2.8h5.2"/>',
}


def icon_svg(name: str) -> str:
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" '
        f'fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" '
        f'stroke-linejoin="round" role="img" aria-label="{name}">{ICONS[name]}</svg>\n'
    )


def write(path: str, text: str) -> None:
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def banner_svg(version: str) -> str:
    """1200×300 docs/site banner: the mark, the wordmark, the tagline."""
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="300" viewBox="0 0 1200 300" fill="none" role="img" aria-label="Artery — Blood agent console">
  <defs>
{ARTERY_DEFS_DARK}
    <radialGradient id="bglow" cx="0.16" cy="0.45" r="0.55">
      <stop offset="0" stop-color="#FF3B5C" stop-opacity="0.26"/><stop offset="1" stop-color="#FF3B5C" stop-opacity="0"/>
    </radialGradient>
  </defs>
  <rect width="1200" height="300" fill="#120A0D"/>
  <rect width="1200" height="300" fill="url(#bglow)"/>
  <rect x="0.5" y="0.5" width="1199" height="299" stroke="#2E1A22"/>
  <g transform="translate(62 76) scale(2.3)">
{ARTERY_BODY.format(pulse="#F4EFEA")}
  </g>
  <text x="238" y="140" font-family="Helvetica Neue, Helvetica, Arial, sans-serif" font-size="62" font-weight="700" letter-spacing="-1.5" fill="#F6F0EC">Artery</text>
  <text x="240" y="186" font-family="Helvetica Neue, Helvetica, Arial, sans-serif" font-size="22" fill="#F0A7B3">Blood agent console for macOS — SwiftUI over trail, cascade, assay, ligand, blast</text>
  <text x="240" y="230" font-family="Menlo, monospace" font-size="15" fill="#9A7A80">v{version} · MIT © NovaTerra Ventures LLC</text>
</svg>
"""


def main() -> None:
    write(os.path.join(LOGO, "artery-mark.svg"), ARTERY_DARK)
    write(os.path.join(LOGO, "artery-mark-light.svg"), ARTERY_LIGHT)
    write(os.path.join(LOGO, "artery-lockup.svg"), ARTERY_LOCKUP_DARK)
    write(os.path.join(LOGO, "artery-lockup-light.svg"), ARTERY_LOCKUP_LIGHT)
    write(os.path.join(LOGO, "blood-mark.svg"), BLOOD_DARK)
    write(os.path.join(LOGO, "blood-mark-light.svg"), BLOOD_LIGHT)
    write(os.path.join(LOGO, "blood-lockup.svg"), BLOOD_LOCKUP_DARK)
    write(os.path.join(LOGO, "blood-lockup-light.svg"), BLOOD_LOCKUP_LIGHT)
    write(os.path.join(LOGO, "menubar-template.svg"), TEMPLATE)
    write(os.path.join(ROOT, "docs", "icon_dark.svg"), app_icon_svg(True))
    write(os.path.join(ROOT, "docs", "icon_light.svg"), app_icon_svg(False))
    # Site-compatible copies (build.py copies docs/logo.svg | docs/banner.svg).
    write(os.path.join(ROOT, "docs", "logo.svg"), ARTERY_LOCKUP_DARK)
    version = open(os.path.join(ROOT, "VERSION")).read().strip() if os.path.exists(os.path.join(ROOT, "VERSION")) else "0.4.0"
    write(os.path.join(ROOT, "docs", "banner.svg"), banner_svg(version))
    for name in ICON_NAMES:
        write(os.path.join(ICON_DIR, name + ".svg"), icon_svg(name))
    print(f"wrote {len(ICON_NAMES)} icons + 8 marks + 2 app icons")


if __name__ == "__main__":
    main()
