"""Draw the Swift pair, their exhaust and all five player tiers offline."""

from PIL import Image, ImageDraw

from hull_art import Hull, write

# The two pilots share a cutout. Heading and collision centre remain clear even
# when small, so each shade family has both a dark anchor and a white crest.
BLUE = ("#080f22", "#182848", "#305b89", "#5baad2", "#b8e8f5", "#f1ffff", "#ff8651")
IRIS = ("#150f28", "#322750", "#635395", "#ac87f6", "#ddcaff", "#fffaff", "#ff6983")


def wing(h, tier, colors):
    ink, base, steel, mid, ice, white, trim = colors
    # Each airframe has its own leading edge. The final two fold back towards
    # the nose, leaving deep negative space either side of the cockpit.
    x, y, elbow, notch = (
        (22, 14, 10, 10), (25, 20, 12, 11), (27, 15, 15, 8),
        (29, 6, 18, 12), (30, -5, 19, 10),
    )[tier - 1]
    h.plate(ink, (4, -6), (elbow, -1), (x-2, y-3), (x, y), (x, y+2),
            (elbow+2, notch+2), (7, 15), (3, 14))
    h.plate(steel, (4, -4), (elbow, 1), (x-1, y), (elbow+1, notch), (5, 13))
    h.plate(base, (6, 8), (elbow, 4), (x-1, y+1), (elbow+1, notch), (5, 13))
    h.plate(ice, (5, -3), (elbow, 0), (x-2, y-1), (elbow, 4), (8, 8))
    h.seam(white, (6, -4), (elbow, 0), (x-2, y-1))
    h.seam(mid, (8, 10), (elbow+1, notch-2), (x-1, y))
    h.plate(trim, (elbow+2, 3), (elbow+5, 5), (elbow+2, notch-2), (elbow, notch-2))
    h.plate(steel, (5, 5), (11, 3), (elbow+2, notch-2), (7, 13))
    h.seam(ice, (6, 13), (elbow+2, notch-2))
    h.seam(base, (7, 10), (11, 6), (12, 7))
    if tier <= 3:
        h.plate(ice, (9, -1), (13, 1), (x-3, y-2), (11, 6))
        h.seam(white, (10, -1), (13, 1), (x-2, y-1))
        h.plate(trim, (12, 0), (14, 2), (15, 7), (13, 6))
    if tier in (2, 3):
        # Distinct outer panels continue across the gap behind the pods.
        h.plate(steel, (11, 0), (18, 3), (x-1, y+1), (19, 12), (9, 10))
        h.plate(mid, (12, 4), (17, 5), (x-3, y-2), (14, 9))
        h.seam(ice, (14, 8), (19, 11), (x-1, y))
        h.seam(base, (14, 9), (18, 10), (22, y-3))
        h.plate(white, (14, 0), (18, 2), (x-2, y-3), (18, 6))
        h.seam(trim, (18, 3), (18, 8), (16, 7))
    if tier >= 4:
        h.plate(steel, (9, 1), (16, -5), (18, 7), (12, 9))
        h.plate(ice, (10, 0), (16, -4), (14, 2), (9, 4))
        h.seam(trim, (10, 5), (13, 3))
        h.seam(mid, (11, 7), (15, 4))
    if tier > 1:
        # White outrigger fins and copper chevrons mark the stabilisers.
        tip = (0, -5, -12, -17, -22)[tier-1]
        s = 14 if tier < 4 else 17
        h.plate(ink, (s, tip), (s+2, tip+3), (s+3, 8), (s, 15), (s-4, 7))
        h.plate(ice, (s, tip+2), (s+1, 6), (s-3, 9), (s-1, 0))
        h.plate(steel, (s+1, tip+4), (s+2, 7), (s-1, 11), (s+1, 4))
        h.seam(white, (s, tip+3), (s-2, 5))
        h.seam(trim, (s-2, 7), (s, 5), (s+2, 5))
        h.box(mid, s-1, 11, 2, 2)
        h.seam(steel, (s-2, 8), (s, 6), (s+1, 6))
        h.seam(ice, (s-1, 10), (s+1, 9))
    if tier >= 3:
        h.plate(ink, (6, 6), (10, 4), (14, 21), (7, 15))
        h.plate(steel, (8, 6), (12, 18), (7, 13))
        h.seam(white, (9, 7), (13, 18))
        h.box(trim, 10, 13, 2, 2)
    if tier == 4:
        h.seam(white, (19, 0), (25, 1), (28, 5))
        h.seam(mid, (18, 9), (25, 7), (27, 4))
        h.seam(steel, (19, 12), (26, 9))
    if tier == 5:
        h.plate(ink, (27, -15), (30, -7), (29, 6), (22, 12), (24, 3))
        h.plate(ice, (27, -13), (29, -3), (28, 4), (23, 10), (26, 1))
        h.seam(trim, (28, -7), (28, 0), (25, 5))
        h.seam(white, (27, -9), (26, 1), (24, 7))
    if tier >= 4:
        # Brass heat sinks identify advanced tiers even at a glance.
        h.plate("#bb5538", (15, 4), (16, -12), (19, 0), (18, 7))
        h.plate("#ffaf48", (15, 2), (17, -10), (18, 2), (16, 5))
        h.seam("#ffefaf", (15, 4), (16, -4), (17, -11))
        h.seam("#ffd478", (11, 11), (12, 15), (12, 17))
        h.box("#ffc25c", 11, 8, 2, 2)
    if tier == 5:
        h.seam("#ffd06c", (26, -8), (25, 0), (22, 5))
        h.seam("#ff9940", (27, -7), (26, 0), (23, 5))
        h.seam("#fff2b0", (25, -2), (24, 1))


def fighter(tier: int, second_pilot=False, swift=False):
    colors = IRIS if second_pilot else BLUE
    ink, base, steel, mid, ice, white, trim = colors
    size = 48 if swift else 64
    h = Hull(size, size)
    wing(h, tier, colors)
    # x=8, y=-17 reaches the existing muzzle at (±12, -24) after 1.45× scale.
    h.plate(ink, (6, -9), (7, -17), (9, -17), (10, -6), (11, 3),
            (8, 11), (8, 16), (6, 18), (3, 18), (0, 9), (0, -9))
    h.box(steel, 7, -16, 2, 10)
    h.box(white, 7, -17, 2, 2)
    h.seam(mid, (8, -14), (8, -9))
    h.plate(base, (3, -2), (8, -11), (10, 3), (6, 13), (2, 12))
    h.plate(ice, (4, -3), (8, -10), (8, 0), (6, 6), (5, 0))
    h.seam(white, (8, -8), (8, 0), (6, 4))
    h.seam(trim, (8, -3), (8, -1), (6, 1))
    h.seam(steel, (9, -5), (10, 2), (8, 7))
    h.plate(steel, (3, 6), (7, 7), (7, 14), (3, 15))
    h.plate(ice, (3, 8), (7, 5), (6, 11), (4, 12))
    h.seam(white, (7, 6), (5, 11))
    h.box(ink, 3, 12, 5, 5)
    h.box(steel, 4, 13, 3, 1)
    h.box(mid, 3, 15, 5, 2)
    h.box(white, 4, 16, 3, 2)
    h.seam(mid, (7, 8), (7, 12), (8, 13))
    h.seam(steel, (8, 5), (11, 1))
    h.seam(white, (4, 9), (5, 8))
    # Pearl fuselage, smoked glass and a single glint along the canopy.
    nose = (-23, -24, -26, -25, -28)[tier-1]
    h.plate(ink, (0, nose), (3, nose+8), (5, -5), (5, 2), (2, 13), (0, 15))
    h.plate(ice, (0, nose+1), (2, nose+7), (4, -5), (4, 1), (0, 11))
    h.seam(mid, (3, -11), (4, -6), (4, 0))
    h.plate(white, (0, nose+3), (2, -11), (0, -10))
    h.seam(steel, (1, -15), (2, -10), (3, -7))
    if tier >= 4:
        h.seam("#ffa852", (0, nose+1), (2, nose+9), (1, -15))
        h.seam("#ffe0a3", (0, nose+3), (0, -16))
    h.plate(ink, (0, -13), (2, -10), (3, -4), (3, -2), (0, 1))
    h.plate(steel, (0, -11), (2, -6), (2, -3), (0, -1))
    h.plate(mid, (0, -10), (1, -7), (0, -4))
    h.seam(white, (0, -8), (1, -6))
    h.box(trim, 3, -3, 1, 2)
    # This mark sits at the collision centre. One line identifies the lead,
    # twin violet beacons identify the wingman.
    h.plate(base, (0, 2), (4, 0), (2, 7), (0, 12))
    h.plate(ink, (0, 3), (3, 1), (1, 8), (0, 10))
    h.box(mid, int(second_pilot), 3, 1, 5)
    h.box(white, int(second_pilot), 5, 1, 2)
    h.seam(ice, (1, 10), (2, 9), (2, 12))
    h.box(mid, 1, 13, 1, 1)
    return h.finish()


def exhaust():
    # The transparent upper margin preserves the original pivot and boost.
    image = Image.new("RGBA", (24, 28))
    d = ImageDraw.Draw(image)
    for x in (6, 17):
        d.ellipse((x-5, 8, x+5, 22), fill="#62ceff35")
        d.polygon((x-3, 10, x+3, 10, x+1, 19, x, 26, x-1, 19), fill="#68c9ffbd")
        d.polygon((x-1, 10, x+1, 10, x, 21), fill="#ffffff")
        d.line((x-2, 10, x+2, 10), fill="#ffffff")
    return image


if __name__ == "__main__":
    first = fighter(1, swift=True)
    second = fighter(1, second_pilot=True, swift=True)
    assert first.getchannel("A").tobytes() == second.getchannel("A").tobytes()
    write(first, "player/swift_p1.png")
    write(second, "player/swift_p2.png")
    write(exhaust(), "player/swift_exhaust.png")
    for tier in range(1, 6):
        write(fighter(tier), f"player/variants/lv{tier:02d}.png")
    write(fighter(1), "player/base.png")
