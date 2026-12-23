# /// script
# requires-python = ">=3.12"
# dependencies = []
# ///
"""Builds apps/apple/Resources/Airlift.icon: an orange helicopter airlifting a screen on a sling.

Uses the icon kit from the designing-liquid-glass-app-icons skill. Run with `mise run icon`.
"""

import sys
from pathlib import Path

sys.path.insert(0, "/Users/orion/.omp/agent/skills/designing-liquid-glass-app-icons/scripts")
from assemble import build, chromatic_shadow
from iconkit import by_appearance, gradient, solid
from shapes import path, rect, svg

ROOT = Path(__file__).resolve().parents[2]
SCREEN_X, SCREEN_Y, SCREEN_W, SCREEN_H = 316, 604, 392, 264
BEZEL = 20
HOOK = (512, 540)
NAVY = "#1E2536"
TINTED_SHADE = solid("#4A5A78")  # keeps the window and display distinct when Tinted and Clear turn the rest white
NEUTRAL_SHADOW = by_appearance({"kind": "neutral", "opacity": 0.5}, dark={"kind": "neutral", "opacity": 0.35})
FRAME_FILL = by_appearance(solid(NAVY), dark=solid("#C7D2E6"), tinted="system-light")


def line(x1, y1, x2, y2, width) -> str:
    return f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="#000" stroke-width="{width}" stroke-linecap="round"/>'


def scaled_helicopter(*elements: str) -> str:
    """The fuselage, tail and skids are drawn small and enlarged about the rotor mast; the rotor keeps its span."""
    return f'<g transform="translate(512 330) scale(1.15) translate(-512 -330)">{"".join(elements)}</g>'


def play(cx: float, cy: float, height: float) -> str:
    width = height * 0.88
    left = cx - width * 0.42
    return path(f"M{left:.1f},{cy - height / 2:.1f} L{left:.1f},{cy + height / 2:.1f} L{left + width:.1f},{cy:.1f} Z")


def screen_group() -> dict:
    return {
        "name": "Screen",
        "specular": "outside",
        "blur-material": 0.05,
        "shadow": NEUTRAL_SHADOW,
        "layers": [
            {
                "name": "Play",
                "svg": svg(play(SCREEN_X + SCREEN_W / 2, SCREEN_Y + SCREEN_H / 2, SCREEN_H * 0.42)),
                "fill": by_appearance(solid("#FFFFFF"), dark=solid("#F2F5FA"), tinted="system-light"),
            },
            {
                "name": "Display",
                "svg": svg(rect(SCREEN_X + BEZEL, SCREEN_Y + BEZEL, SCREEN_W - 2 * BEZEL, SCREEN_H - 2 * BEZEL, 24)),
                "fill": by_appearance(gradient("#5A9BFF", "#2A55D9"), tinted=TINTED_SHADE),
            },
            {
                "name": "Body",
                "svg": svg(rect(SCREEN_X, SCREEN_Y, SCREEN_W, SCREEN_H, 40)),
                "fill": by_appearance(solid(NAVY), dark=solid("#3A4257")),
            },
        ],
    }


def helicopter_group() -> dict:
    orange = by_appearance(gradient("#FF9A5C", "#F2542D"), tinted="system-light")
    cabin = path(
        "M276,350 C276,270 356,250 446,250 L576,250 Q626,250 626,300 L626,380 Q626,420 576,420 "
        "L356,420 C306,420 276,400 276,350 Z"
    )
    tail = [
        path("M596,300 L840,318 L840,344 L596,386 Z"),
        path("M814,336 L846,256 L872,256 L862,348 Z"),
    ]
    return {
        "name": "Helicopter",
        "lighting": "individual",
        "specular": "outside",
        "blur-material": 0.05,
        "shadow": chromatic_shadow(0.5),
        "layers": [
            {
                "name": "Window",
                "svg": svg(scaled_helicopter(path("M296,342 C298,292 348,274 408,274 L428,274 L428,342 Z"))),
                "fill": by_appearance(
                    gradient("#E4F4FF", "#9FD3FF"), dark=gradient("#CFE6F7", "#86B9E0"), tinted=TINTED_SHADE
                ),
            },
            {"name": "Cabin", "svg": svg(scaled_helicopter(cabin, rect(426, 216, 150, 44, 18))), "fill": orange},
            {"name": "Tail", "svg": svg(scaled_helicopter(*tail)), "fill": orange},
        ],
    }


def frame_group() -> dict:
    skid = path(
        "M286,462 L656,462 Q676,462 682,446 L692,446 Q686,480 656,480 L286,480 Q276,480 276,471 Q276,462 286,462 Z"
    )
    return {
        "name": "Frame",
        "specular": "outside",
        "blur-material": 0.05,
        "shadow": NEUTRAL_SHADOW,
        "layers": [
            {
                "name": "Rotors and skids",
                "svg": svg(
                    rect(122, 164, 780, 24, 12),
                    rect(503, 176, 18, 40),
                    scaled_helicopter(
                        line(848, 258, 848, 342, 11),
                        line(806, 300, 890, 300, 11),
                        line(376, 418, 358, 468, 13),
                        line(556, 418, 576, 468, 13),
                        skid,
                    ),
                ),
                "fill": FRAME_FILL,
            }
        ],
    }


def sling_group() -> dict:
    corners = [(SCREEN_X + 36, SCREEN_Y + 10), (SCREEN_X + SCREEN_W - 36, SCREEN_Y + 10)]
    lines = [line(512, 432, *HOOK, 12), *(line(*HOOK, x, y, 12) for x, y in corners)]
    return {"name": "Sling", "opacity": 0.92, "layers": [{"name": "Sling", "svg": svg(*lines), "fill": FRAME_FILL}]}


build(
    {
        # No Dark value: Dark shows the system's own dark background.
        "background": gradient("#8FD3FF", "#3A93EE"),
        "watch_scale": 0.84,
        "groups": [screen_group(), helicopter_group(), frame_group(), sling_group()],
    },
    ROOT / "apps" / "apple" / "Resources" / "Airlift.icon",
)
print("built apps/apple/Resources/Airlift.icon")
