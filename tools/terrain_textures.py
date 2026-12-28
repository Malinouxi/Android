"""Les MATIÈRES DU TERRAIN 3D (sols, murs, roche, filons), calculées avec numpy.

    python3 tools/terrain_textures.py            # écrit assets/terrain/*.png

Chaque matière est une image raccordable de 512 x 512, tirée d'une carte de HAUTEUR :
le relief (normales), les creux sombres et la couleur viennent tous du même dessin.
Deux planches de 2 x 5 images, importées par Godot comme « Texture2DArray » :
  terrain_albedo.png : couleur (RGB) + rugosité (A)
  terrain_normal.png : normale x, y (RG) + creux (B) + brillance propre/métal (A)
L'ordre des couches est celui de l'énumération Layer de scripts/terrain_mesh.gd.
"""
import os
from multiprocessing import Pool

import numpy as np
from PIL import Image

S = 512
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "terrain")
Y, X = np.mgrid[0:S, 0:S] / S


def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(rng, cells):
    grid = rng.random((cells, cells))
    p = np.arange(S) * cells / S
    i = p.astype(int)
    t = p - i
    t = t * t * t * (t * (t * 6 - 15) + 10)
    j = (i + 1) % cells
    top = grid[i][:, i] * (1 - t) + grid[i][:, j] * t
    low = grid[j][:, i] * (1 - t) + grid[j][:, j] * t
    return top * (1 - t)[:, None] + low * t[:, None]


def fbm(rng, first=4, octaves=6, gain=0.5):
    out, amp, total = np.zeros((S, S)), 1.0, 0.0
    for o in range(octaves):
        cells = first * 2 ** o
        if cells > S // 2:
            break
        out += noise(rng, cells) * amp
        total += amp
        amp *= gain
    return out / total


def voronoi(rng, n, jitter=0.8, warp=0.0, squash=1.0):
    """Cellules raccordables sur une grille n x n : (distance au bord, numéro, distance au centre)."""
    px = (np.arange(n)[None, :] + 0.5 + (rng.random((n, n)) - 0.5) * jitter)
    py = (np.arange(n)[:, None] + 0.5 + (rng.random((n, n)) - 0.5) * jitter)
    x, y = X * n, Y * n
    if warp:
        x = x + (fbm(rng, 6, 3) - 0.5) * warp
        y = y + (fbm(rng, 6, 3) - 0.5) * warp
    cx, cy = np.floor(x).astype(int), np.floor(y).astype(int)
    best = np.full((S, S), 9.0)
    second = np.full((S, S), 9.0)
    ident = np.zeros((S, S), int)
    for dy in range(-2, 3):
        for dx in range(-2, 3):
            gx, gy = (cx + dx) % n, (cy + dy) % n
            d = np.hypot(px[gy, gx] + (cx + dx - gx) - x, (py[gy, gx] + (cy + dy - gy) - y) * squash)
            closer = d < best
            second = np.where(closer, best, np.minimum(second, d))
            ident = np.where(closer, gy * n + gx, ident)
            best = np.where(closer, d, best)
    return second - best, ident, best


def masonry(rng, rows, cols, gap, warp=0.004):
    """Des pierres en rangées décalées : (distance au joint en fraction d'image, numéro)."""
    x = (X + (fbm(rng, 8, 3) - 0.5) * warp * 4) % 1.0
    y = (Y + (fbm(rng, 8, 3) - 0.5) * warp * 4) % 1.0
    row = np.minimum((y * rows).astype(int), rows - 1)
    fy = y * rows - row
    dist = np.minimum(fy, 1 - fy) / rows
    ident = np.zeros((S, S), int)
    for r in range(rows):
        widths = 1 + (rng.random(cols) - 0.5) * 0.7
        cuts = np.concatenate([[0], np.cumsum(widths / widths.sum())])
        u = (x + r * 0.5 / cols + rng.random() * 0.3 / cols) % 1.0
        k = np.clip(np.searchsorted(cuts, u, side="right") - 1, 0, cols - 1)
        dx = np.minimum(u - cuts[k], cuts[k + 1] - u)
        here = row == r
        dist = np.where(here, np.minimum(dist, dx), dist)
        ident = np.where(here, r * cols + k, ident)
    return np.maximum(dist - gap, 0), ident


def blur(a, radius):
    for _ in range(2):
        for axis in (0, 1):
            acc = np.zeros_like(a)
            for k in range(-radius, radius + 1):
                acc += np.roll(a, k, axis)
            a = acc / (2 * radius + 1)
    return a


def mix(a, b, t):
    return a + (b - a) * t[..., None]


def rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)]) / 255.0


def ramp(t, *colors):
    t = np.clip(t, 0, 1) * (len(colors) - 1)
    i = np.minimum(t.astype(int), len(colors) - 2)
    table = np.array([rgb(c) for c in colors])
    f = (t - i)[..., None]
    return table[i] * (1 - f) + table[i + 1] * f


def cracks(rng, n, width):
    edge, _, _ = voronoi(rng, n, 1.0, warp=1.4)
    mask = smooth(0.45, 0.62, fbm(rng, 3, 3))
    return (1 - smooth(0, width, edge)) * mask


def finish(height, color, rough, strength, special=None):
    """Hauteur + couleur -> les deux images. « special » : ce qui brille (or, cristal)."""
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    length = np.sqrt(dx * dx + dy * dy + 1)
    cavity = np.clip(1 + (height - blur(height, 9)) * 3.2, 0.25, 1.25)
    fine = np.clip(1 + (height - blur(height, 2)) * 5.0, 0.7, 1.35)
    color = np.clip(color * (0.35 + 0.65 * cavity)[..., None] * fine[..., None], 0, 1)
    special = np.zeros((S, S)) if special is None else special
    a = np.dstack([color, np.clip(rough, 0.05, 1)])
    b = np.dstack([-dx / length * 0.5 + 0.5, -dy / length * 0.5 + 0.5, np.clip(cavity, 0, 1), special])
    return a, b


def earth(rng):
    big, ident, _ = voronoi(rng, 5, 0.95, warp=0.9)
    small, chip, near = voronoi(rng, 18, 0.95, warp=0.5)
    soil = fbm(rng, 4, 7, 0.55)
    tone = rng.random(25)[ident]
    pebbles = (1 - smooth(0.16, 0.30, near)) * smooth(0.86, 0.9, rng.random(18 * 18)[chip])
    h = soil * 0.55 + smooth(0, 0.35, big) * 0.30 + pebbles * 0.16 + smooth(0, 0.2, small) * 0.05
    c = ramp(soil * 0.7 + tone * 0.35, "2c1d17", "4a3226", "634534", "7a5842")
    c = mix(c, rgb("6d5a4c") * (0.75 + 0.4 * soil)[..., None], pebbles * 0.8)
    return finish(h, c, 0.95 - pebbles * 0.2, 16)


def rock(rng):
    big, ident, _ = voronoi(rng, 4, 0.9, warp=0.7, squash=1.5)
    mid, ident2, _ = voronoi(rng, 9, 0.95, warp=0.8, squash=1.4)
    grain = fbm(rng, 6, 7, 0.55)
    facet = rng.random(16)[ident] * 0.5 + rng.random(81)[ident2] * 0.25
    h = facet * 0.7 + smooth(0, 0.16, big) * 0.35 + smooth(0, 0.1, mid) * 0.13 + grain * 0.3
    c = ramp(grain * 0.6 + facet * 0.55, "26252e", "3d3c48", "565563", "74727f")
    return finish(h, c, 0.78 + 0.15 * grain, 11)


def ore(rng, base, deep, light, n, spec_rough):
    """Un filon : des pépites (ou cristaux) facettées, prises dans la roche."""
    a, b = base
    edge, ident, near = voronoi(rng, n, 0.9, warp=0.35)
    vein = smooth(0.50, 0.60, fbm(rng, 3, 4) + 0.10 * rng.random(n * n)[ident])
    lump = smooth(0.05, 0.22, edge) * vein
    angle = rng.random(n * n)[ident] * 6.283
    tilt = np.cos(angle) * np.cos(X * 6.283 * n) + np.sin(angle) * np.cos(Y * 6.283 * n)
    h = lump * (0.75 + 0.12 * tilt) + fbm(rng, 16, 4) * 0.12
    c = ramp(0.45 + 0.28 * tilt + 0.3 * (rng.random(n * n)[ident] - 0.5), deep, light)
    oa, ob = finish(h, c, np.full((S, S), spec_rough), 12, lump)
    m = smooth(0.15, 0.5, lump)[..., None]
    return a * (1 - m) + oa * m, b * (1 - m) + ob * m


def gravel(rng):
    edge, ident, near = voronoi(rng, 22, 0.95, warp=0.4)
    keep = rng.random(22 * 22)[ident]
    stone = smooth(0.08, 0.35, edge) * smooth(0.7, 0.8, keep)
    soil = fbm(rng, 4, 7, 0.55)
    h = soil * 0.45 + stone * 0.22 * keep
    c = ramp(soil, "2a211d", "43362e", "5c4b3f")
    c = mix(c, ramp(keep, "4c443f", "7b7068"), stone * 0.75)
    return finish(h, c, 0.95 - stone * 0.15, 13)


def cobble(rng):
    edge, ident, _ = voronoi(rng, 7, 0.55, warp=0.18)
    tone = rng.random(49)[ident]
    grain = fbm(rng, 8, 6, 0.55)
    dome = smooth(0.0, 0.26, edge)
    crack = cracks(rng, 6, 0.05)
    h = dome * (0.62 + 0.12 * tone) + grain * 0.16 - crack * 0.12
    c = ramp(tone * 0.6 + grain * 0.5, "4a4344", "665c5a", "857870", "9a8d82")
    c = mix(c, rgb("231c1b") * np.ones((S, S, 1)), 1 - smooth(0.0, 0.07, edge))
    return finish(h, c, 0.88 - 0.36 * dome + 0.2 * grain, 11)


def flagstone(rng):
    dist, ident = masonry(rng, 4, 4, 0.002)
    tone = rng.random(16)[ident]
    grain = fbm(rng, 5, 7, 0.55)
    top = smooth(0, 0.016, dist)
    crack = cracks(rng, 5, 0.045)
    h = top * (0.55 + 0.10 * tone) + grain * 0.14 - crack * 0.14
    c = ramp(tone * 0.55 + grain * 0.5, "57525a", "726c72", "8f888a", "a69d9a")
    c = mix(c, rgb("1e1a1d") * np.ones((S, S, 1)), 1 - smooth(0, 0.005, dist))
    return finish(h, c, 0.72 - 0.25 * top + 0.25 * grain, 11)


def ashlar(rng):
    dist, ident = masonry(rng, 6, 4, 0.005, 0.005)
    tone = rng.random(24)[ident]
    grain = fbm(rng, 7, 6, 0.6)
    chip = smooth(0.58, 0.72, fbm(rng, 9, 4))
    top = smooth(0, 0.020, dist - chip * 0.010)
    h = top * (0.62 + 0.22 * tone) + grain * 0.22 - cracks(rng, 6, 0.05) * 0.12
    c = ramp(tone * 0.6 + grain * 0.5, "544a48", "75675f", "938375", "ab9a88")
    c = mix(c, rgb("1d1716") * np.ones((S, S, 1)), 1 - smooth(0, 0.007, dist))
    return finish(h, c, 0.9 - 0.12 * top, 12)


def coping(rng):
    dist, ident = masonry(rng, 4, 2, 0.004, 0.004)
    tone = rng.random(8)[ident]
    grain = fbm(rng, 6, 7, 0.6)
    top = smooth(0, 0.018, dist)
    h = top * (0.6 + 0.1 * tone) + grain * 0.2 - cracks(rng, 5, 0.05) * 0.15
    c = ramp(tone * 0.4 + grain * 0.6, "38343c", "4c474e", "635c61", "787074")
    c = mix(c, rgb("141114") * np.ones((S, S, 1)), 1 - smooth(0, 0.007, dist))
    return finish(h, c, 0.86 - 0.1 * top, 11)


def planks(rng):
    rows = 8
    y = Y * rows
    row = y.astype(int) % rows
    fy = y - np.floor(y)
    shift = rng.random(rows)
    u = (X + shift[row]) % 1.0
    joint = np.minimum(u, 1 - u) * rows
    dist = np.minimum(np.minimum(fy, 1 - fy), joint)
    long_grain = fbm(rng, 4, 3)
    # Les veines suivent la planche : un bruit très étiré le long de x.
    p = np.array([noise(rng, 64)[:, k % S] for k in (3, 77, 191, 333)])
    wave = p[0][:, None] * 0.6 + p[1][:, None] * 0.4 + (long_grain - 0.5) * 0.5
    veins = 0.5 + 0.5 * np.sin(wave * 30 + long_grain * 9)
    tone = rng.random(rows)[row]
    top = smooth(0.02, 0.10, dist)
    h = top * (0.6 + 0.08 * tone) + veins * 0.06
    c = ramp(tone * 0.5 + veins * 0.25 + long_grain * 0.3, "3a2418", "5a3a26", "7b5236", "946846")
    nail = np.hypot((u - 0.03) * rows, fy - 0.5) < 0.07
    c = np.where(nail[..., None], rgb("2a2a30"), c)
    return finish(h + nail * 0.05, c, 0.75 - 0.15 * veins, 9)


def build(index):
    """Une couche, dans l'ordre de TerrainMesh.Layer (chacune a sa graine : résultat stable)."""
    rng = np.random.default_rng
    return [lambda: earth(rng(11)), lambda: rock(rng(23)),
            lambda: ore(rng(31), earth(rng(11)), "7a4a08", "ffd65a", 12, 0.32),
            lambda: ore(rng(47), rock(rng(23)), "2430a0", "8fd4ff", 9, 0.15),
            lambda: gravel(rng(53)), lambda: cobble(rng(61)), lambda: flagstone(rng(71)),
            lambda: ashlar(rng(83)), lambda: coping(rng(97)), lambda: planks(rng(101))][index]()


def main():
    with Pool() as pool:
        layers = pool.map(build, range(10), chunksize=1)
    os.makedirs(OUT, exist_ok=True)
    for index, name in enumerate(["terrain_albedo", "terrain_normal"]):
        sheet = np.zeros((S * 5, S * 2, 4))
        for i, layer in enumerate(layers):
            y, x = divmod(i, 2)
            sheet[y * S:(y + 1) * S, x * S:(x + 1) * S] = layer[index]
        Image.fromarray((np.clip(sheet, 0, 1) * 255 + 0.5).astype(np.uint8)).save(
            os.path.join(OUT, name + ".png"), compress_level=7)
    # Le bruit doux des shaders (lave, portail, relief de la roche).
    r = np.random.default_rng(7)
    n = np.dstack([fbm(r, 4, 5), fbm(r, 4, 5), fbm(r, 4, 5)])[::2, ::2]
    Image.fromarray((np.clip((n - 0.5) * 1.6 + 0.5, 0, 1) * 255).astype(np.uint8)).save(
        os.path.join(OUT, "noise.png"), optimize=True)


if __name__ == "__main__":
    main()
