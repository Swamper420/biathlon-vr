"""Pack what clothes and gloves are made of. One repeat of weave.png is 6 cm, one of folds.png 45 cm.

    python3 -I tools/bake_cloth.py CACHE_DIR assets/cloth

weave.png holds the slope of a stretch knit in red and green and of glove leather in blue and alpha.
folds.png holds the slope of creased fabric in red and green and slow mottling in blue.
"""
import pathlib, sys
import numpy as np
from PIL import Image


def read(path, size):
    return np.asarray(Image.open(path).convert("RGB").resize((size, size), Image.LANCZOS)).astype(np.float32) / 255


def noise(size, low, high, stretch, seed):
    """Seamless band-limited noise. stretch above one draws it out sideways."""
    rng = np.random.default_rng(seed)
    f = np.fft.fftfreq(size) * size
    r = np.hypot(f[None, :] * stretch, f[:, None])
    band = np.exp(-((np.log(np.maximum(r, 1e-3)) - np.log((low * high) ** .5)) / np.log((high / low) ** .5)) ** 2)
    out = np.fft.ifft2(np.fft.fft2(rng.standard_normal((size, size))) * band).real
    return out / out.std()


def main(cache, target):
    target.mkdir(parents=True, exist_ok=True)
    slopes = []
    for name in ("cotton_jersey", "leather_red_02"):
        slope = read(cache / "material" / name / "nor_gl.jpg", 512)[..., :2]
        slope = slope - slope.mean((0, 1))
        slopes.append(np.clip(.5 + slope * .11 / slope.std(), 0, 1))
    Image.fromarray((np.dstack(slopes) * 255 + .5).astype(np.uint8), "RGBA").save(target / "weave.png")
    size = 256
    # Tension folds: sharp crests with soft valleys, mostly across the limb.
    a, b, warp = noise(size, 3, 9, 2.6, 1), noise(size, 6, 18, 1.6, 2), noise(size, 1, 4, 1, 3)
    height = -np.abs(a + warp * .4) * 1.0 - np.abs(b) * .28
    height = (height + np.roll(height, 1, 0) + np.roll(height, 1, 1) + np.roll(height, (1, 1), (0, 1))) / 4
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 2.2
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 2.2
    length = np.sqrt(dx * dx + dy * dy + 1)
    mottle = np.clip(noise(size, 2, 24, 1, 4) * .16 + .5, 0, 1)
    out = np.dstack([-dx / length * .5 + .5, dy / length * .5 + .5, mottle])
    Image.fromarray((out * 255 + .5).astype(np.uint8)).save(target / "folds.png")


main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
