"""Turn the elevation models around the Antholz arena into the valley of the game.

    python3 -I tools/bake_valley.py CACHE_DIR assets/valley

Writes relief.png (normal x, normal z, sky visibility), cover.png (forest, rock, canopy height)
and sun.png (sunlight per preset), all in polar maps around the arena whose radius grows with
the square root of the distance. Also writes raw floats into the cache for tools/bake_valley.gd.
"""
import math, pathlib, sys
import numpy as np
from PIL import Image

LAT, LON, ZOOM, REACH = 46.8862, 12.1586, 13, 4
EAST, NORTH = 740636, 5197362
TURN = math.radians(20)  # Game north is 20 degrees west of grid north, so the valley opens at sunset.
CENTER_Z = 47.8
RADIUS = 12500.0
SIZE = 2048
SUNS = [(150, 29), (257, 8), (316, 60)]  # Clear, golden hour, night. Same as scripts/atmosphere.gd.


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mosaic(folder, part, size, reach, step):
    rows = []
    for j in range(reach - step, -reach - 1, -step):
        rows.append(np.hstack([np.asarray(Image.open(folder / f"{part}_{size}_{i}_{j}.tif")) for i in range(-reach, reach, step)]))
    return np.vstack(rows).astype(np.float32)


def bilinear(grid, x, y):
    x = np.clip(x, 0, grid.shape[1] - 1.001)
    y = np.clip(y, 0, grid.shape[0] - 1.001)
    i, j = x.astype(np.int32), y.astype(np.int32)
    u, v = (x - i).astype(np.float32), (y - j).astype(np.float32)
    return (grid[j, i] * (1 - u) + grid[j, i + 1] * u) * (1 - v) + (grid[j + 1, i] * (1 - u) + grid[j + 1, i + 1] * u) * v


def terrarium(cache):
    n = 2 ** ZOOM
    x = int((LON + 180) / 360 * n)
    y = int((1 - math.asinh(math.tan(math.radians(LAT))) / math.pi) / 2 * n)
    rows = []
    for j in range(y - REACH, y + REACH + 1):
        rows.append(np.hstack([np.asarray(Image.open(cache / "dem" / f"{ZOOM}_{i}_{j}.png").convert("RGB")).astype(np.float32) for i in range(x - REACH, x + REACH + 1)]))
    a = np.vstack(rows)
    h = a[..., 0] * 256 + a[..., 1] + a[..., 2] / 256 - 32768
    scale = 156543.03392 * math.cos(math.radians(LAT)) / n
    cx = ((LON + 180) / 360 * n - x + REACH) * 256
    cy = ((1 - math.asinh(math.tan(math.radians(LAT))) / math.pi) / 2 * n - y + REACH) * 256
    twist = math.radians(2.307)  # Grid north against true north.
    return lambda e, m: bilinear(h, cx + (e * math.cos(twist) + m * math.sin(twist)) / scale, cy - (-e * math.sin(twist) + m * math.cos(twist)) / scale)


def blur(a, n):
    for axis in (0, 1):
        pad = [(0, 0), (0, 0)]
        pad[axis] = (n + 1, n)
        c = np.cumsum(np.pad(a, pad, mode="edge"), axis=axis, dtype=np.float64)
        hi = np.take(c, np.arange(2 * n + 1, c.shape[axis]), axis)
        lo = np.take(c, np.arange(0, c.shape[axis] - 2 * n - 1), axis)
        a = ((hi - lo) / (2 * n + 1)).astype(np.float32)
    return a


def main(cache, target):
    target.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(7)
    far = terrarium(cache)
    axis = np.arange(-8000 + 2.5, 8000, 5, dtype=np.float32)
    east, north = np.meshgrid(axis, axis[::-1])
    ground = mosaic(cache / "lidar", "ground", "wide", 8000, 4000)
    surface = mosaic(cache / "lidar", "surface", "wide", 8000, 4000)
    void = (ground < 0) | (surface < 0)
    seam = np.clip(blur(void.astype(np.float32), 12) * 2, 0, 1)
    tiles = far(east, north)
    ground = np.where(void, tiles, ground) * (1 - seam) + tiles * seam
    surface = np.where(void, tiles, surface) * (1 - seam) + tiles * seam
    canopy = np.clip(surface - ground, 0, 35)
    base = float(ground[1600 - 4:1600 + 4, 1600 - 4:1600 + 4].mean())
    near_ground = mosaic(cache / "lidar", "ground", "near", 2000, 2000)
    near_surface = mosaic(cache / "lidar", "surface", "near", 2000, 2000)
    near_canopy = np.clip(near_surface - near_ground, 0, 35)

    def wide(grid, e, m):
        return bilinear(grid, (e + 8000) / 5 - .5, (8000 - m) / 5 - .5)

    def close(grid, e, m):
        return bilinear(grid, (e + 2000) / 2.5 - .5, (2000 - m) / 2.5 - .5)

    def height(e, m, grid, tight):
        out = np.where(np.maximum(abs(e), abs(m)) < 7950, wide(grid, e, m), far(e, m))
        return np.where(np.maximum(abs(e), abs(m)) < 1950, close(tight, e, m), out) - base

    def to_map(x, z):
        # Game x and z, relative to the arena, to metres east and north.
        c, s = math.cos(TURN), math.sin(TURN)
        return x * c + z * s, x * s - z * c

    # Slope at the scale of a snowpack decides where rock shows.
    soft = blur(ground, 2)
    gy, gx = np.gradient(soft, 5)
    steep = np.degrees(np.arctan(np.hypot(gx, gy)))
    fine = np.degrees(np.arctan(np.hypot(*np.gradient(ground, 5)[::-1])))
    grain = blur(rng.standard_normal(ground.shape).astype(np.float32), 3) * 7
    south = np.clip(gy / (np.hypot(gx, gy) + .05), -1, 1)  # Rows run south: uphill to the north faces the sun.
    rock = smooth(43, 56, steep * .55 + fine * .45 + grain * 5 - 4 * south)
    rock *= 1 - .8 * smooth(-3, -14, ground - blur(ground, 6))  # Gullies stay filled.
    woods = smooth(2, 7, blur(canopy, 1)) * smooth(2450, 2250, ground)

    # Shadows of the mountains: the highest angle toward the sun, by shifting the whole map.
    coarse = surface[::2, ::2]
    lit = []
    for azimuth, elevation in SUNS:
        a = math.radians(azimuth) - TURN
        dx, dy = math.sin(a), -math.cos(a)
        top = np.full(coarse.shape, -9.0, np.float32)
        s = 2.0
        while s * 10 < 2600 / math.tan(math.radians(elevation)) and s < 1100:
            i, j = round(dx * s), round(dy * s)
            y0, y1 = max(0, -j), min(1600, 1600 - j)
            x0, x1 = max(0, -i), min(1600, 1600 - i)
            view = top[y0:y1, x0:x1]
            np.maximum(view, (coarse[y0 + j:y1 + j, x0 + i:x1 + i] - coarse[y0:y1, x0:x1]) / (10 * s), out=view)
            s *= 1.012 if s > 80 else 1
            s += 1
        angle = np.degrees(np.arctan(top))
        lit.append(1 - smooth(elevation - .9, elevation + .9, angle))
    sky = np.zeros_like(coarse)
    for k in range(12):
        a = TAU * k / 12
        top = np.zeros_like(coarse)
        for s in (2, 4, 8, 14, 24, 40, 65, 100, 160, 250):
            i, j = round(math.sin(a) * s), round(math.cos(a) * s)
            y0, y1 = max(0, -j), min(1600, 1600 - j)
            x0, x1 = max(0, -i), min(1600, 1600 - i)
            view = top[y0:y1, x0:x1]
            np.maximum(view, (coarse[y0 + j:y1 + j, x0 + i:x1 + i] - coarse[y0:y1, x0:x1]) / (10 * math.hypot(i, j)), out=view)
        sky += np.cos(np.arctan(top)) ** 2 / 12

    grid = (np.arange(SIZE, dtype=np.float32) + .5) / SIZE * 2 - 1
    u, v = np.meshgrid(grid, grid)
    rho = np.hypot(u, v)
    r = RADIUS * np.minimum(rho, 1.42) ** 2
    x, z = u / rho * r, v / rho * r
    e, m = to_map(x, z)
    span = np.maximum(2.5, RADIUS * 2 * rho / SIZE * 2)
    hx = (height(*to_map(x + span, z), surface, near_surface) - height(*to_map(x - span, z), surface, near_surface)) / (2 * span)
    hz = (height(*to_map(x, z + span), surface, near_surface) - height(*to_map(x, z - span), surface, near_surface)) / (2 * span)
    k = 1 / np.sqrt(1 + hx * hx + hz * hz)
    inside = np.maximum(abs(e), abs(m)) < 7900
    half = lambda g, fill: np.where(inside, bilinear(g, (e + 8000) / 10 - .5, (8000 - m) / 10 - .5), fill)
    put = lambda *c: np.stack([np.clip(np.broadcast_to(i, r.shape) * 255 + .5, 0, 255).astype(np.uint8) for i in c], -1)
    out_steep = np.degrees(np.arccos(np.clip(k, 0, 1)))
    trees = np.where(inside, wide(woods, e, m), 0)
    bare = np.where(inside, wide(rock, e, m), smooth(38, 52, out_steep)) * (1 - trees)
    tall = np.where(abs(e) + abs(m) < 2700, close(near_canopy, e, m), np.where(inside, wide(canopy, e, m), 0)) / 35
    Image.fromarray(put(-hx * k * .5 + .5, -hz * k * .5 + .5, half(sky, .9))).save(target / "relief.png")
    Image.fromarray(put(trees, bare, tall)).save(target / "cover.png")
    Image.fromarray(put(*[half(i, 1) for i in lit])).save(target / "sun.png")

    # Tree tops: the highest cell of its neighbourhood.
    c = near_canopy
    peak = c >= 4
    for i in (-1, 0, 1):
        for j in (-1, 0, 1):
            if i or j:
                peak &= c > np.roll(np.roll(c, i, 0), j, 1) - (1e-4 if (i, j) < (0, 0) else 0)
    # Roofs are flat over several cells, crowns are not.
    peak &= c - blur(c, 1) > .5
    row, col = np.nonzero(peak)
    te, tm = (col + .5) * 2.5 - 2000 + rng.uniform(-.9, .9, len(col)), 2000 - (row + .5) * 2.5 + rng.uniform(-.9, .9, len(col))
    cs, sn = math.cos(TURN), math.sin(TURN)
    tx, tz = te * cs + tm * sn, te * sn - tm * cs
    td = np.hypot(tx, tz)
    keep = (td > 60) & (td < 1500)
    trees = np.stack([tx, tz + CENTER_Z, c[row, col], close(near_ground, te, tm) - base], 1)[keep].astype(np.float32)
    trees = trees[np.argsort(td[keep])]
    for ring in (110, 200, 300, 450, 700, 1000, 1500):
        print(f"trees within {ring} m:", int((np.sort(td[keep]) < ring).sum()))
    raw = cache / "raw"
    raw.mkdir(exist_ok=True)
    trees.tofile(raw / "trees.f32")
    # Bare ground around the course, 4 m cells over 1024 m.
    line = (np.arange(257, dtype=np.float32) - 128) * 4
    gx2, gz2 = np.meshgrid(line, line)
    height(*to_map(gx2, gz2), ground, near_ground).astype(np.float32).tofile(raw / "ground.f32")
    # The distant mesh: 384 columns on rings that grow with the distance.
    rings = [207.0]
    while rings[-1] < RADIUS * .98:
        rings.append(rings[-1] * 1.036 + 1)
    angle = np.arange(385) / 384 * TAU
    rr, aa = np.meshgrid(np.array(rings), angle, indexing="ij")
    ex, ez = np.sin(aa) * rr, -np.cos(aa) * rr
    bottom = height(*to_map(ex, ez), ground, near_ground)
    crown = height(*to_map(ex, ez), blur(surface, 1), near_surface)
    y = bottom + (crown - bottom) * smooth(600, 900, rr) * .8
    np.stack([ex, y, ez + CENTER_Z], -1).astype(np.float32).tofile(raw / "far.f32")
    print("arena at", base, "m, rings", len(rings), "rock", round(float(rock.mean()), 3), "woods", round(float(woods.mean()), 3))


TAU = 2 * math.pi
main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
