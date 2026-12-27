"""Compose whole branches out of scanned fir twigs, seen from above.

    python3 -I tools/bake_branches.py CACHE_DIR assets/trees

branch_color.png: needles and bark with alpha. branch_shape.png: normal x and y, and how early
snow settles. Four branches of 448 px side by side (three spruces, one bare larch), then a strip of bark.
"""
import math, pathlib, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

W, H, STRIP = 448, 1024, 256
rng = np.random.default_rng(5)
# Left, top, right, bottom and base of the twigs on the 2048 px scan.
TWIGS = [(620, 800, 1330, 1600, 990, 1588), (1290, 900, 1970, 1705, 1620, 1698), (1325, 75, 1930, 760, 1658, 752), (380, 85, 885, 645, 625, 637)]


def load(cache):
    color = Image.open(cache / "fir/twig_diff.png").convert("RGB")
    alpha = Image.open(cache / "fir/twig_alpha.png").convert("L")
    normal = Image.open(cache / "fir/twig_nor_gl.png").convert("RGB")
    out = []
    for l, t, r, b, x, y in TWIGS:
        reach = int(max(y - t, x - l, r - x) * 1.05)
        size = reach * 2
        box = (x - reach, y - reach, x + reach, y + reach)
        a = Image.new("L", (size, size))
        a.paste(alpha.crop((l, t, r, b)), (l - x + reach, t - y + reach))
        out.append((color.crop(box), a, normal.crop(box), reach))
    return out


class Sheet:
    def __init__(self):
        self.color = np.zeros((H, W, 3), np.float32)
        self.alpha = np.zeros((H, W), np.float32)
        self.slope = np.zeros((H, W, 2), np.float32)

    def stamp(self, twig, x, y, angle, length, light, tint):
        color, alpha, normal, reach = twig
        size = max(8, int(length * 2))
        turn = lambda im: np.asarray(im.resize((size, size), Image.LANCZOS).rotate(-math.degrees(angle), Image.BICUBIC)).astype(np.float32) / 255
        a, c, n = turn(alpha), turn(color), turn(normal)
        l, t = int(x - size / 2), int(y - size / 2)
        x0, y0, x1, y1 = max(0, l), max(0, t), min(W, l + size), min(H, t + size)
        if x1 <= x0 or y1 <= y0:
            return
        cut = np.s_[y0 - t:y1 - t, x0 - l:x1 - l]
        put = np.s_[y0:y1, x0:x1]
        a = a[cut][..., None]
        c = c[cut] ** 2.2 * light * tint
        nx, ny = n[cut][..., 0] * 2 - 1, n[cut][..., 1] * 2 - 1
        s, k = math.sin(angle), math.cos(angle)
        turned = np.stack([nx * k + ny * s, -nx * s + ny * k], -1)
        self.color[put] = self.color[put] * (1 - a) + c * a
        self.slope[put] = self.slope[put] * (1 - a) + turned * a
        self.alpha[put] = np.maximum(self.alpha[put], a[..., 0])


def spruce(twigs, sheet, seed):
    r = np.random.default_rng(seed)
    axis = lambda t: (W / 2 + math.sin(t * 3 + seed) * 10, H - 6 - t * (H - 120))
    count = 15
    # From underneath to the top: shaded layers first.
    for layer, light in ((0, .42), (1, .70), (2, 1.0)):
        for i in range(count):
            t = (i + r.uniform(-.2, .2)) / count
            if t < .06 + .06 * layer:
                continue
            for side in (-1, 1):
                reach = (W * .47) * min(1, .45 + t * 1.6) * (1 - max(0, t - .35) / .65 * .80) * r.uniform(.78, 1.06) * (1, .86, .62)[layer]
                lean = side * math.radians(r.uniform(48, 66) - 18 * t)
                x, y = axis(max(t, 0))
                steps = max(1, int(reach / 62))
                for k in range(steps):
                    d = reach * (k + .15) / steps
                    size = min(120, reach * .72) * r.uniform(.85, 1.15)
                    tint = np.array([r.uniform(.80, 1.02), r.uniform(.88, 1.04), r.uniform(.85, 1.15)], np.float32)
                    sheet.stamp(twigs[r.integers(4)], x + math.sin(lean) * d, y - math.cos(lean) * d,
                                lean + side * r.uniform(-.25, .3), size, light * r.uniform(.8, 1.1), tint)
        for i in range(12):
            t = i / 12
            x, y = axis(t)
            sheet.stamp(twigs[r.integers(4)], x, y, r.uniform(-.2, .2), 105, light * r.uniform(.85, 1.1), np.ones(3, np.float32))


def larch(sheet, seed):
    r = np.random.default_rng(seed)
    big = Image.new("L", (W * 3, H * 3))
    pen = ImageDraw.Draw(big)

    def grow(x, y, angle, length, width):
        steps = max(2, int(length / 26))
        for i in range(steps):
            angle += r.uniform(-.10, .10)
            nx, ny = x + math.sin(angle) * length / steps, y - math.cos(angle) * length / steps
            w = width * (1 - .7 * i / steps)
            pen.line((x * 3, y * 3, nx * 3, ny * 3), fill=255, width=max(1, int(w * 3)))
            if width > 1.0 and i > 0:
                side = 1 if (i % 2) else -1
                grow(nx, ny, angle + side * r.uniform(.6, 1.1), length * r.uniform(.22, .40) * (1 - .5 * i / steps), width * .5)
            elif r.random() < .8:  # Spur shoots.
                pen.ellipse((nx * 3 - 4, ny * 3 - 4, nx * 3 + 4, ny * 3 + 4), fill=255)
            x, y = nx, ny

    grow(W / 2, H - 4, 0, H - 60, 7)
    a = np.asarray(big.resize((W, H), Image.LANCZOS)).astype(np.float32) / 255
    noise = np.asarray(Image.fromarray((r.random((H // 4, W // 4)) * 255).astype(np.uint8)).resize((W, H))).astype(np.float32) / 255
    sheet.color[:] = np.array([.115, .080, .052]) * (.6 + .8 * noise[..., None])
    sheet.alpha[:] = np.clip(a * 1.5, 0, 1)


def soft(a, radius):
    return np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(radius))).astype(np.float32) / 255


def main(cache, target):
    target.mkdir(parents=True, exist_ok=True)
    twigs = load(cache)
    color = np.zeros((H, W * 4 + STRIP, 4), np.float32)
    shape = np.zeros((H, W * 4 + STRIP, 3), np.float32) + .5
    for i in range(4):
        sheet = Sheet()
        larch(sheet, 40) if i == 3 else spruce(twigs, sheet, i + 1)
        noise = np.asarray(Image.fromarray((rng.random((40, 18)) * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC)).astype(np.float32) / 255
        lumps = np.asarray(Image.fromarray((rng.random((128, 56)) * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC)).astype(np.float32) / 255
        # Snow bridges the needles where they are dense, and leaves the tips free.
        dense = soft(sheet.alpha, 13 if i < 3 else 3)
        snow = np.clip((dense - .22) * 1.9, 0, 1) * (.62 + .55 * noise) * (.80 + .4 * lumps) if i < 3 else np.clip(dense * 1.6, 0, 1) * (.25 + .6 * noise)
        snow = soft(np.clip(snow, 0, 1), 2.5)
        gy, gx = np.gradient(soft(snow, 4))
        pillow = np.stack([-gx, gy], -1) * 22
        mixing = np.clip((snow - .35) * 5, 0, 1)[..., None]
        slope = np.clip(sheet.slope * (1 - mixing) + pillow * mixing, -1, 1)
        at = np.s_[:, i * W:(i + 1) * W]
        # Spread the color under the edge, so that mipmaps do not bleed black.
        weight = soft(sheet.alpha, 9)[..., None] + 1e-3
        spread = np.stack([soft(np.clip(sheet.color[..., k] * 2 * sheet.alpha, 0, 1), 9) for k in range(3)], -1) / 2 / weight
        a = sheet.alpha[..., None]
        color[at] = np.concatenate([np.clip(sheet.color * a + spread * (1 - a), 0, 1) ** (1 / 2.2), a], -1)
        shape[at] = np.concatenate([slope * .5 + .5, snow[..., None]], -1)
    bark = np.asarray(Image.open(cache / "fir/bark_diff.png").convert("RGB").resize((STRIP, H), Image.LANCZOS)).astype(np.float32) / 255
    ridges = np.asarray(Image.open(cache / "fir/bark_nor_gl.png").convert("RGB").resize((STRIP, H), Image.LANCZOS)).astype(np.float32) / 255
    color[:, W * 4:] = np.concatenate([bark, np.ones((H, STRIP, 1), np.float32)], -1)
    shape[:, W * 4:, :2] = ridges[..., :2]
    shape[:, W * 4:, 2] = 0
    Image.fromarray((color * 255 + .5).astype(np.uint8)).save(target / "branch_color.png")
    Image.fromarray((np.clip(shape, 0, 1) * 255 + .5).astype(np.uint8)).save(target / "branch_shape.png")


main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
