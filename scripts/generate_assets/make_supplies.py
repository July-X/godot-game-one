"""Small, upright pickup symbols. Keep transparent margins on the 32 px anchor."""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

DEST = Path(__file__).resolve().parents[2] / "assets/sprites/powerups"
INK = "#091429"
WHITE = "#fff9e6"


def symbol(kind):
    image = Image.new("RGBA", (32, 32))
    pen = ImageDraw.Draw(image)
    if kind == "heal":
        for offset, ink in [(1, "#107660"), (0, "#56ffac")]:
            pen.rectangle((13, 8+offset, 18, 22+offset), ink)
            pen.rectangle((8, 13+offset, 23, 17+offset), ink)
        pen.rectangle((15, 10, 16, 20), WHITE)
        pen.rectangle((10, 14, 21, 15), WHITE)
    elif kind == "spread":
        for side in [-1, 1]:
            pen.polygon([(16+side*x, y) for x, y in [(2,19), (4,12), (9,9), (8,14)]], "#2edab8")
            pen.line((16+side*4, 16, 16+side*8, 10), WHITE)
        pen.polygon((13, 11, 16, 6, 18, 11, 16, 19), "#7cffe2")
        pen.line((16, 8, 16, 15), WHITE)
        pen.rectangle((14, 21, 17, 23), "#23b5a1")
    elif kind == "speed":
        for y, blue in [(16, "#4882ff"), (8, "#82e6ff")]:
            pen.polygon((9, y+6, 15, y, 16, y, 22, y+6, 22, y+9,
                         16, y+5, 15, y+5, 9, y+9), blue)
            pen.line((10, y+6, 15, y+1, 16, y+1, 21, y+6), WHITE, width=2)
    elif kind == "power":
        pen.polygon((16, 7, 22, 7, 17, 14, 23, 14, 11, 25, 14, 18, 8, 18), "#ff7645")
        pen.polygon((16, 8, 20, 8, 15, 15, 20, 15, 14, 21, 16, 16, 11, 16), "#ffda72")
        pen.line((18, 8, 13, 15), WHITE)
    elif kind == "bomb":
        pen.ellipse((8, 11, 20, 23), "#c093ff")
        pen.ellipse((10, 13, 18, 21), "#52328a")
        pen.line((12, 15, 14, 14), WHITE, width=2)
        pen.line((17, 12, 20, 9), WHITE, width=2)
        pen.line((18, 9, 24, 9), "#ffa748")
        pen.line((21, 6, 21, 12), "#ffa748")
        pen.rectangle((20, 8, 22, 10), WHITE)
    elif kind == "core":
        pen.polygon((15, 6, 23, 14, 23, 17, 16, 25, 8, 17, 8, 14), "#ffad39")
        pen.polygon((15, 6, 23, 14, 15, 11, 8, 14), "#ffeda0")
        pen.polygon((15, 10, 20, 15, 16, 21, 11, 15), "#9c521a")
        pen.polygon((15, 11, 18, 15, 16, 19, 13, 15), WHITE)
        pen.line((9, 16, 14, 21), "#ffda72")
    edge = Image.new("RGBA", image.size, INK)
    edge.putalpha(image.getchannel("A").filter(ImageFilter.MaxFilter(3)))
    edge.alpha_composite(image)
    return edge


if __name__ == "__main__":
    DEST.mkdir(parents=True, exist_ok=True)
    for name in ("heal", "spread", "speed", "power", "bomb", "core"):
        symbol(name).save(DEST / f"{name}.png", optimize=True)
