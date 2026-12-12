"""Bake five Rift Motherships, the elite and three unarmoured escort ships."""

from math import hypot

from PIL import Image

from hull_art import Hull, write

INK = "#0c0d20"
DARK = "#1d1a31"
GRAPHITE = "#343047"
STEEL = "#574b64"
SILVER = "#9993a4"
BRASS = "#895138"
GOLD = "#e5994d"
SUN = "#ffda8b"
IVORY = "#fff5cf"
HEAT = "#ff6235"
FLARE = "#ffc558"
# Wing leading point, trailing point and the two enamel shades.
RIFT = (
    (-5, 35, "#643148", "#b74f53"),     # broad swept shoulders
    (-24, 14, "#433968", "#9673bf"),    # open crescent
    (-41, -8, "#862841", "#e54d42"),    # forward-facing hooks
    (6, 42, "#234557", "#42999e"),      # forked tail
    (-31, 24, "#70422c", "#d28041"),    # three-pronged crown
)


def wing(h, variant):
    fore, aft, shadow, glaze = RIFT[variant-1]
    # The long segmented fins sit outside the hit circle. Keep their edges
    # distinct from the bright shoulder in the combat area.
    h.plate(INK, (12, -19), (32, -15), (48, fore+5), (61, fore), (58, aft-8),
            (43, aft), (36, 15), (22, 31), (11, 25))
    h.plate(GRAPHITE, (18, -16), (34, -12), (46, fore+9), (58, fore+4),
            (55, aft-8), (44, aft-3), (34, 9), (24, 20))
    h.plate(STEEL, (26, -14), (33, -12), (44, fore+7), (58, fore+4),
            (52, fore+13), (46, fore+16), (35, -4))
    h.seam(SUN, (24, -14), (32, -13), (45, fore+7), (59, fore+3))
    h.seam(DARK, (40, -3), (47, fore+11), (52, fore+9))
    h.plate(shadow, (34, 2), (46, fore+15), (59, fore+5), (54, aft-8), (45, aft-3))
    h.plate(glaze, (43, fore+18), (56, fore+10), (52, aft-10), (45, aft-6))
    h.plate(DARK, (45, aft-5), (52, fore+16), (58, fore+7), (53, aft-7))
    h.seam(GOLD, (41, 4), (45, aft-6), (54, aft-10))
    h.seam(SILVER, (47, fore+9), (58, fore+4), (55, aft-11))
    h.seam(GOLD, (56, fore+9), (54, aft-9), (50, aft-5))
    h.plate(STEEL, (41, fore+15), (47, fore+13), (51, aft-13), (46, aft-7))
    for i in (0, 3):
        h.seam(INK, (43+i, fore+15), (45+i, aft-13))
        h.seam(GOLD, (44+i, fore+16), (46+i, aft-13))
    # Broken gold rims pick out the oblique blades without filling the gap
    # between the shoulder and wing with the colour of an incoming bullet.
    h.seam(SUN, (48, fore+8), (58, fore+4), (57, fore+10))
    h.seam(IVORY, (51, fore+7), (56, fore+5))
    h.seam(SUN, (44, aft-4), (52, aft-9), (54, aft-15))
    h.seam(SILVER, (49, aft-5), (56, aft-10))
    if variant in (3, 5):
        h.plate(INK, (43, 2), (45, -28), (49, -36), (50, -7), (48, 4))
        h.plate(STEEL, (45, -3), (46, -27), (48, -32), (48, -8))
        h.seam(GOLD, (46, -5), (48, -31))
    if variant in (2, 4):
        h.plate(INK, (17, 21), (34, 7), (40, 18), (33, 42), (20, 33))
        h.plate(shadow, (23, 25), (34, 10), (38, 18), (33, 39))
        h.seam(SILVER, (34, 14), (36, 19), (33, 37))


def nacelle(h, variant):
    _, _, shadow, glaze = RIFT[variant-1]
    y = (35, 29, 24, 41, 32)[variant-1]
    h.plate(INK, (4, 4), (22, -6), (33, 10), (26, y-2), (15, y), (8, 28))
    h.plate(STEEL, (13, 6), (28, 4), (31, 10), (24, y-4), (16, y-3), (13, 22))
    h.plate(shadow, (18, 14), (29, 9), (24, y-6), (16, y-3))
    h.seam(glaze, (18, 17), (28, 11), (24, y-8))
    h.seam(GOLD, (11, 11), (14, 27), (18, 32))
    h.plate(DARK, (15, y-11), (25, y-14), (24, y-4), (16, y-2))
    h.seam(BRASS, (16, y-8), (24, y-11))
    h.seam(HEAT, (17, y-5), (23, y-7))
    h.seam(IVORY, (18, y-4), (22, y-5))


def barrel(h, x, y):
    # Armour around the paired sensor/weapon apertures.
    h.plate(INK, (x-6, y+4), (x-3, y-5), (x+3, y-5), (x+7, y+5),
            (x+6, 6), (x, 14), (x-6, 9))
    h.plate(STEEL, (x-4, y+3), (x-2, y-3), (x+2, y-3), (x+5, y+4),
            (x+4, 5), (x, 10), (x-3, 3))
    h.plate(SILVER, (x-3, y+5), (x+1, y+2), (x+4, y+8), (x+4, -1), (x-2, 6))
    h.plate(GRAPHITE, (x+1, y+8), (x+5, y+6), (x+5, 4), (x, 10))
    h.seam(GOLD, (x+3, y+3), (x+4, y+7), (x+4, -2), (x+1, 2))
    h.box(INK, x-3, y-2, 7, 7)
    h.box(HEAT, x-1, y, 3, 4)
    h.box(IVORY, x, y, 1, 3)
    for dy in (8, 11):
        h.seam(DARK, (x-3, y+dy+2), (x+1, y+dy))


def shoulder(h, variant):
    _, _, shadow, glaze = RIFT[variant-1]
    y = (-23, -29, -37, -16, -33)[variant-1]
    x = (14, 20, 24, 15, 17)[variant-1]
    h.plate(INK, (4, -17), (x, y-2), (29, -14), (31, 2), (25, 17),
            (13, 23), (4, 12))
    h.plate(shadow, (7, -15), (x, y), (27, -13), (29, 3), (22, 17), (14, 18))
    h.plate(glaze, (10, -14), (x, y+3), (26, -12), (18, -4), (12, 10))
    h.plate(SILVER, (8, -16), (x, y), (26, -13), (23, -15), (x, y+5))
    h.seam(IVORY, (8, -14), (x, y), (26, -13))
    h.seam(BRASS, (11, -13), (x, y+7), (26, -10), (28, 2))
    if variant in (2, 3, 5):
        h.plate(shadow, (13, -11), (x, y+9), (x-1, -13))
        h.seam(GOLD, (14, -14), (x, y+9))
        h.seam(SUN, (x-2, y+11), (x+1, y+13))
        h.seam(INK, (15, -18), (x, -13))
    h.plate(DARK, (16, -7), (23, -14), (22, -6), (19, -2))
    h.seam(SUN, (18, -7), (21, -10))
    h.plate(DARK, (11, 6), (27, -7), (30, 1), (23, 12), (18, 14), (13, 14))
    h.plate(STEEL, (17, 7), (28, -4), (27, 4), (21, 10))
    h.seam(GOLD, (15, 8), (28, -5))
    h.seam(SUN, (22, 1), (27, -4))
    for i in range(3):
        h.seam(INK, (20+i, 5+2*i), (25+i, 1+2*i))
    h.plate(BRASS, (16, 11), (18, 16), (27, 9), (23, 16), (17, 20))
    h.seam(SUN, (17, 12), (18, 16), (26, 10))
    h.seam(GOLD, (18, 21), (16, 25), (12, 19))


def spine(h, variant):
    # Forked prow framing a black launch channel.
    _, _, shadow, glaze = RIFT[variant-1]
    tip = (5, 8, 10, 1, 12)[variant-1]
    h.plate(INK, (0, -29), (tip, -44), (13, -28), (10, -12), (0, -7))
    h.plate(STEEL, (0, -27), (tip, -41), (11, -27), (8, -13), (0, -7))
    h.plate(glaze, (2, -24), (tip, -38), (9, -28), (7, -14), (0, -10))
    h.seam(SUN, (tip, -41), (10, -28), (8, -15))
    h.seam(IVORY, (tip, -41), (6, -32))
    h.seam(shadow, (4, -21), (8, -26), (tip, -34))
    h.seam(GOLD, (3, -16), (7, -20), (8, -24))
    h.seam(IVORY, (4, -21), (7, -24))
    h.plate(INK, (0, -32), (4, -28), (3, -13), (0, -9))
    h.seam(HEAT, (1, -27), (1, -16))
    h.box(FLARE, 1, -23, 1, 6)
    # Staggered spine segments and trailing fins.
    h.plate(INK, (0, 2), (12, 4), (17, 19), (10, 35), (2, 43), (0, 38))
    h.plate(STEEL, (0, 4), (10, 12), (14, 19), (9, 32), (2, 39), (0, 25))
    h.plate(shadow, (5, 9), (13, 17), (10, 25), (7, 32), (0, 30))
    h.seam(GOLD, (11, 16), (12, 20), (8, 29), (3, 34))
    h.plate(INK, (0, 12), (8, 14), (6, 27), (0, 33))
    for i in range(3):
        h.seam(glaze, (1, 23+3*i), (7-i, 18+3*i))
        h.seam(BRASS, (0, 21+3*i), (6-i, 17+3*i))
    h.seam(SUN, (2, 22), (6, 18))
    h.seam(GOLD, (1, 30), (1, 37))


def reactor(h, variant):
    # The exposed-core cue replaces this enclosed crystal on shield break.
    h.plate(INK, (0, -19), (10, -13), (17, -4), (15, 8), (9, 15), (0, 20))
    h.plate(BRASS, (0, -17), (9, -11), (15, -4), (13, 8), (7, 14), (0, 18))
    h.plate(GOLD, (0, -16), (10, -10), (15, -4), (11, -5), (0, 4))
    h.seam(SUN, (1, -16), (9, -11), (14, -5))
    h.seam(IVORY, (3, -14), (8, -11))
    h.plate(INK, (0, -14), (8, -9), (12, -3), (11, 6), (6, 12), (0, 15))
    h.seam(GOLD, (12, 6), (6, 13), (0, 16))
    h.seam(SUN, (8, 11), (3, 14))
    h.box(INK, 10, -1, 6, 4)
    h.box(GOLD, 13, 0, 2, 2)
    # Angular glass facets and offset highlights survive rotation at 0.90×.
    h.plate("#68283f", (0, -11), (6, -8), (9, -2), (8, 6), (0, 12))
    h.plate("#bd3242", (0, -10), (6, -5), (8, 3), (0, 10))
    w = (2, 3, 5, 3, 4)[variant-1]
    h.plate(HEAT, (0, -7), (w+1, -4), (w, 3), (0, 8))
    h.plate(FLARE, (0, -5), (w-1, -1), (1, 2), (0, 5))
    h.plate(IVORY, (0, -3), (1, 0), (0, 3))
    h.seam(SUN, (5, -7), (7, -3))
    h.plate(DARK, (3, 6), (11, 1), (9, 8), (0, 13))
    h.seam(GOLD, (3, 7), (8, 4))
    h.seam(HEAT, (2, 9), (6, 7))


def dim_extremities(image: Image.Image, scale: float, radius: int):
    # Clipped peripheral lighting keeps the visible target centred on the
    # collision circle even though the outer fins extend beyond it.
    pixels = image.load()
    for y in range(image.height):
        for x in range(image.width):
            red, green, blue, alpha = pixels[x, y]
            if not alpha:
                continue
            distance = hypot(x + .5 - image.width/2, y + .5 - image.height/2) * scale
            falloff = max(0.0, min(1.0, (distance - radius + 4) / 16))
            pixels[x, y] = tuple(round(v * (1 - .43*falloff)) for v in (red, green, blue)) + (alpha,)
    return image


def mothership(variant: int) -> Image.Image:
    h = Hull(128, 96)
    wing(h, variant)
    nacelle(h, variant)
    barrel(h, 33, -23)
    shoulder(h, variant)
    spine(h, variant)
    reactor(h, variant)
    return dim_extremities(h.finish(), 0.9, 33)


def elite():
    h = Hull(128, 96)
    # A ruby scythe, its two pivot turrets placed on the scene's markers.
    h.plate(INK, (4, -14), (33, -16), (46, -31), (49, -21), (45, 8),
            (30, 29), (19, 21), (10, 31), (0, 17))
    h.plate(GRAPHITE, (6, -10), (31, -11), (45, -27), (47, -20), (43, 7),
            (30, 25), (17, 16), (11, 24))
    h.plate("#702035", (28, -2), (44, -24), (44, 5), (30, 18))
    h.plate("#c63b53", (37, -7), (44, -22), (40, 3), (31, 17))
    h.seam(SUN, (44, -25), (42, -3), (36, 10))
    h.seam(GOLD, (46, -15), (44, 4), (34, 18))
    barrel(h, 30, -10)
    h.plate(INK, (0, -16), (21, -39), (25, -6), (23, 11), (14, 28), (5, 30), (0, 23))
    h.plate("#812c41", (3, -14), (20, -34), (23, -6), (21, 11), (12, 26), (6, 26))
    h.plate("#d65155", (6, -12), (19, -31), (20, -13), (12, -4))
    h.seam(SUN, (7, -13), (20, -34), (22, -8))
    h.seam(IVORY, (20, -31), (21, -20))
    h.seam(DARK, (8, -9), (18, -22), (18, -14))
    h.plate(DARK, (11, 5), (20, -5), (19, 9), (15, 15))
    for y in range(5, 14, 3):
        h.seam(HEAT, (14, y), (18, y-4))
    h.seam(SUN, (19, 13), (12, 24), (9, 25))
    h.plate(INK, (0, -30), (6, -22), (12, -5), (7, 21), (0, 35))
    h.plate("#bb4451", (0, -26), (6, -16), (9, -7), (6, 19), (0, 31))
    h.seam(IVORY, (0, -26), (5, -17))
    h.plate(INK, (0, -21), (3, -9), (0, 0))
    h.seam(GOLD, (0, -16), (1, -8))
    h.plate(DARK, (0, 9), (6, 13), (4, 22), (0, 30))
    h.seam(GOLD, (0, 22), (4, 17))
    # A horizontal inset eye distinguishes the hunter from a mothership.
    h.plate(INK, (0, -12), (15, -6), (10, 7), (0, 15))
    h.plate(BRASS, (0, -10), (14, -5), (9, 7), (0, 13))
    h.seam(SUN, (0, -10), (13, -5), (10, 1))
    h.plate(DARK, (0, -8), (11, -4), (8, 5), (0, 11))
    h.plate("#812c41", (0, -6), (9, -3), (4, 4), (0, 8))
    h.plate(HEAT, (0, -4), (9, -3), (4, 1), (0, 4))
    h.plate(FLARE, (0, -3), (7, -2), (0, 2))
    h.seam(IVORY, (0, 0), (5, -2))
    h.seam(GOLD, (0, 9), (6, 4))
    h.seam(IVORY, (6, 7), (9, 4))
    return dim_extremities(h.finish(), 1.0, 44)


def needle():
    # Trials and old summons use stills, the ordinary director animates
    # these three silhouettes with ordinary_enemy_visual.gd.
    h = Hull(48, 48)
    h.plate(INK, (0, -22), (5, -10), (10, 9), (9, 15), (4, 11), (2, 17), (0, 17))
    h.plate("#873857", (0, -20), (4, -10), (9, 8), (8, 12), (3, 8), (2, 14), (0, 15))
    h.plate("#ef6c5a", (0, -18), (4, -7), (7, 8), (2, 4))
    h.seam("#ffd6ba", (0, -18), (4, -7), (8, 9))
    h.plate(INK, (0, -12), (3, -3), (2, 7), (0, 11))
    h.plate("#ffab81", (0, -9), (2, -1), (0, 6))
    h.box(IVORY, 0, -6, 1, 6)
    h.box(IVORY, 0, -21, 1, 3)
    h.box(INK, 0, 11, 3, 2)
    h.box(GOLD, 0, 14, 2, 1)
    return h.finish()


def shear():
    h = Hull(48, 48)
    h.plate(INK, (0, -16), (4, -16), (8, -8), (11, -14), (13, -7),
            (21, -6), (21, 1), (12, 11), (7, 9), (4, 12), (0, 11))
    h.plate("#3c756f", (7, -6), (11, -11), (12, -4), (20, -5), (19, 1),
            (13, 8), (8, 6))
    h.plate("#8cdbaf", (9, -4), (20, -5), (16, 0), (8, 5))
    h.seam(IVORY, (10, -10), (11, -5), (19, -5))
    h.seam(GOLD, (14, 4), (19, -1))
    h.box(DARK, 10, -4, 3, 9)
    h.box("#78dfcf", 11, -3, 1, 6)
    h.plate("#347678", (0, -14), (4, -13), (7, -4), (6, 7), (0, 10))
    h.seam("#b0f0c1", (2, -14), (6, -4), (5, 3))
    h.box(INK, 0, -11, 3, 13)
    h.box("#69ebd8", 0, -9, 2, 8)
    h.box(IVORY, 0, -9, 1, 4)
    for y in (4, 7):
        h.box(INK, 0, y, 3, 1)
    return h.finish()


def ring():
    core = Hull(48, 48)
    core.plate(INK, (0, -10), (8, -5), (8, 5), (0, 10))
    core.plate("#a884cd", (0, -8), (6, -4), (6, 4), (0, 8))
    core.plate(DARK, (0, -6), (4, 0), (0, 6))
    core.box("#76f1fc", 0, -2, 2, 4)
    blade = Hull(48, 48)
    blade.plate(INK, (0, 5), (6, 6), (8, 14), (4, 21), (0, 21))
    blade.plate("#946cc4", (0, 7), (5, 8), (6, 13), (3, 19), (0, 19))
    blade.seam("#f5c2f5", (0, 7), (5, 8), (6, 12))
    blade.box(DARK, 0, 10, 4, 6)
    blade.box("#fea4db", 0, 11, 3, 3)
    blade.seam(IVORY, (3, 17), (5, 15))
    image = core.finish()
    for angle in (0, 120, 240):
        image.alpha_composite(blade.finish().rotate(angle, Image.Resampling.NEAREST))
    return image


if __name__ == "__main__":
    for number in range(1, 6):
        write(mothership(number), f"enemies/boss/boss_{number:02d}.png")
    write(mothership(1), "enemies/boss/boss.png")
    write(elite(), "enemies/elite/elite.png")
    for index, make in enumerate((needle, shear, ring)):
        write(make(), f"enemies/type_{index}.png")
