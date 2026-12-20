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


def noise(seed, x, y, scale, layers=6, period=None):
    """Fractal value noise in warped Cartesian, polar or projected coordinates."""
    rng = np.random.default_rng(seed)
    table = rng.uniform(-1, 1, (256, 256))
    field = np.zeros_like(x)
    for i in range(layers):
        # The cloud strip wraps on an integer number of cells at every octave.
        rows = max(1, round(period / scale)) if period else 256
        u, v = x / scale, y * (rows / period) if period else y / scale
        a, b = np.floor(u).astype(int), np.floor(v).astype(int)
        u, v = u - a, v - b
        u, v = u*u*(3-2*u), v*v*(3-2*v)
        def cell(dx, dy):
            return table[(b + dy) % rows % 256, (a + dx) % 256]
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


def eclipse(sky, cx, cy, radius, battle=False, x=X, y=Y):
    dx, dy = x - cx, y - cy
    r = np.hypot(dx, dy)
    d = r - radius
    nx, ny = dx/(r+.01), dy/(r+.01)
    rays = noise(721, 185*nx, 185*ny, 17)
    plume = noise(912, x, y, 19)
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


def planet(sky, cx, cy, radius, x=X, y=Y):
    dx, dy = x-cx, y-cy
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
    windows = np.random.default_rng(302).random(x.shape)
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


def drift():
    """Long filaments of star-forming gas, continuous across the vertical seam."""
    h = 1024
    y, x = np.indices((h, WIDTH), dtype=float)
    warp = noise(84, x, y, 72, period=h)
    curls = noise(41, x + warp*22, y + warp*42, 56, 7, period=h)
    grain = noise(48, x, y, 7, 4, period=h)
    phase = (y + .58*x + 62*warp + 25*curls) * (2*np.pi/h)
    ridge = np.abs(np.sin(phase))
    depth = sat(.63 + .30*warp + .31*curls - ridge*.86)
    core = sat(.85 - ridge*4) * sat(.65 + curls)
    sky = np.array([5, 10, 26]) + light(depth, [51, 69, 132])
    sky += light(core, [41, 92, 132]) + light(depth*sat(.42+grain), [50, 40, 76])
    sky += light(depth*sat(-np.cos(phase)), [82, 21, 2])
    rng = np.random.default_rng(437)
    sky += light(rng.power(.55, x.shape) * (rng.random(x.shape) < .0035), [80, 123, 161])
    return combat(sky, x)


def satellite(sky, mask, dx, dy, radius, color):
    d = np.hypot(dx, dy) - radius
    sky[d < 0] = [7, 14, 32]
    lit = sat(.5 + (.72*dx + .58*dy)/radius)
    sky += light((glow(d, 1.4) + .22*glow(d, 7))*lit, color)
    np.maximum(mask, sat(1-d/22), out=mask)


def ringed_giant(sky, mask, x, y):
    # Project bands onto a tilted sphere. The back half of the rings goes behind it.
    u, v = .94*x - .342*y, .342*x + .94*y
    d = np.hypot(u, v) - 138
    z = np.sqrt(np.maximum(0, 138**2 - u*u - v*v))
    haze = noise(310, u, v, 28, 4)
    bands = noise(74, u*.08, v - .22*z + 3*haze, 8, 5)
    sun = sat((u - .64*v + .31*z)/152)
    sky[d < 0] = [11, 13, 34]
    sky += light((d < 0)*sun*sat(.67 + .36*bands), [139, 87, 85])
    sky += light((glow(d, 2) + .36*glow(d, 15))*sun, [196, 125, 80])
    np.maximum(mask, sat(1-d/42), out=mask)
    r = np.hypot(u, v/.235)
    arcs = (sat((r-182)/12) * sat((279-r)/18) * (r % 23 > 2)
            * (.45 + .21*np.sin(r*.62) + .15*np.sin(r*2.72)))
    arcs += .72*glow(r-286, 1.5) + .52*glow(r-170, 3)
    arcs *= ((v > 0) | (d >= 0)) * sat(1 + .25*haze)
    sky += light(arcs, [156, 133, 109])
    np.maximum(mask, sat(arcs*3), out=mask)


def orbit(boss):
    # Transparent margins at both ends leave the slower dust in view across the wrap.
    y, x = np.indices((1536, WIDTH), dtype=float)
    sky = np.zeros((*x.shape, 3))
    mask = np.zeros_like(x)
    if boss:
        y -= 192
        for cx, cy, radius in [(400, 208, 301), (48, 941, 223)]:
            d = np.hypot(x-cx, y-cy) - radius
            sky = eclipse(sky, cx, cy, radius, True, x, y)
            np.maximum(mask, sat((98-d)/70), out=mask)
        plasma = sat(.46 + noise(119, x, y, 46)*.45)
        sky += light(plasma*sat(np.abs(x-400)/365)**2, [37, 16, 46])
        satellite(sky, mask, x-689, y-738, 65, [234, 89, 54])
    else:
        sky = planet(sky, 924, 475, 420, x, y)
        mask = sat((486-np.hypot(x-924, y-475))/52)
        satellite(sky, mask, x-691, y-63, 28, [56, 164, 235])
        satellite(sky, mask, x-630, y-934, 66, [74, 185, 206])
        satellite(sky, mask, x-543, y-975, 11, [103, 166, 220])
        ringed_giant(sky, mask, x-95, y-1280)
    return np.dstack((combat(sky, x), mask*255))


def combat(sky, x):
    edge = sat(np.abs(x-400)/365)**2
    background = np.array([5, 8, 18])
    # Compress highlights, especially at the center and behind the readouts.
    value = .51 + .64*edge
    return background + (sky-6) * value[..., None] / (1 + np.max(sky, axis=2)[..., None]/145)


def save(name, pixels):
    image = Image.fromarray(np.uint8(np.clip(np.round(pixels), 0, 255)))
    image.save(DEST / f"{name}.png", optimize=True)


if __name__ == "__main__":
    DEST.mkdir(parents=True, exist_ok=True)
    save("eclipse", launch(*dust()))
    save("drift", drift())
    save("cruise", orbit(False))
    save("rift", orbit(True))
