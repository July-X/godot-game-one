"""Draw the Swift insignia, Android layers and opening frame offline."""
import numpy as np
from PIL import Image, ImageDraw

import make_backdrops as space
from make_launch_art import DEST, wordmark

NIGHT = np.array([4, 7, 18])
RESAMPLE = Image.Resampling.LANCZOS


def swift(size, mono=False):
    """Mirror the wing facets. One design unit is one pixel at xxxhdpi."""
    plane = Image.new("RGBA", (size, size))
    pen = ImageDraw.Draw(plane)
    for sign in (-1, 1):
        def facet(color, *points):
            pen.polygon([(round(size * (.5 + sign*x/256)), round(size * (.5 + y/256)))
                         for x, y in points], color)

        outline = [(0,-123), (21,-47), (46,-17), (49,-39), (58,-26), (63,1),
                   (108,55), (113,68), (44,45), (35,61), (17,55), (0,74)]
        if mono:
            facet("white", *outline)
            facet(0, (0,-69), (13,-6), (0,21))
            facet(0, (18,9), (80,46), (26,28))
            facet("white", (12,77), (33,67), (21,117))
            continue
        # Twin ion lances and the dark underwing between the two swept blades.
        facet("#1278ff", (7,42), (40,44), (21,125))
        facet("#54edff", (11,50), (35,53), (21,111))
        facet("#ffffff", (15,54), (31,53), (21,92))
        facet("#06102b", *outline)
        facet("#4271ad", (50,-30), (58,-15), (60,6), (48,-7))
        facet("#ffb238", (50,-30), (56,-21), (58,-6), (50,-14))
        facet("#274581", (11,3), (98,58), (41,37), (32,55), (13,51))
        facet("#60baff", (19,32), (42,37), (33,48), (18,46))
        facet("#eefaff", (18,47), (34,49), (32,55), (17,53))
        facet("#76aeec", (0,-113), (18,-45), (106,60), (29,27), (0,67))
        facet("#fbffff" if sign < 0 else "#cce6ff",
              (0,-113), (18,-45), (106,60), (22,4), (0,53))
        facet("#ffffff", (0,-113), (18,-45), (106,60), (15,-29))
        facet("#ff5426", (43,-15), (106,60), (62,31))
        facet("#ffb333", (43,-15), (106,60), (63,19))
        facet("#476da5", (16,-21), (30,18), (84,48), (29,28), (0,67))
        facet("#0c2045", (0,-75), (16,-9), (12,16), (0,38))
        facet("#007bda", (0,-61), (10,-10), (0,18))
        facet("#29eaff", (0,-61), (8,-18), (0,-3))
        if sign < 0:
            facet("#efffff", (0,-61), (8,-18), (3,-22))
        facet("#e8fbff", (0,42), (18,19), (0,65))
    return plane


def rgba(rgb, alpha):
    return Image.fromarray(np.clip(np.dstack((rgb, alpha*255)), 0, 255).astype("uint8"))


def layers(size, span):
    """Keep the eclipse with the plane even if Android moves the foreground."""
    y, x = (np.indices((size, size), dtype=np.float32) + .5 - size/2) * (span/size)
    r = np.hypot(x, y+6)
    d = r - 94
    glow, light = space.glow, space.light
    sky = NIGHT + light(glow(r, 145), [32, 50, 130])
    sky += light(glow(y-105, 45)*glow(x, 65), [0, 59, 190])
    background = rgba(sky, np.ones_like(r))
    # Opaque umbra, bright inner rim and a four-point highlight at ten o'clock.
    heat = space.sat(.56 - (x+y)/230)
    sun = np.array([10, 16, 47]) + light(glow(d, 22), [63, 25, 30])
    sun += light(heat*glow(d, 9), [311, 80, 0])
    sun += light(glow(d, 2.8), [380, 235, 87])
    sun += light(glow(d, 1.6), [100, 165, 146])
    u, v = x+74, y+64
    flash = glow(np.hypot(u, v), 13)
    sun += light(flash, [470, 356, 165])
    sun += light(glow(u, 1.9)*glow(v, 25)+glow(v, 1.8)*glow(u, 33), [650, 570, 460])
    sun += light(glow(abs(x)-21, 9)*glow(y-76, 26), [8, 129, 255])
    front = rgba(sun, space.sat(1.35*glow(np.maximum(d, 0), 20)+flash))
    pen = ImageDraw.Draw(front)
    for px, py, length in [(-74,-64,22), (60,-43,7), (-65,2,4), (79,74,4)]:
        pen.polygon([(round(size*(.5+(px+i*length)/span)), round(size*(.5+(py+j*length)/span)))
                     for i,j in [(0,-1),(.14,-.14),(1.4,0),(.14,.14),(0,1),
                                 (-.14,.14),(-1.4,0),(-.14,-.14)]], "#fffde1")
    width = round(size*256/span)
    offset = (size-width)//2
    front.alpha_composite(swift(width), (offset, offset))
    return background, front


def icons():
    # Supersample the contours before baking the launcher's native pixel sizes.
    bg, fg = layers(864, 432)
    for name, layer in [("background", bg), ("foreground", fg)]:
        layer.resize((432, 432), RESAMPLE).save(DEST / f"icon_{name}.png")
    mask = Image.new("RGBA", (864, 864))
    # Open the ring at the jets to preserve the two exhausts at launcher scale.
    ImageDraw.Draw(mask).arc((236, 224, 628, 616), 119, 421, fill="white", width=18)
    mask.alpha_composite(swift(512, mono=True), (176, 176))
    mask.resize((432, 432), RESAMPLE).save(DEST / "icon_monochrome.png")

    tile, face = layers(1024, 296)
    tile.alpha_composite(face)
    alpha = Image.new("L", tile.size)
    ImageDraw.Draw(alpha).rounded_rectangle((0, 0, 1023, 1023), 227, fill=255)
    tile.putalpha(alpha)
    tile.resize((192, 192), RESAMPLE).save(DEST / "icon_legacy.png")
    icon = Image.new("RGBA", tile.size)
    icon.alpha_composite(tile.resize((872, 872), RESAMPLE), (76, 76))
    icon.save(DEST / "icon.png")


def opening():
    x, y = space.X, space.Y
    depth, vein, curls, detail = space.dust()
    sky = NIGHT + space.light(depth, [56, 54, 105])
    sky += space.light(vein * space.sat(.6+curls+detail*.2), [94, 44, 46])
    space.stars(sky, 1205, 1)
    sky = space.eclipse(sky, 400, 145, 80)
    space.flare(sky, 337, 96)
    sky = space.planet(sky, 400, 1240, 888)
    # Fall off to the engine clear colour on every edge, even on tablets.
    edge = space.sat(np.minimum(399-abs(x-400), 224-abs(y-225))/59)
    edge *= space.sat((399-abs(x-400))/133)
    sky = NIGHT + (sky-NIGHT) * (edge*edge*(3-2*edge))[..., None]
    frame = Image.fromarray(np.clip(sky[95:545], 0, 255).astype("uint8"))
    frame = frame.resize((1600, 900), Image.Resampling.NEAREST).convert("RGBA")
    frame.alpha_composite(swift(872).resize((436, 436), RESAMPLE), (582, 82))
    frame.alpha_composite(wordmark(), (560, 530))
    frame.convert("RGB").save(space.DEST / "boot.png", optimize=True)


if __name__ == "__main__":
    icons()
    opening()
