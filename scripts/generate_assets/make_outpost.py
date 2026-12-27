"""Bake the layered starport atlas. All geometry uses integral native pixels."""
from math import cos, pi, sin

import numpy as np
from PIL import Image, ImageDraw

from hull_art import write
from make_backdrops import DEST, X, Y, glow, light, noise, planet, sat, stars

INK, VOID, BASE, STEEL, SLATE = "#080e24", "#131d39", "#233456", "#354f76", "#5578a5"
COOL, SILVER, TOP, WHITE = "#749cc6", "#a9c9df", "#daeaf2", "#f6fffa"
RUST, RED, ORANGE, AMBER = "#803448", "#dc5433", "#ff8b35", "#ffdd78"
SEA, SKY, ICE, TEAL = "#176198", "#28b4ed", "#98ffff", "#49f9da"


class Pixel:
    def __init__(self, width, height):
        self.image = Image.new("RGBA", (width, height))
        self.p = ImageDraw.Draw(self.image)

    def rect(self, color, x, y, w, h):
        self.p.rectangle((x, y, x+w-1, y+h-1), color)

    def line(self, color, *points, width=1):
        self.p.line(points, color, width)

    def poly(self, color, *points):
        self.p.polygon(points, color)

    def oval(self, color, x, y, rx, ry):
        self.p.ellipse((x-rx, y-ry, x+rx, y+ry), color)

    def drum(self, x, y, rx, ry, h, roof=SILVER, wall=STEEL, edge=COOL):
        """Elliptical top, shaded ribs, hard shadow and sunlight on the western rim."""
        for i in range(h, -1, -1):
            self.oval(INK, x, y+i, rx+1, ry+1)
        for i in range(h, 0, -1):
            self.oval(wall, x, y+i, rx, ry)
        for a, b, color in [(-.98, -.92, BASE), (-.88, -.82, edge), (-.76, -.57, edge),
                            (-.41, -.38, edge), (.42, .45, BASE), (.64, 1, BASE), (.87, .94, VOID)]:
            for dx in range(round(a*rx), round(b*rx)):
                dy = round(ry*(1-(dx/rx)**2)**.5)
                self.line(color, (x+dx, y+dy), (x+dx, y+dy+h-1))
        self.oval(roof, x, y, rx, ry)
        self.p.arc((x-rx, y-ry, x+rx, y+ry), 118, 290, WHITE if roof != BASE else SLATE)

    def lights(self, x, y, rx, ry, color, step=5, h=2):
        for dx in range(-rx+3, rx-1, step):
            dy = round(ry * (1 - (dx / rx)**2)**.5)
            self.rect(VOID, x+dx-1, y+dy, 4, h+2)
            self.rect(color if (dx+rx) % 4 else SKY, x+dx, y+dy+1, 2, h)

    def box(self, x, y, w, d, h, roof=SILVER, wall=STEEL, side=BASE):
        """Cut-corner cargo and factory volumes with a 2:1 isometric projection."""
        a, b, c, e = (x-w, y), (x, y-d), (x+w, y), (x, y+d)
        self.poly(INK, (x-w-1, y), (x, y-d-1), (x+w+1, y), (x+w+1, y+h),
                  (x, y+d+h+1), (x-w-1, y+h))
        self.poly(wall, a, e, (x, y+d+h), (x-w, y+h))
        self.poly(side, e, c, (x+w, y+h), (x, y+d+h))
        self.poly(roof, a, b, c, e)
        self.line(WHITE if roof != BASE else SLATE, e, a, b)
        self.line(COOL, c, e)

    def antenna(self, x, y, h, color=ORANGE):
        self.line(INK, (x, y), (x, y-h), width=3)
        self.line(SILVER, (x, y), (x, y-h))
        self.rect(STEEL, x-2, y-6, 5, 7)
        self.rect(TOP, x-2, y-6, 2, 6)
        self.rect(INK, x-2, y-h-2, 5, 5)
        self.rect(color, x-1, y-h-1, 3, 3)
        self.rect(WHITE, x, y-h, 1, 1)

    def brace(self, a, b, width):
        x, y = a
        u, v = b
        for offset, color, size in [(5, INK, width+5), (4, BASE, width+2), (0, INK, width+3),
                                     (0, STEEL, width), (-2, COOL, width-3), (-3, SILVER, 2)]:
            self.line(color, (x, y+offset), (u, v+offset), width=size)
        n = max(abs(u-x), abs(v-y)) // 8
        for i in range(1, n):
            cx, cy = x+(u-x)*i//n, y+(v-y)*i//n
            self.rect(VOID, cx-2, cy-2, 5, 5)
            self.rect(ORANGE if i % 3 else ICE, cx-1, cy-1, 3, 2)

    def panel(self, x, y, direction):
        def uv(col, row):
            return x + direction * (col*2 + row), y + col - row*2

        self.poly(VOID, uv(0, 0), uv(27, 0), uv(27, 14), uv(0, 14))
        for col in range(1, 26, 4):
            for row in range(1, 13, 3):
                shade = ("#355fa0", "#304b94", "#476ab8", "#414797")[(col//4+row//3) % 4]
                self.poly(shade, uv(col, row), uv(col+3, row), uv(col+3, row+2), uv(col, row+2))
                self.line("#7198e5", uv(col, row+2), uv(col+3, row+2))
        for col in (0, 13, 27):
            self.line(SLATE, uv(col, 0), uv(col, 14))
        self.line(SILVER, uv(0, 0), uv(0, 14), uv(27, 14))


def hub():
    p = Pixel(400, 236)
    for side in (-1, 1):
        p.brace((200, 95), (200 + 84*side, 55), 10)
        p.panel(200 + 69*side, 53, side)
        p.panel(200 + 76*side, 97, side)
        p.brace((200, 102), (200 + 126*side, 123), 18)
        p.line(INK, (200, 124), (200+76*side, 166), (200+111*side, 135), width=4)
        p.line(SLATE, (200, 123), (200+76*side, 165), (200+111*side, 134))
        p.brace((200, 182), (200 + 118*side, 133), 10)
    p.brace((200, 109), (200, 185), 24)
    p.drum(200, 121, 34, 12, 16, STEEL, BASE)
    p.lights(200, 128, 33, 12, AMBER, 4)
    p.drum(200, 106, 55, 21, 15, STEEL, VOID)
    p.lights(200, 114, 54, 21, SKY)
    p.drum(200, 100, 68, 26, 11, TOP, STEEL)
    p.lights(200, 102, 67, 26, ICE, 4, 3)
    p.oval(STEEL, 200, 100, 60, 23)
    p.oval(VOID, 200, 100, 58, 21)
    # Separated outer pressure cells. Their corners follow two concentric ellipses.
    for i in range(24):
        a = pi*i/12
        b = a + pi/13

        def xy(t, r):
            return 200+round(cos(t)*r), 100+round(sin(t)*r*.39)

        if i in (3, 9, 15, 21):
            p.poly(ORANGE, xy(a, 67), xy(b, 67), xy(b, 53), xy(a, 53))
            p.line(AMBER, xy(a, 64), xy(b, 64), width=2)
        else:
            p.poly(SILVER if i % 3 else COOL, xy(a, 67), xy(b, 67), xy(b, 55), xy(a, 55))
            p.line(WHITE, xy(a, 67), xy(b, 67))
            p.line(STEEL, xy(a+.04, 58), xy(b-.04, 58))
        p.line(ICE, xy(a, 51), xy(b-.09, 51))
    for side in (-1, 1):
        x = 200 + side*40
        p.drum(x, 88, 11, 5, 15, TOP, SLATE)
        p.drum(x, 80, 7, 3, 7, ORANGE, RED)
        p.antenna(x, 81, 23, ICE)
        p.box(x-side*2, 114, 10, 4, 7, SILVER, SLATE)
    p.drum(200, 87, 35, 14, 16, SILVER, STEEL)
    p.lights(200, 93, 34, 14, AMBER)
    p.drum(200, 78, 30, 12, 12, TOP, SEA)
    p.lights(200, 80, 29, 12, ICE, 4, 4)
    p.drum(200, 68, 24, 10, 9, COOL, STEEL)
    p.drum(200, 63, 27, 10, 6, ORANGE, RUST)
    p.oval(AMBER, 200, 63, 22, 8)
    p.drum(200, 51, 19, 8, 13, WHITE, SEA)
    p.lights(200, 53, 18, 8, ICE, 4, 5)
    p.drum(200, 46, 21, 8, 5, TOP, COOL)
    p.drum(200, 36, 10, 4, 10, TOP, STEEL)
    p.antenna(199, 36, 29)
    p.antenna(205, 39, 19, ICE)
    p.antenna(190, 48, 17)
    p.box(200, 129, 16, 6, 12, TOP, SLATE)
    p.line(INK, (189, 135), (200, 139), (211, 135), width=4)
    p.line(ICE, (190, 135), (200, 139), (210, 135))
    return p.image


def base(p, tier, accent):
    p.drum(72, 91, 36, 13, 19, INK, BASE)
    p.lights(72, 101, 36, 13, accent, 6)
    p.drum(72, 86, 50, 18, 12, SILVER, STEEL)
    p.lights(72, 89, 49, 18, ICE, 5)
    p.oval(STEEL, 72, 86, 46, 16)
    p.oval(VOID, 72, 86, 40, 14)
    if tier >= 2:
        for x in (24, 120):
            p.drum(x, 82, 13, 5, 14, SILVER, SLATE)
            p.drum(x, 77, 9, 3, 6, accent, SEA)
            p.antenna(x, 75, 17)
    if tier >= 3:
        for x in (39, 105):
            p.box(x, 103, 14, 6, 9, TOP, SLATE)
            for j in range(3):
                p.line(accent, (x-6+j*5, 101+j*2), (x-3+j*5, 99+j*2), width=2)


def crystal(p, x, y, size):
    tip, left, right = (x-2, y-size*3), (x-size, y-size*2), (x+size, y-size*2)
    p.poly(SEA, left, tip, right, (x+size-2, y), (x-size+2, y))
    p.poly(SKY, tip, right, (x+1, y), (x-1, y-size*2))
    p.poly(ICE, left, tip, (x-1, y-size*2), (x, y))
    p.line(WHITE, left, tip, right)


def mine(tier):
    p = Pixel(144, 144)
    base(p, tier, SKY)
    if tier == 3:
        for x in (52, 91):
            p.drum(x, 55, 13, 5, 23, TOP, SLATE)
            p.antenna(x, 56, 18, ICE)
    p.box(80, 74, 24, 11, 12, BASE, SEA)
    for x, y, r in [(75, 72, 10), (92, 79, 7), (66, 80, 6), (83, 87, 6)]:
        crystal(p, x, y, r + (tier-1)*2)
    # Articulated overhead extraction arm.
    p.drum(45, 71, 11, 5, 17, ORANGE, RUST)
    for color, w in [(INK, 12), (RED, 9), (ORANGE, 6), (AMBER, 2)]:
        p.line(color, (44, 71), (35, 43), (54, 27), (81, 34), width=w)
    for x, y in [(35, 43), (54, 27), (81, 34)]:
        p.oval(INK, x, y, 6, 6)
        p.oval(SILVER, x, y, 4, 4)
        p.oval(BASE, x, y, 2, 2)
    p.line(WHITE, (81, 37), (81, 48))
    p.line(COOL, (76, 52), (76, 48), (81, 46), (86, 48), (86, 52), width=2)
    p.box(55, 91, 13, 5, 10, TOP, SLATE)
    p.line(ICE, (45, 95), (55, 99), width=2)
    return p.image


def forge(tier):
    p = Pixel(144, 144)
    base(p, tier, ORANGE)
    for x in (50, 94):
        h = 35 + 7*tier if x == 94 else 27 + 6*tier
        p.drum(x, 73-h, 9, 4, h, TOP, STEEL)
        for offset in (5, 14):
            p.drum(x, 73-h+offset, 10, 4, 4, ORANGE, RUST)
        p.oval(VOID, x, 73-h, 6, 3)
        p.oval(AMBER, x, 73-h, 4, 2)
    p.box(72, 65, 34, 15, 20, COOL, SLATE)
    p.drum(72, 55, 22, 9, 22, TOP, RUST)
    p.lights(72, 56, 21, 9, AMBER, 5, 8)
    p.drum(72, 49, 24, 9, 6, SILVER, SLATE)
    p.oval(VOID, 72, 49, 18, 6)
    p.oval(RED, 72, 49, 14, 5)
    p.oval(ORANGE, 72, 49, 11, 4)
    p.oval(AMBER, 72, 49, 6, 2)
    for i in range(3 + tier):
        x, y = 51 + i*8, 94 + min(i, 5-i)*3
        p.box(x, y, 6, 3, 7, AMBER, ORANGE, RED)
    return p.image


def dock(tier):
    p = Pixel(144, 144)
    base(p, tier, TEAL)
    p.box(72, 84, 63, 24, 10, SLATE, STEEL)
    p.box(72, 82, 57, 20, 2, VOID, BASE)
    for d in (-1, 1):
        p.line(TEAL, (72+d*45, 82), (72, 99), width=2)
        p.line(SLATE, (72+d*45, 82), (72, 65))
        for i in range(4):
            x, y = 72 + d*(16+i*7), 93 - 3*i
            p.line(WHITE, (x, y), (x+3*d, y+1))
        x = 72 + d*39
        p.box(x, 56, 11, 5, 24, TOP, COOL)
        p.box(x, 60, 12, 5, 5, ORANGE, RED, RUST)
        p.box(x, 51, 13, 6, 6, TOP, STEEL)
        if tier > 1:
            p.antenna(x, 51, 18, TEAL)
    if tier == 3:
        p.line(INK, (33, 51), (72, 36), (111, 51), width=7)
        p.line(SILVER, (33, 50), (72, 35), (111, 50), width=4)
        p.line(TEAL, (33, 52), (72, 37), (111, 52))
    for x, y in [(50, 80), (66, 72), (82, 84)]:
        p.box(x, y, 8, 4, 6, ORANGE, RED, RUST)
    return p.image


def freighter():
    p = Pixel(38, 22)
    p.poly(INK, (1, 9), (11, 3), (27, 4), (36, 11), (30, 16), (6, 15))
    p.poly(SILVER, (4, 9), (11, 4), (24, 5), (34, 11), (14, 11))
    p.poly(SLATE, (4, 9), (31, 11), (28, 15), (6, 14))
    for x in (10, 16, 22):
        p.rect(RUST, x, 7, 5, 6)
        p.rect(ORANGE, x, 7, 5, 4)
        p.rect(AMBER, x, 7, 5, 1)
    p.line(SEA, (26, 8), (30, 8), (33, 10), width=2)
    p.rect(ICE, 4, 10, 3, 3)
    p.poly(TOP, (7, 12), (18, 13), (11, 18), (6, 18))
    return p.image


def portrait(index):
    """Small crew portraits, coloured by specialty. Hair silhouettes remain distinct at 1x."""
    p = Pixel(28, 32)
    light_skin, shade = [(AMBER, "#c57758"), ("#f3b886", "#b0654a"), ("#bd795d", "#864954"),
                         ("#ffcfaf", "#d68c74"), ("#eab17a", "#ae624f"), ("#ffe3b9", "#c98163")][index]
    hair, shine = [(RUST, ORANGE), (BASE, SLATE), ("#543441", "#98605c"),
                   (COOL, WHITE), (SEA, TEAL), (RED, AMBER)][index]
    stripe = [ORANGE, SKY, TEAL, SKY, TEAL, ORANGE][index]
    p.poly(INK, (0, 31), (2, 25), (8, 22), (8, 19), (19, 19), (20, 22), (26, 25), (27, 31))
    p.poly(COOL, (1, 31), (3, 26), (9, 23), (14, 26), (19, 23), (25, 26), (26, 31))
    p.poly(BASE, (6, 31), (5, 27), (10, 25), (18, 25), (22, 27), (20, 31))
    p.line(stripe, (3, 27), (8, 26), (11, 29), (18, 29), (21, 26), (25, 27), width=2)
    p.rect(shade, 12, 21, 5, 5)
    p.poly(INK, (4, 9), (7, 5), (19, 4), (23, 9), (22, 18), (17, 23), (11, 23), (5, 18))
    p.poly(shade, (6, 10), (19, 7), (21, 10), (21, 17), (17, 22), (11, 22), (6, 17))
    p.poly(light_skin, (9, 11), (20, 8), (21, 17), (17, 20), (13, 20), (10, 17))
    p.rect(INK, 11, 13, 2, 3)
    p.rect(INK, 18, 13, 2, 3)
    p.rect(RUST, 14, 18, 3, 1)
    style = [
        [(3, 12), (4, 6), (8, 5), (6, 1), (14, 3), (20, 1), (24, 6), (22, 11),
         (18, 8), (11, 11), (13, 8), (8, 13), (8, 17)],
        [(4, 14), (2, 7), (7, 8), (6, 2), (12, 4), (16, 0), (23, 4), (23, 9),
         (12, 8), (9, 13), (9, 16)],
        [(4, 21), (1, 10), (6, 4), (13, 1), (22, 4), (25, 12), (23, 17), (20, 9),
         (14, 10), (10, 9), (8, 18)],
        [(2, 22), (4, 10), (7, 3), (18, 1), (24, 7), (23, 12), (18, 7), (15, 11),
         (10, 10), (9, 17), (10, 21)],
        [(3, 13), (5, 4), (11, 2), (20, 3), (23, 8), (19, 9), (12, 8), (7, 14)],
        [(3, 12), (4, 5), (12, 2), (22, 4), (23, 11), (18, 8), (16, 11),
         (14, 8), (9, 11), (8, 16)],
    ][index]
    p.line(INK, *style, style[0], width=3)
    p.poly(hair, *style)
    p.line(shine, (6, 8), (9, 5), (15, 4), (18, 5), width=2)
    if index == 1:
        p.rect(ORANGE, 7, 7, 15, 3)
        p.rect(ICE, 12, 7, 4, 2)
    if index in (2, 5):
        for x in (4, 22):
            p.oval(hair, x, 5, 4, 4)
            p.line(shine, (x-3, 5), (x-1, 2), (x+1, 2))
    if index == 4:
        p.poly(hair, (8, 16), (14, 20), (21, 17), (18, 23), (12, 23))
    if index in (0, 3, 4):
        p.rect(INK, 3, 11, 6, 8)
        p.rect(stripe, 4, 12, 3, 5)
        p.line(SILVER, (6, 17), (9, 20), (13, 20))
    return p.image


def resources():
    p = Pixel(100, 20)
    # Reactor crystal, raw ore, rolled plate, battery, cargo ship.
    p.poly(RUST, (9, 0), (18, 5), (18, 14), (9, 19), (1, 14), (1, 5))
    p.line(AMBER, (1, 14), (1, 5), (9, 0), (18, 5), width=2)
    p.poly(ORANGE, (9, 2), (16, 9), (9, 17), (3, 9))
    p.poly(WHITE, (9, 4), (13, 9), (9, 13), (6, 9))
    crystal(p, 32, 18, 6)
    crystal(p, 26, 18, 4)
    p.box(49, 9, 9, 4, 5, COOL, SLATE)
    p.box(49, 5, 9, 4, 4, TOP, COOL)
    p.line(SLATE, (46, 4), (51, 6), (55, 4))
    p.rect(TOP, 67, 0, 6, 2)
    p.rect(SEA, 63, 2, 14, 17)
    p.rect(TEAL, 64, 3, 12, 14)
    p.poly(VOID, (71, 3), (66, 11), (70, 11), (68, 16), (74, 8), (70, 8))
    p.image.paste(freighter().resize((20, 13), Image.Resampling.NEAREST), (80, 3))
    return p.image


def harbour_sky():
    # Use the same planet projection and grain as the title. Leave a dark band for crew names.
    warp = noise(781, X, Y, 73)
    cloud = noise(62, X+warp*36, Y+warp*15, 35)
    depth = sat(1 - np.abs(Y - X*.55 + warp*48 - 10)/145 + cloud*.38)
    sky = np.array([5, 9, 25]) + light(depth, [27, 34, 87])
    sky += light(sat(depth-.45+cloud*.4), [59, 23, 42])
    stars(sky, 140, .93)
    sky = planet(sky, 560, 1010, 765)
    sky += light(glow(np.hypot(X-56, Y-423), 57), [163, 67, 18])
    sky *= (.48 + .49 * sat((390-Y)/145))[..., None]
    Image.fromarray(np.clip(sky, 0, 255).astype("uint8")).save(DEST/"outpost.png", optimize=True)


def atlas():
    sheet = Image.new("RGBA", (432, 700))
    sheet.paste(hub())
    for row, draw in enumerate((mine, forge, dock)):
        for col in range(3):
            sheet.paste(draw(col+1), (144*col, 236+144*row))
    sheet.paste(freighter(), (0, 668))
    for i in range(6):
        sheet.paste(portrait(i), (40+i*28, 668))
    sheet.paste(resources(), (208, 668))
    write(sheet, "ui/outpost.png")


if __name__ == "__main__":
    atlas()
    harbour_sky()
