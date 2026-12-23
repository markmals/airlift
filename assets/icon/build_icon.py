# /// script
# requires-python = ">=3.12"
# dependencies = []
# ///
"""Builds apps/apple/Resources/Airlift.icon: gold aviator's wings around a play badge.

Uses the icon kit from the designing-liquid-glass-app-icons skill. Run with `mise run icon`.
"""

import sys
from pathlib import Path

sys.path.insert(0, "/Users/orion/.omp/agent/skills/designing-liquid-glass-app-icons/scripts")
from assemble import build, chromatic_shadow
from iconkit import by_appearance, gradient
from shapes import circle, path, svg

ROOT = Path(__file__).resolve().parents[2]
CENTER = (512, 512)
FEATHER_TOP = 440
FEATHER_ROOT_X = 420  # hidden under the badge
GOLD = gradient("#FFE08A", "#E3A23A")


def feather(index: int) -> str:
    """One left-wing feather as path data; index 0 is the top, longest feather."""
    height = 56 - index * 5
    root_top = FEATHER_TOP + index * 58
    tip_x = 64 + index * 74
    tip_y = FEATHER_TOP - 64 + index * 67
    return (
        f"M{FEATHER_ROOT_X},{root_top} "
        f"L{tip_x + 40:.1f},{tip_y:.1f} "
        f"Q{tip_x - 8:.1f},{tip_y + 2:.1f} {tip_x + 18:.1f},{tip_y + 32:.1f} "
        f"Q{(tip_x + FEATHER_ROOT_X) / 2:.1f},{(tip_y + root_top + height) / 2 + 26:.1f} "
        f"{FEATHER_ROOT_X},{root_top + height} Z"
    )


def feather_layers() -> list[dict]:
    layers = []
    for index in range(4):
        shape = feather(index)
        mirrored = f'<g transform="translate(1024 0) scale(-1 1)">{path(shape, "#000")}</g>'
        layers.append({"name": f"Left feather {index + 1}", "svg": svg(path(shape, "#000"))})
        layers.append({"name": f"Right feather {index + 1}", "svg": svg(mirrored)})
    for layer in layers:
        layer["fill"] = by_appearance(GOLD, tinted="system-light")
    return layers


rim = svg(
    path(
        "M512,362 a150,150 0 1,0 0.1,0 Z M512,384 a128,128 0 1,1 -0.1,0 Z",
        "#000",
        'fill-rule="evenodd"',
    )
)
cx, cy = 526, 512  # nudged right so the triangle looks centred in the disc
play = svg(path(f"M{cx - 46},{cy - 72} L{cx - 46},{cy + 72} L{cx + 78},{cy} Z", "#000"))

build(
    {
        # No Dark value: Dark shows the system's own dark background.
        "background": gradient("#26407A", "#101C3D"),
        "watch_scale": 0.84,
        "groups": [
            {
                "name": "Play",
                "specular": "outside",
                "blur-material": 0.05,
                "shadow": chromatic_shadow(0.5),
                "layers": [{"name": "Play", "svg": play, "fill": gradient("#5AA2FF", "#2557E8")}],
            },
            {
                "name": "Badge",
                "lighting": "individual",
                "specular": "outside",
                "blur-material": 0.05,
                "shadow": by_appearance(
                    {"kind": "neutral", "opacity": 0.5}, dark={"kind": "neutral", "opacity": 0.35}
                ),
                "layers": [
                    {
                        "name": "Rim",
                        "svg": rim,
                        "fill": by_appearance(gradient("#FFE08A", "#D8932C"), tinted="system-light"),
                    },
                    {
                        "name": "Disc",
                        "svg": svg(circle(*CENTER, 144, "#000")),
                        "fill": by_appearance(
                            gradient("#FFFFFF", "#DDE5F2"), dark=gradient("#E9EEF7", "#B9C5DA")
                        ),
                    },
                ],
            },
            {
                "name": "Wings",
                "lighting": "individual",
                "specular": "outside",
                "blur-material": 0.05,
                "shadow": chromatic_shadow(0.45),
                "layers": feather_layers(),
            },
        ],
    },
    ROOT / "apps" / "apple" / "Resources" / "Airlift.icon",
)
print("built apps/apple/Resources/Airlift.icon")
