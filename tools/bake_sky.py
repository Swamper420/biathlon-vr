"""Bake the photographed skies into upper hemisphere panoramas without their sun.

    python3 -I tools/bake_sky.py CACHE_DIR assets/sky

Each HDR becomes one JPEG-sized panorama: azimuth across, elevation from the zenith down to
the horizon. Color is stored as sqrt(value / PEAK), with the sun in the middle column, so
alpine_sky.gdshader can turn it to face the light and draw the disc itself.
"""
import math, pathlib, sys
import numpy as np
from PIL import Image

SKIES = {"clear": "autumn_field_puresky", "golden": "wasteland_clouds_puresky", "snow": "mud_road_puresky", "night": "qwantani_moon_noon_puresky"}
PEAK = 4.0
# Brightest value far from the sun, then the wide and the tight part of its glow.
GLARE = {"clear": (.75, 1.2, 9)}


def load_hdr(path):
    data = path.read_bytes()
    at = data.index(b"\n\n") + 2
    end = data.index(b"\n", at)
    size = data[at:end].split()
    height, width = int(size[1]), int(size[3])
    raw = np.frombuffer(data, np.uint8, offset=end + 1)
    out = np.empty((height, width, 4), np.uint8)
    p = 0
    for y in range(height):
        p += 4
        for c in range(4):
            x = 0
            while x < width:
                n = int(raw[p])
                if n > 128:
                    out[y, x:x + n - 128, c] = raw[p + 1]
                    x += n - 128
                    p += 2
                else:
                    out[y, x:x + n, c] = raw[p + 1:p + 1 + n]
                    x += n
                    p += 1 + n
    scale = np.ldexp(1.0, out[..., 3].astype(int) - 136)
    return (out[..., :3] * scale[..., None]).astype(np.float32)


def main(cache, target):
    target.mkdir(parents=True, exist_ok=True)
    for name, source in SKIES.items():
        rgb = load_hdr(cache / "sky" / f"{source}.hdr")
        h, w, _ = rgb.shape
        luma = rgb @ np.array([.2126, .7152, .0722], np.float32)
        top = luma[: h // 2]
        y, x = np.unravel_index(top.argmax(), top.shape)
        rows = (np.arange(h // 2) + .5) / h * math.pi
        weight = np.sin(rows)[:, None]
        mean = (rgb[: h // 2] * weight[..., None]).sum((0, 1)) / (weight.sum() * w)
        print(f"{name}: sun at {90 - 180 * (y + .5) / h:.1f} deg, peak {top.max():.0f}, median {np.median(top):.3f}, mean {mean}, horizon {rgb[h // 2 - 12:h // 2 - 4].mean((0, 1))}")
        rgb = np.roll(rgb[: h // 2], w // 2 - x, axis=1)
        # Expose every sky so that its median sits at the same level; the presets set the energy.
        rgb = rgb * (.35 / np.median(top))
        if name in GLARE:
            # The camera's own flare is much wider than what an eye sees around the sun.
            el = math.pi / 2 - rows[:, None]
            az = (np.arange(w)[None, :] + .5 - w / 2) / w * 2 * math.pi
            sun = math.pi / 2 - rows[y]
            away = np.degrees(np.arccos(np.clip(np.sin(el) * math.sin(sun) + np.cos(el) * math.cos(sun) * np.cos(az), -1, 1)))
            floor, wide, tight = GLARE[name]
            cap = floor + wide * np.exp(-away / 9) + tight * np.exp(-away / .9)
            bright = rgb.max(-1)
            rgb = rgb * np.minimum(1, cap / np.maximum(bright, 1e-6))[..., None]
        code = np.sqrt(np.clip(rgb / PEAK, 0, 1))
        code += (np.random.default_rng(1).random(code.shape, np.float32) - .5) / 255
        Image.fromarray((np.clip(code, 0, 1) * 255 + .5).astype(np.uint8)).save(target / f"{name}.webp", quality=93, method=4)


main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
