"""Pack the scanned building materials into two texture arrays of 4 x 2 layers.

    python3 -I tools/bake_surfaces.py CACHE_DIR assets/surfaces

color.png is normalized to a mean of one half, so the vertex color sets the albedo.
detail.png holds the slope in red and green and the roughness in blue. Order as in scripts/surfaces.gd.
"""
import pathlib, sys
import numpy as np
from PIL import Image

SIZE = 512
LAYERS = [("blue_metal_plate", .7), ("weathered_brown_planks", 1), ("rock_wall_08", .9), ("beige_wall_001", .8),
          ("rock_face_03", 1), ("pine_bark", 1), ("snow_02", .5), ("concrete_wall_006", .9)]


def read(path, mode):
    return np.asarray(Image.open(path).convert(mode).resize((SIZE, SIZE), Image.LANCZOS)).astype(np.float32) / 255


def main(cache, target):
    target.mkdir(parents=True, exist_ok=True)
    color = np.zeros((SIZE * 2, SIZE * 4, 3), np.uint8)
    detail = np.zeros_like(color)
    for i, (name, contrast) in enumerate(LAYERS):
        folder = cache / "material" / name
        c = read(folder / "Diffuse.jpg", "RGB") ** 2.2
        luma = c.mean(-1, keepdims=True)
        # Most of the hue comes from the vertex color. A little stays, because no real surface has just one.
        c = luma / luma.mean() * (.72 + .28 * (c / c.mean((0, 1))) / np.maximum(luma / luma.mean(), 1e-3))
        c = np.clip((1 + (c - 1) * contrast) * .5, 0, 1) ** (1 / 2.2)
        n = read(folder / "nor_gl.jpg", "RGB")
        r = read(folder / "Rough.jpg", "L")
        at = np.s_[i // 4 * SIZE:(i // 4 + 1) * SIZE, i % 4 * SIZE:(i % 4 + 1) * SIZE]
        color[at] = (c * 255 + .5).astype(np.uint8)
        detail[at] = (np.stack([n[..., 0], n[..., 1], r], -1) * 255 + .5).astype(np.uint8)
        print(name, "roughness %.2f" % r.mean())
    Image.fromarray(color).save(target / "color.png")
    Image.fromarray(detail).save(target / "detail.png")


main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
