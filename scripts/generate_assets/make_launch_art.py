"""Original title lettering and three-quarter view of the Swift. No font files."""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

DEST = Path(__file__).resolve().parents[2] / "assets" / "sprites" / "ui"

# Angular, forward-leaning capitals. Additional contours are counters.
LETTERS = {
    "S": [[4,0, 20,0, 20,5, 6,5, 6,8, 17,8, 20,11, 20,17, 17,20, 0,20, 0,15, 14,15, 14,12, 3,12, 0,9, 0,4]],
    "P": [[0,0, 17,0, 20,3, 20,11, 17,14, 6,14, 6,20, 0,20], [6,5, 14,5, 14,9, 6,9]],
    "A": [[0,20, 0,5, 5,0, 16,0, 21,5, 21,20, 15,20, 15,15, 6,15, 6,20], [6,10, 6,6, 8,4, 13,4, 15,6, 15,10]],
    "C": [[4,0, 20,0, 20,5, 8,5, 6,7, 6,13, 8,15, 20,15, 20,20, 4,20, 0,16, 0,4]],
    "E": [[0,0, 19,0, 19,5, 6,5, 6,8, 17,8, 17,12, 6,12, 6,15, 19,15, 19,20, 0,20]],
    "B": [[0,0, 16,0, 19,3, 19,8, 17,10, 20,12, 20,17, 17,20, 0,20],
          [6,4, 13,4, 13,8, 6,8], [6,12, 14,12, 14,16, 6,16]],
    "U": [[0,0, 6,0, 6,14, 8,16, 12,16, 14,14, 14,0, 20,0, 20,16, 16,20, 4,20, 0,16]],
    "L": [[0,0, 6,0, 6,15, 18,15, 18,20, 0,20]],
    "T": [[0,0, 20,0, 20,5, 13,5, 13,20, 7,20, 7,5, 0,5]],
    "H": [[0,0, 6,0, 6,8, 14,8, 14,0, 20,0, 20,20, 14,20, 14,12, 6,12, 6,20, 0,20]],
}


def wordmark():
    canvas = Image.new("RGBA", (480, 152))
    for word, top, width, height, ramp in [
        ("SPACE", 4, 416, 84, ["#fffef2", "#fff7db", "#e6e9ef", "#b8cfdf", "#7591b1"]),
        ("BULLET HELL", 100, 428, 43, ["#fff2ad", "#ffcf65", "#ffab43", "#ff7546", "#b33731"]),
    ]:
        glyphs = []
        cursor = 0
        for ch in word:
            if ch == " ":
                cursor += 9
                continue
            for i, poly in enumerate(LETTERS[ch]):
                glyphs.append((i, [(x+cursor, y) for x, y in zip(poly[::2], poly[1::2])]))
            cursor += max(LETTERS[ch][0][::2]) + (2 if top < 50 else 3)
        mask = Image.new("L", canvas.size)
        pen = ImageDraw.Draw(mask)
        for counter, points in glyphs:
            pen.polygon([(round(x*width/(cursor-2) + (146-top-y*height/20)*.23 + 12),
                          round(top+y*height/20)) for x,y in points], 0 if counter else 255)
        face = Image.new("RGBA", canvas.size)
        pen = ImageDraw.Draw(face)
        for f, ink in zip((0, .06, .53, .59, .96), ramp):
            pen.rectangle((0, top+round(height*f), 480, 151), fill=ink)
        face.putalpha(mask)
        for y, ink in [(7, "#0b1126"), (5, "#233651"), (2, "#688aaa" if top < 50 else "#9d3634")]:
            edge = Image.new("RGBA", canvas.size, ink)
            edge.putalpha(mask)
            canvas.alpha_composite(edge, (-y//3, y))
        canvas.alpha_composite(face)
    pen = ImageDraw.Draw(canvas)
    # A cut into the S and E extends the same baseline as the double engine streak.
    for y, x, length in [(26, 4, 75), (35, 17, 38), (77, 415, 64), (83, 425, 31)]:
        pen.polygon((x,y+3, x+length,y, x+length-2,y+4), "#f7f2db")
    return canvas


def swift():
    ship = Image.new("RGBA", (352, 232))
    draw = ImageDraw.Draw(ship)
    ink, seam, steel, blue = "#080d20", "#192749", "#3f5378", "#6d93b8"
    ice, white, sun = "#b2d7e6", "#f6f3de", "#fff0b6"
    ember, red, orange = "#682439", "#c8412b", "#ff812d"
    cyan = "#4be8ff"

    def panel(color, *xy):
        draw.polygon(xy, color)

    def line(color, *xy):
        draw.line(xy, color)

    # Far wing and its raised tip.
    panel(ink, 235,92, 195,77, 96,46, 70,54, 90,69, 109,72, 144,104, 159,118)
    panel(steel, 226,92, 96,48, 77,55, 116,71, 153,103, 166,105)
    panel(white, 204,85, 98,48, 81,54, 150,82, 139,71)
    panel(blue, 144,73, 183,86, 156,86)
    panel(red, 114,53, 134,60, 116,67, 96,60)
    panel(orange, 115,53, 133,59, 124,61, 109,55)
    panel(seam, 68,55, 89,42, 123,35, 106,47, 81,57)
    line(sun, 68,55, 88,42, 123,35)
    line(orange, 96,47, 162,69, 211,86)
    line(ink, 125,70, 153,82, 164,81)
    # Shadow beneath the fuselage and its long, stepped lance.
    panel(ink, 132,105, 218,78, 246,64, 272,60, 296,52, 347,31, 334,45, 266,91,
          242,111, 202,137, 170,152, 134,140)
    panel(steel, 148,119, 244,84, 341,35, 272,84, 218,117, 155,140)
    panel(blue, 175,112, 273,66, 327,43, 299,62, 259,79, 203,115)
    panel(white, 159,100, 259,67, 347,31, 321,47, 224,91, 179,108)
    line(sun, 177,94, 238,75, 310,45, 347,31)
    panel(red, 299,57, 317,45, 326,42, 303,57)
    line(ink, 271,77, 315,54, 327,45)
    line(cyan, 280,75, 293,68)
    # Recessed cockpit, with a warm sunward lip and a narrow specular streak.
    panel(ink, 196,94, 229,72, 247,63, 270,59, 292,58, 272,73, 234,90)
    panel("#0d3c60", 209,88, 242,68, 266,61, 286,60, 268,71, 235,84)
    panel("#19789a", 228,78, 247,65, 267,61, 283,60, 263,65, 255,71)
    line(cyan, 219,85, 248,71, 258,69)
    line(sun, 206,87, 237,67, 248,63, 270,59, 290,58)
    line(white, 245,66, 259,63, 269,62)
    line(seam, 240,67, 248,70, 254,78)
    panel(white, 181,91, 213,80, 243,64, 233,74, 208,90, 184,100)
    panel(red, 197,88, 207,82, 214,85, 204,92)
    # Twin nacelles have identical construction but different illumination.
    for x, y in [(129, 112), (152, 147)]:
        def pod(color, *points):
            panel(color, *((p + (y if i%2 else x)) for i,p in enumerate(points)))
        pod(ink, -10,-4, 6,-20, 64,-38, 92,-44, 65,-21, 15,8, 0,11)
        pod(seam, -6,-4, 14,-17, 70,-35, 45,-13, 5,8)
        pod(steel, -2,-10, 66,-36, 75,-33, 11,-1, 2,2)
        pod(blue, 7,-16, 40,-29, 52,-26, 20,-7, 11,-8)
        pod(ice, 10,-22, 55,-38, 88,-44, 29,-17, 18,-15)
        pod(white, 4,-19, 63,-42, 82,-43, 44,-31)
        pod(red, 24,-26, 39,-32, 45,-24, 31,-17)
        pod(orange, 24,-26, 39,-32, 42,-29, 26,-23)
        pod(ink, -10,-7, 1,-12, 9,-9, 14,1, 9,8, -2,11, -9,4)
        pod(blue, -9,-6, 1,-10, 7,-8, 11,1, 8,7, -3,9, -8,3)
        pod(ink, -8,-5, 0,-8, 6,-7, 9,0, 7,6, -2,8, -7,3)
        pod(cyan, -6,-4, 1,-6, 6,-4, 7,3, 1,6, -4,5)
        pod(white, -4,-3, 2,-4, 5,2, 0,4, -4,2)
        for i in range(4):
            line(ink, x+12+i*3,y-13-i, x+17+i*3,y-6-i)
        line(cyan, x+38,y-12, x+51,y-19)
    # Dorsal fin, armored spine and central exhaust.
    panel(ink, 125,126, 134,109, 170,98, 185,98, 241,81, 186,117, 148,133)
    panel(blue, 138,110, 223,85, 197,103, 161,117)
    panel(white, 138,111, 158,91, 212,82, 199,93)
    panel(steel, 117,70, 147,72, 202,91, 151,109)
    panel(seam, 117,70, 148,77, 174,95, 151,105)
    panel(red, 117,70, 143,71, 164,79, 137,87)
    line(sun, 113,70, 145,71, 191,86)
    line(ice, 143,111, 169,105, 188,95)
    panel(ink, 128,120, 138,113, 156,114, 163,128, 142,136)
    line(cyan, 135,125, 141,130, 151,126)
    # Near wing. Deep cut-outs split the wingtip and the leading-edge rail.
    panel(ink, 277,83, 236,125, 207,144, 166,201, 155,207, 127,223, 125,217,
          151,167, 151,159, 172,131, 170,117, 189,111)
    panel(steel, 270,85, 207,138, 163,195, 134,215, 161,158, 177,134, 175,120)
    panel(blue, 257,92, 197,140, 160,193, 180,135, 184,116)
    panel(ice, 267,86, 224,122, 211,128, 161,195, 190,136, 192,125)
    panel(white, 270,85, 223,117, 206,134, 176,175, 198,130, 209,116)
    panel(white, 173,118, 221,98, 245,95, 211,111, 186,129)
    panel(seam, 182,135, 198,119, 219,108, 199,126, 189,144)
    panel(ink, 170,147, 180,137, 162,182, 148,200)
    panel(ember, 167,157, 192,146, 174,172, 158,182)
    panel(red, 173,154, 199,141, 181,167, 165,174)
    panel(orange, 190,146, 198,141, 181,165, 173,169)
    line(sun, 188,111, 237,94, 270,85)
    line(ink, 160,192, 205,130, 233,116, 251,102)
    line(ice, 166,192, 198,150)
    line(ink, 192,149, 216,128, 230,121)
    panel(seam, 123,221, 155,189, 199,165, 191,174, 144,212)
    panel(blue, 123,221, 154,188, 204,162, 169,186)
    line(ice, 134,209, 154,188, 206,161)
    line(cyan, 151,201, 169,187)
    # Small inspection marks, intake vanes and navigation lights.
    for i in range(5):
        line(ink, 206+i*4,109-i*2, 199+i*4,116-i*2)
    for x,y in [(122,36), (129,218), (198,99), (214,92)]:
        line(orange, x-3,y+1, x+3,y-1)
        line(sun, x-1,y, x+1,y)
    return ship


def plume():
    y, x = np.indices((48, 196), dtype=float)
    t = x / 196
    width = np.abs(y-24+.4*np.sin(x*.28))
    core = np.exp(-width/(.75+5*(1-t)**4))
    halo = np.exp(-width/(6+6*t))
    rgb = np.array([20, 75, 255]) + core[..., None] * [100, 240, 122]
    rgb += (core**2*(1-t))[..., None] * [280, 180, 80]
    alpha = (halo*.63 + core*1.9) * (1-t)**1.6
    return Image.fromarray(np.uint8(np.clip(np.dstack((rgb, alpha*255)), 0, 255)))


def app_icon():
    y, x = np.indices((256, 256))
    radius = np.hypot(x-125, y-110)
    rim = np.exp(-np.abs(radius-88) / 16)
    sun = np.exp(-np.hypot(x-62, y-48) / 13)
    pixels = np.array([8, 15, 41]) + rim[..., None]*[209, 74, 29]
    pixels += sun[..., None] * [550, 355, 170]
    sky = Image.fromarray(np.uint8(np.clip(pixels, 0, 255))).convert("RGBA")
    draw = ImageDraw.Draw(sky)
    draw.ellipse((37, 22, 213, 198), outline="#ffdc92", width=3)
    for start in (74, 102):
        draw.line((start, start+63, start-140, start+133), "#53c8ff", 8)
        draw.line((start, start+63, start-140, start+133), "#e2ffff", 3)
    sky.alpha_composite(swift().resize((290, 191), Image.Resampling.NEAREST), (-36, 42))
    return sky


if __name__ == "__main__":
    wordmark().save(DEST / "logo.png", optimize=True)
    swift().save(DEST / "swift_flyby.png", optimize=True)
    plume().save(DEST / "ion_trail.png", optimize=True)
    app_icon().save(DEST / "icon.png", optimize=True)
