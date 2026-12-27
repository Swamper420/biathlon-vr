"""Shrink the renders of tools/bake_trees.gd into the impostor atlas.

    python3 -I tools/finish_trees.py USER_DIR assets/trees
"""
import pathlib, sys
import numpy as np
from PIL import Image, ImageFilter


def main(user, target):
    big = {k: np.asarray(Image.open(user / f"views_{k}.png").convert("RGBA")).astype(np.float32) / 255 for k in (1, 2)}
    alpha = big[1][..., 3:]
    half = lambda a: (a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2]) / 4
    cover = half(alpha)
    for k, name in ((1, "views_color"), (2, "views_shape")):
        value = big[k][..., :3] ** (2.2 if k == 1 else 1)
        mean = half(value * alpha) / np.maximum(cover, 1e-3)
        # Bleed colors outward for the mipmaps.
        fill, weight = mean * cover, cover.copy()
        blurry = lambda a, r: np.stack([np.asarray(Image.fromarray((np.clip(a[..., c], 0, 1) * 255 + .5).astype(np.uint8)).filter(ImageFilter.BoxBlur(r))).astype(np.float32) / 255 for c in range(a.shape[2])], -1)
        spread = blurry(fill, 12) / np.maximum(blurry(weight, 12), 1 / 255)
        mean = np.where(cover > .02, mean, spread)
        out = np.clip(mean, 0, 1) ** (1 / 2.2 if k == 1 else 1)
        if k == 1:
            out = np.concatenate([out, cover], -1)
        Image.fromarray((out * 255 + .5).astype(np.uint8)).save(target / f"{name}.png")
        print(name, out.shape)


main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
