"""Draw pixel-art rounds, paired muzzle flares and wing drones. No runtime baking."""
from pathlib import Path

from PIL import Image, ImageDraw

DEST = Path(__file__).resolve().parents[2] / "assets" / "sprites" / "bullets"


def enemy():
    # The bright center is over the hit circle. The tapered portion points aft.
    image = Image.new("RGBA", (16, 32))
    pen = ImageDraw.Draw(image)
    pen.ellipse((0, 2, 15, 29), fill="#ffffff30")
    pen.polygon((3, 10, 5, 5, 10, 5, 12, 10, 12, 20, 8, 30, 3, 20), "#151515")
    pen.polygon((4, 10, 6, 6, 9, 6, 11, 10, 11, 19, 8, 26, 4, 19), "#c1c1c1")
    pen.ellipse((3, 6, 12, 19), fill="#ffffff")
    pen.rectangle((5, 12, 10, 18), fill="#ffffff")
    pen.line((7, 19, 8, 25), fill="#ffffff")
    return image


def direct(tier):
    # Collision stays at (8, 16). Extending only the rear keeps the nose honest.
    image = Image.new("RGBA", (16, 64))
    pen = ImageDraw.Draw(image)
    pen.ellipse((0, 2, 15, 30), fill="#49acff40")
    for y in range(18, 64):
        power = 1 - (y - 18) / 46
        pen.line((6, y, 9, y), fill=(76, 156, 255, round(189 * power**2)))
        pen.line((7, y, 8, y), fill=(129, 224, 255, round(225 * power)))
    width = tier + 2
    pen.polygon((7, 0, 8, 0, 8+width, 12, 8+width, 19, 8, 35, 7, 35,
                 7-width, 19, 7-width, 12), "#46bcff")
    pen.polygon((7, 3, 8, 3, 11, 13, 9, 22, 8, 28, 7, 28, 6, 22, 4, 13), "#ffffff")
    if tier >= 2:
        for x in (1, 14):
            pen.line((x, 15, x, 30), "#78e6ffac", width=2)
    if tier >= 3:
        pen.line((0, 10, 7, 16, 8, 16, 15, 10), "#eeffff", width=2)
    if tier == 4:
        pen.line((0, 19, 7, 25, 8, 25, 15, 19), "#bbfaff", width=2)
    return image


def muzzle():
    # Local origin is at the emitter, (16, 23), rather than the sprite center.
    image = Image.new("RGBA", (32, 32))
    p = ImageDraw.Draw(image)
    p.ellipse((4, 7, 27, 31), "#50a1ff24")
    p.ellipse((8, 11, 23, 28), "#48bfff52")
    p.polygon((15, 0, 17, 12, 24, 7, 20, 18, 31, 21, 19, 23,
               16, 29, 12, 23, 0, 21, 11, 18, 7, 9, 14, 14), "#50d4ffc0")
    p.polygon((16, 7, 18, 19, 26, 21, 17, 22, 16, 26, 13, 22,
               5, 21, 13, 19), "#faffff")
    p.line((10, 16, 15, 20, 23, 12), "#e7fbff")
    p.rectangle((5, 13, 6, 14), "#b2f5ff")
    p.rectangle((25, 17, 26, 18), "#74baff")
    return image


def seeker(pod=False):
    image = Image.new("RGBA", (14, 18))
    p = ImageDraw.Draw(image)
    for side in (1, -1):
        def plate(points, ink):
            p.polygon([(x if side == 1 else 13-x, y) for x, y in points], fill=ink)

        plate([(6, 0), (3, 6), (0, 10), (0, 15), (4, 14), (4, 16), (6, 16)], "#08162b")
        plate([(6, 2), (4, 7), (1, 11), (1, 14), (5, 12), (5, 14), (6, 14)], "#367fa8")
        plate([(6, 2), (5, 7), (2, 10), (2, 12), (5, 10), (6, 11)], "#f1ffff")
        if pod:
            plate([(1, 4), (3, 1), (3, 8), (1, 11)], "#85ccff")
            plate([(1, 5), (2, 4), (2, 6), (1, 7)], "#215997")
        else:
            plate([(4, 8), (0, 12), (0, 16), (3, 13)], "#7afade")
    p.rectangle((5, 7, 8, 11), "#133855")
    p.rectangle((6, 6, 7, 9), "#69ffce")
    p.rectangle((5, 14, 8, 15), "#bbfff0")
    return image


if __name__ == "__main__":
    DEST.mkdir(parents=True, exist_ok=True)
    enemy().save(DEST / "enemy.png")
    for level in range(1, 5):
        direct(level).save(DEST / f"player_lv{level}.png")
    muzzle().save(DEST / "muzzle.png")
    seeker().save(DEST / "seeker.png")
    seeker(pod=True).save(DEST / "seeker_pod.png")
