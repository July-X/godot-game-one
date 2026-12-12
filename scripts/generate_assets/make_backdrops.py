"""Bake the eclipse, the nightside of its planet and both combat skies.

Design coordinates are 800 x 450. The extra sky above/below the title allows
the same composition to work on tablets without stretching the planets.
"""
from pathlib import Path

import numpy as np
from PIL import Image

DEST = Path(__file__).resolve().parents[2] / "assets" / "background"
WIDTH, HEIGHT = 800, 640
Y, X = np.indices((HEIGHT, WIDTH), dtype=float)
Y -= 95


def sat(v):
    return np.clip(v, 0, 1)


def light(v, rgb):
    return v[..., None] * np.array(rgb)


def glow(distance, width):
    return np.exp(-np.abs(distance) / width)


def noise(seed, x, y, scale, layers=6):
    """Fractal value noise in warped Cartesian, polar or projected coordinates."""
    rng = np.random.default_rng(seed)
    table = rng.uniform(-1, 1, (256, 256))
    field = np.zeros_like(X)
    for i in range(layers):
        u, v = x / scale, y / scale
        a, b = np.floor(u).astype(int), np.floor(v).astype(int)
        u, v = u - a, v - b
        u, v = u*u*(3-2*u), v*v*(3-2*v)
        def cell(dx, dy):
            return table[(b + dy) % 256, (a + dx) % 256]
        upper = cell(0, 0) * (1-u) + cell(1, 0) * u
        lower = cell(0, 1) * (1-u) + cell(1, 1) * u
        field += (upper * (1-v) + lower * v) * .57**i
        scale *= .49
    return field


def stars(sky, seed, power):
    rng = np.random.default_rng(seed)
    for _ in range(2250):
        x, y = rng.integers(5, WIDTH-5), rng.integers(5, HEIGHT-5)
        value = rng.power(.53)
        color = np.array([156, 206, 255] if x % 3 else [255, 211, 169])
        ink = color * power * value
        sky[y, x] += ink
        if value > .94:
            sky[y-1:y+2, x-1:x+2] += .21 * ink
        if value > .982:
            for i in range(-4, 5):
                sky[y+i, x] += ink * .85 / (1 + abs(i))
                sky[y, x+i] += ink * .52 / (1 + abs(i))


def dust():
    # Long illuminated cloud banks with narrow, broken edges.
    warp = noise(84, X, Y, 57)
    height = Y + .47*X - 486
    curls = noise(41, X + 19*warp, Y + 14*warp, 45, 7)
    detail = noise(48, X, Y, 5, 3)
    depth = sat(.56 + .30*warp + .26*curls - np.abs(height)/168)
    vein = sat(.65 - np.abs(height + warp*55 + curls*22) / 42)
    return depth, vein, curls, detail


def eclipse(sky, cx, cy, radius, battle=False):
    dx, dy = X - cx, Y - cy
    r = np.hypot(dx, dy)
    d = r - radius
    nx, ny = dx/(r+.01), dy/(r+.01)
    rays = noise(721, 185*nx, 185*ny, 17)
    plume = noise(912, X, Y, 19)
    strength = sat(.51 - nx*.32 - ny*.37)
    if battle:
        strength = .2 + .8*nx**4
    shell = glow(d, 50) * sat(.60 + .4*rays + .3*plume)
    rim = glow(d, 10) * (1 + .42*rays)
    sky += light((shell*1.7 + rim)*strength, [183, 62, 26])
    sky += light(glow(d, 3.4)*strength, [255, 138, 39])
    # The dark side has just enough reflected light to separate it from deep space.
    disk = np.array([10, 13, 32]) + light(glow(d, 28)*strength, [64, 19, 20])
    disk += light(glow(d, 9)*(1-strength), [23, 37, 82])
    sky = np.where((d < 0)[..., None], disk, sky)
    sky += light(glow(d, 1.45)*strength, [440, 316, 124])
    sky += light(glow(d, .44), [172, 104, 72])
    # Fragments of orbital scaffolding at several radii.
    angle = np.arctan2(ny, nx)
    for k, width, step in [(15, .37, 9), (19, 1.2, 16), (38, .42, 11), (66, .54, 5)]:
        arc = (np.sin(angle*step + k) > -.35) * (np.cos(angle*111) > -.90)
        sky += light(glow(d-k, width)*arc, [87, 52, 32])
    return sky


def planet(sky, cx, cy, radius):
    dx, dy = X-cx, Y-cy
    distance = np.hypot(dx, dy) - radius
    altitude = np.maximum(0, -distance)
    # Project the cloud field onto the sphere. Compress details at the limb.
    u = np.arctan2(dx, -dy)*radius
    v = np.sqrt(altitude*radius*2)
    a = noise(311, u, v, 90)
    b = noise(712, u + a*38, v + a*35, 22)
    fine = noise(527, u, v, 7, 4)
    cloud = sat(a*.67 + b*.43 + fine*.3 + .17)
    falloff = glow(altitude, 96)
    cities = sat(1 - np.abs(a + b*.35)/.22) * sat(.7 + fine) * sat(b+.38)
    windows = np.random.default_rng(302).random(X.shape)
    lights = cities*(.2 + 1.3*(windows > .75) + 3*(windows > .965))
    disk = np.array([6, 14, 33]) + light(cloud*falloff, [62, 115, 144])
    disk += light(lights, [230, 134, 68])
    disk += light(falloff**2, [9, 47, 92])
    sky += light(glow(distance, 32), [17, 46, 108])
    sky = np.where((distance < 0)[..., None], disk, sky)
    sky += light(glow(distance, 6), [36, 121, 162])
    return sky + light(glow(distance, 1.4), [161, 209, 238])


def flare(sky, x, y):
    dx, dy = X-x, Y-y
    star = glow(np.hypot(dx, dy), 16)
    core = glow(dx, 88)*glow(dy, .84) + glow(dx, 1)*glow(dy, 11)
    sky += light(star, [510, 326, 131]) + light(core, [448, 298, 152])
    sky += light(glow(dy, 4)*glow(dx, 41), [132, 76, 49])


def launch(depth, vein, curls, detail):
    sky = np.array([6, 10, 26]) + light(depth, [64, 57, 102])
    sky += light(vein*sat(curls+.7), [58, 49, 66])
    warm = sat(1 - np.hypot(X-547, Y-167)/340)
    sky += light(sat(depth + vein*.6 + .14*detail)*warm, [195, 67, 13])
    sky += light(sat((depth-.36)*3 + detail*.38)*warm, [245, 112, 36])
    stars(sky, 700, .87)
    sky = eclipse(sky, 578, 161, 108)
    sky = planet(sky, 788, 1028, 749)
    flare(sky, 503, 83)
    # Preserve a quiet field for the logo and the three actions.
    mask = .25 + .75*sat((X-221)/218)
    return np.array([4, 7, 18]) + light(mask, [1, 1, 1]) * sky


def cruise(depth, vein, curls, detail):
    sky = np.array([6, 11, 27]) + light(depth, [45, 64, 123])
    sky += light(vein*sat(curls+.68), [30, 70, 92])
    sky += light(sat(depth-.28)*sat(detail+.56), [67, 67, 109])
    stars(sky, 437, .51)
    sky = planet(sky, 924, 514, 428)
    # A small satellite and its reflected rim.
    r = np.hypot(X-691, Y-76)
    sky = np.where((r < 28)[..., None], [7, 14, 32], sky)
    sky += light(glow(r-28, 2)*sat((Y-60)/42), [56, 164, 235])
    return sky


def rift(depth, vein, curls, detail):
    sky = np.array([14, 10, 27]) + light(depth, [57, 26, 75])
    sky += light((.4 + vein)*sat(curls+.46), [72, 42, 83])
    sky += light(sat(detail-.3)*depth, [35, 18, 53])
    stars(sky, 437, .56)
    sky = eclipse(sky, 400, 208, 301, True)
    # Keep a faint texture inside the eclipse, below the bullet field.
    edge = sat(np.hypot(X-400, Y-208)/315)
    plasma = sat(.23 + .36*curls + .24*detail + .35*vein)
    return sky + light(plasma * edge**3, [72, 35, 84]) + light(depth, [12, 6, 18])


def combat(sky):
    edge = sat(np.abs(X-400)/365)**2
    background = np.array([5, 8, 18])
    # Compress highlights, especially at the center and behind the readouts.
    value = .51 + .64*edge
    return background + (sky-6) * value[..., None] / (1 + np.max(sky, axis=2)[..., None]/145)


if __name__ == "__main__":
    DEST.mkdir(parents=True, exist_ok=True)
    clouds = dust()
    for name, paint in (("eclipse", launch), ("cruise", cruise), ("rift", rift)):
        pixels = paint(*clouds)
        if name != "eclipse":
            pixels = combat(pixels)[95:-95]
        image = Image.fromarray(np.uint8(np.clip(np.round(pixels), 0, 255)))
        image.save(DEST / f"{name}.png", optimize=True)
