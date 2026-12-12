"""Bake the 6 × 4 rupture atlas used for large hulls. No runtime random samples."""
from math import cos, sin, pi, tau
from pathlib import Path
from random import Random

import numpy as np
from PIL import Image, ImageDraw

DEST = Path(__file__).resolve().parents[2] / "assets/sprites/explosion/rupture.png"
SIZE, COLS, ROWS = 160, 6, 4
C = SIZE // 2
Y, X = np.mgrid[-C:C, -C:C] + 0.5
R = np.hypot(X, Y)
THETA = np.arctan2(Y, X)
# Cold, translucent shadow at the rim. Only the inner flame is opaque.
RAMP = np.array([
    [0, 0, 0, 0], [54, 35, 70, 95], [107, 48, 76, 170],
    [184, 56, 57, 221], [251, 92, 39, 255], [255, 155, 48, 255],
    [255, 214, 95, 255], [255, 245, 169, 255], [255, 255, 241, 255]
], dtype=np.uint8)


def ease(t):
    return 1 - (1 - t)**3


def plasma(t):
    # Split the central flash into curling jets. Each jet sheds smaller knots
    # that cool and separate as they travel, clearing the pickup area first.
    flare = np.maximum(0, 1 - R / (11 + 18*ease(t))) * max(0, 2.8 - 7*t)
    rng = Random(2119)
    for arm in range(11):
        a = tau*arm/11 + rng.uniform(-0.15, 0.15)
        length = rng.uniform(28, 59)
        bend = rng.uniform(-0.28, 0.28)
        for k in range(4):
            angle = a + bend*(t + 0.17*k) + rng.uniform(-0.14, 0.14)
            radius = length*ease(t)*(1 - 0.154*k)
            w = rng.uniform(9, 14)*max(0.02, 1 + 0.4*sin(t*pi*2) - t*(0.95 + 0.21*k))
            dx = X - cos(angle)*radius
            dy = Y - sin(angle)*radius
            heat = np.maximum(0, 1 - np.hypot(dx, dy) / w)
            flare = np.maximum(flare, heat*(1.28 - 1.17*t + k*0.025))
    detail = (np.sin(0.52*X + 5*t) * np.cos(0.47*Y - 8*t)
              + np.sin(THETA*21 - R*0.52 + 11*t)*0.7)
    heat = np.clip(flare*(1 + 0.25*detail), 0, 1)
    colors = RAMP[np.rint(heat*8).astype(int)].copy()
    # Thin hot haze wraps the expanding fire without washing out its shadows.
    glow = np.maximum(0, 1 - R/(28 + 36*ease(t))) * (1 - t) * 145
    bright = max(0, 1 - t/0.22)
    glow += np.maximum(0, 1 - abs(X)/76)**2 * np.exp(-abs(Y)/3) * 245 * bright
    glow = np.clip(glow, 0, 255)
    empty = (colors[:, :, 3] == 0) & (glow >= 1)
    colors[empty, :3] = (255, 94, 52)
    colors[empty, 3] = glow[empty]
    return Image.fromarray(colors)


def frame(t):
    image = plasma(t)
    draw = ImageDraw.Draw(image)
    rng = Random(81)
    # Broken wavefront precedes the ejecta. The gaps grow as the shell expands.
    for i in range(14):
        a = 360*i/14
        r = (14 + ease(t)*59) * rng.uniform(0.93, 1)
        alpha = round(192*max(0, 1 - t*1.5))
        if alpha:
            draw.arc((C-r, C-r, C+r, C+r), a, a + (1-t)*rng.uniform(10, 24),
                     fill=(255, 183, 106, alpha), width=1)
    # Ejecta use their own sequence, even after the ring has vanished.
    rng = Random(341)
    for i in range(62):
        a = i * 2.39996
        lag = rng.uniform(0, 0.39)
        age = (t-lag)/(1-lag)
        reach = rng.uniform(34, 78)
        length = rng.uniform(4, 21)
        drift = rng.uniform(-0.14, 0.14)
        if age < 0:
            continue

        def at(s):
            r = 7 + (reach-7)*ease(s)
            return (round(C + cos(a + drift*s)*r), round(C + sin(a + drift*s)*r))

        p = at(age)
        q = at(max(0, age - 0.006*length*(1-age)))
        alpha = round(255*min(1, 2*(1-age)))
        if i % 4 == 0:
            # Where the turn exposes metal, leave a fading copper edge.
            tilt = a + (5 if i % 8 else -5)*age
            dx, dy = round(2*cos(tilt)), round(2*sin(tilt))
            f = (p[0] + dx, p[1] + dy)
            b = (p[0] - dx, p[1] - dy)
            draw.line((b, f), fill=(127, 67, 75, alpha), width=3)
            draw.line((p, f), fill=(255, 163, 77, alpha))
        draw.line((q, p), fill=(255, 129, 50, alpha), width=1)
        draw.point(p, fill=(255, 239, 171, alpha))
    # One brief horizontal flare at ignition, then a negative space at the center.
    if t < 0.22:
        k = 1 - t/0.22
        for scale, ink in [(1, "#ffbd5b"), (0.76, "#fff2a6"), (0.59, "white")]:
            star = []
            for i in range(8):
                r = (73 if i % 4 == 0 else 35) if i % 2 == 0 else 8
                star.append((round(C + cos(i*pi/4)*r*k*scale), round(C + sin(i*pi/4)*r*k*scale)))
            draw.polygon(star, ink)
        draw.line((C-69*k, C, C+69*k, C), "white")
    return image


if __name__ == "__main__":
    DEST.parent.mkdir(parents=True, exist_ok=True)
    sheet = Image.new("RGBA", (SIZE*COLS, SIZE*ROWS))
    for index in range(COLS*ROWS):
        sheet.paste(frame(index/(COLS*ROWS)), (index % COLS * SIZE, index // COLS * SIZE))
    sheet.save(DEST, optimize=True)
