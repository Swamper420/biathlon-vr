"""Bake the two snow surfaces: a groomed trail that has been skied on, and wind-packed wild snow.

    python3 -I tools/bake_snow.py CACHE_DIR assets/snow

Red and green hold the slope, blue the height. groomed.png covers 4 x 4 m with u across the trail.
"""
import math, pathlib, sys
import numpy as np
from PIL import Image

SIZE, METRES = 2048, 4.0
PX = SIZE / METRES
rng = np.random.default_rng(11)


def tile_noise(size, beta, low=1, stretch=(1, 1)):
    f = np.fft.rfft2(rng.standard_normal((size, size)))
    ky = np.fft.fftfreq(size)[:, None] * size * stretch[1]
    kx = np.fft.rfftfreq(size)[None] * size * stretch[0]
    k = np.maximum(np.hypot(kx, ky), 1e-6)
    f *= np.where(k < low, 0, k ** -beta)
    out = np.fft.irfft2(f, (size, size))
    return (out / out.std()).astype(np.float32)


def scan(path, size):
    a = np.asarray(Image.open(path).convert("L").resize((size, size), Image.LANCZOS)).astype(np.float32) / 255
    return a - a.mean()


def pack(height, metres, path, gain=1.0):
    step = 2 * metres / height.shape[0]
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) / step * gain
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) / step * gain
    low, high = np.percentile(height, (.5, 99.5))
    out = np.stack([np.clip(gx, -1, 1) * .5 + .5, np.clip(gy, -1, 1) * .5 + .5, np.clip((height - low) / (high - low), 0, 1)], -1)
    print(path.name, "slope rms %.3f" % np.hypot(gx, gy).std(), "relief %.1f mm" % ((high - low) * 1000))
    Image.fromarray((out * 255 + .5).astype(np.uint8)).save(path)


def cut(height, x, y, angle, length, width, depth):
    """One pass of a ski edge, wrapped around the tile: a groove with crumbs pushed to one side."""
    reach = int((length / 2 + .1) * PX)
    c, s = math.cos(angle), math.sin(angle)
    box_x = int(abs(s) * reach + abs(c) * 30 + 8)
    box_y = int(abs(c) * reach + abs(s) * 30 + 8)
    ix, iy = np.arange(-box_x, box_x), np.arange(-box_y, box_y)
    gx, gy = np.meshgrid(ix / PX, iy / PX)
    along, across = gx * s + gy * c, gx * c - gy * s
    across = across + along * along * .02
    press = np.clip((length / 2 - np.abs(along)) / .45, 0, 1)
    groove = -depth * np.clip(1.25 - np.abs(across) / width * 1.25, 0, 1) ** .6
    ridge = depth * .75 * np.exp(-((across - width * 1.35) / (width * .45)) ** 2)
    rows, cols = np.ix_((iy + int(y * PX)) % SIZE, (ix + int(x * PX)) % SIZE)
    old = height[rows, cols]
    flat = press * np.clip(1.4 - np.abs(across) / width, 0, 1)
    height[rows, cols] = old * (1 - flat * .8) + (groove + ridge) * press


def main(cache, target):
    target.mkdir(parents=True, exist_ok=True)
    u = np.arange(SIZE) / SIZE
    # The comb of the groomer leaves a rib every 27 mm, about 9 mm deep and never perfect.
    wobble = tile_noise(SIZE, 2.2, 1, (1, 3)) * .10
    phase = u[None] * 148 + wobble
    saw = np.abs((phase % 1) * 2 - 1)
    worn = np.clip(tile_noise(SIZE, 1.5, 2) * .28 + .62, .08, 1)
    height = (saw ** .8 - .5) * .0085 * worn
    for _ in range(46):
        side = rng.choice((-1, 1))
        cut(height, rng.uniform(0, 4), rng.uniform(0, 4), side * rng.uniform(.14, .42), rng.uniform(1.1, 2.6), rng.uniform(.011, .026), rng.uniform(.004, .011))
    gy, gx = np.mgrid[-70:70, -70:70] / PX
    r = np.hypot(gx, gy)
    for _ in range(26):  # Pole plants: a pinhole inside the print of the basket.
        x, y = rng.integers(0, SIZE, 2)
        print_ = -.006 * np.exp(-((r - .026) / .011) ** 2) - .012 * np.exp(-(r / .009) ** 2)
        height[np.ix_((np.arange(-70, 70) + y) % SIZE, (np.arange(-70, 70) + x) % SIZE)] += print_ * (gy > -.02 - rng.uniform(0, .05))
    height += scan(cache / "material/snow_02/Displacement.jpg", SIZE) * .010
    height += tile_noise(SIZE, .9, 60) * .00055 + np.clip(tile_noise(SIZE, 1.0, 90) - 1.9, 0, 2) * .0035
    pack(height, METRES, target / "groomed.png")

    size = 1024
    wild = scan(cache / "material/snow_02/Displacement.jpg", size) * .10 + scan(cache / "material/snow_01/Displacement.jpg", size) * .022
    wild += tile_noise(size, 2.1, 2, (1, 2.4)) * .010 + tile_noise(size, 1.1, 40) * .0011
    pack(wild, 3.0, target / "wild.png")


main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
