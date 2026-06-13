"""Duelverse procedural texture generator (source of truth for the tropical
PBR sets in assets/textures/).

Bakes SEAMLESS, tiling PBR sets the maps load through MapBase.pbr_mat():
  <id>_color.jpg  <id>_normalgl.jpg  <id>_roughness.jpg  [<id>_emission.jpg]
1024x1024 RGB JPEG, matching the existing ambientCG sets so triplanar mapping
just works. Everything tiles because every noise layer is built on a periodic
lattice and normals use wrap-around differences.

Run:  python3 tools/gen_textures.py            # all surfaces
      python3 tools/gen_textures.py sand_beach # one surface
      python3 tools/gen_textures.py --size 512 # faster preview

See docs/superpowers/specs/2026-06-13-tropical-art-foundation-design.md.
"""
from __future__ import annotations

import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
TEX_DIR = os.path.join(ROOT, "assets", "textures")
TAU = 2.0 * np.pi


# --- tileable noise primitives -----------------------------------------------

def value_noise(size: int, period: int, rng: np.random.Generator) -> np.ndarray:
    """Smooth value noise on a `period`x`period` lattice, upsampled to size with
    wrap so it tiles seamlessly."""
    period = max(2, int(period))
    g = rng.random((period, period)).astype(np.float32)
    coord = np.linspace(0.0, period, size, endpoint=False).astype(np.float32)
    i0 = np.floor(coord).astype(int) % period
    i1 = (i0 + 1) % period
    f = coord - np.floor(coord)
    f = f * f * (3.0 - 2.0 * f)  # smoothstep
    # interpolate along x first (columns), then y (rows)
    gx = g[:, i0] * (1.0 - f)[None, :] + g[:, i1] * f[None, :]
    out = gx[i0, :] * (1.0 - f)[:, None] + gx[i1, :] * f[:, None]
    return out


def fbm(size: int, base_period: int, octaves: int, rng: np.random.Generator,
        gain: float = 0.5, lacunarity: float = 2.0) -> np.ndarray:
    """Fractal sum of value-noise octaves, normalized to [0,1]. Tileable."""
    out = np.zeros((size, size), np.float32)
    amp, total, period = 1.0, 0.0, float(base_period)
    for _ in range(octaves):
        out += amp * value_noise(size, int(round(period)), rng)
        total += amp
        amp *= gain
        period *= lacunarity
    return out / total


def worley(size: int, period: int, rng: np.random.Generator) -> np.ndarray:
    """Cellular F1 distance field on a periodic lattice (tileable). Returns
    distance in cell units, roughly [0,1]."""
    period = max(2, int(period))
    pts = rng.random((period, period, 2)).astype(np.float32)
    coord = np.linspace(0.0, period, size, endpoint=False).astype(np.float32)
    gx, gy = np.meshgrid(coord, coord)
    cx = np.floor(gx).astype(int)
    cy = np.floor(gy).astype(int)
    best = np.full((size, size), 1e9, np.float32)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            wx = (cx + dx) % period
            wy = (cy + dy) % period
            fx = pts[wy, wx, 0] + (cx + dx)
            fy = pts[wy, wx, 1] + (cy + dy)
            best = np.minimum(best, (gx - fx) ** 2 + (gy - fy) ** 2)
    return np.sqrt(best)


def sample_wrap(field: np.ndarray, x: np.ndarray, y: np.ndarray) -> np.ndarray:
    """Bilinear sample of `field` at float coords (x,y), wrapping at edges."""
    h, w = field.shape
    x0 = np.floor(x).astype(int)
    y0 = np.floor(y).astype(int)
    fx = x - x0
    fy = y - y0
    x0m, x1m = x0 % w, (x0 + 1) % w
    y0m, y1m = y0 % h, (y0 + 1) % h
    f00 = field[y0m, x0m]
    f10 = field[y0m, x1m]
    f01 = field[y1m, x0m]
    f11 = field[y1m, x1m]
    return (f00 * (1 - fx) + f10 * fx) * (1 - fy) + (f01 * (1 - fx) + f11 * fx) * fy


def warp(field: np.ndarray, amount: float, rng: np.random.Generator,
         period: int = 4) -> np.ndarray:
    """Domain-warp a field by low-frequency noise (tileable)."""
    size = field.shape[0]
    coord = np.arange(size, dtype=np.float32)
    gx, gy = np.meshgrid(coord, coord)
    dx = (fbm(size, period, 3, rng) - 0.5) * amount
    dy = (fbm(size, period, 3, rng) - 0.5) * amount
    return sample_wrap(field, gx + dx, gy + dy)


def grid_coords(size: int):
    coord = np.linspace(0.0, 1.0, size, endpoint=False).astype(np.float32)
    return np.meshgrid(coord, coord)  # u, v in [0,1)


# --- conversions -------------------------------------------------------------

def normalize(a: np.ndarray) -> np.ndarray:
    lo, hi = float(a.min()), float(a.max())
    return (a - lo) / (hi - lo + 1e-6)


def height_to_normalgl(height: np.ndarray, strength: float = 1.0) -> np.ndarray:
    """Wrap-around Sobel -> OpenGL (+Y) tangent-space normal map, RGB [0,1].
    `strength` is the typical slope (tan of the angle), made independent of the
    height field's frequency by normalizing against the gradient RMS — so 1.0
    gives ~45 deg relief regardless of how smooth the source noise is."""
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5
    rms = float(np.sqrt(np.mean(gx * gx + gy * gy))) + 1e-6
    scale = strength / rms
    nx = -gx * scale
    ny = gy * scale  # +Y up (OpenGL / normalgl)
    nz = np.ones_like(height)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    return np.stack([nx * inv * 0.5 + 0.5, ny * inv * 0.5 + 0.5, nz * inv * 0.5 + 0.5], -1)


def colorize(t: np.ndarray, low, high) -> np.ndarray:
    low = np.array(low, np.float32)
    high = np.array(high, np.float32)
    t = np.clip(t, 0.0, 1.0)[..., None]
    return low * (1.0 - t) + high * t


def shade(albedo: np.ndarray, height: np.ndarray, amount: float = 0.35) -> np.ndarray:
    """Cheap cavity/AO from height so crevices read darker."""
    ao = normalize(height)
    return np.clip(albedo * (1.0 - amount + amount * ao[..., None]), 0.0, 1.0)


def macro_mottle(size: int, rng: np.random.Generator, amount: float = 0.22) -> np.ndarray:
    """Broad low-frequency tonal variation (multiplier in [1-amount, 1]) so large
    triplanar surfaces don't read as one flat repeating tile."""
    return (1.0 - amount + amount * fbm(size, 3, 3, rng))[..., None]


def specks(size: int, rng: np.random.Generator, density: int, thresh: float,
        color, base: np.ndarray) -> np.ndarray:
    """Sprinkle sparse bright specks (flowers / sand sparkle / grit) into `base`."""
    s = 1.0 - np.clip(worley(size, density, rng) * 2.4, 0.0, 1.0)
    m = np.clip((s - thresh) * 7.0, 0.0, 1.0)[..., None]
    return base * (1.0 - m) + np.array(color, np.float32) * m


# --- surfaces ----------------------------------------------------------------
# Each returns a dict: color(HxWx3), normal(HxWx3), rough(HxW), [emission(HxWx3)].

def sand_beach(size, rng):
    dunes = fbm(size, 5, 4, rng)
    grain = fbm(size, 130, 3, rng)
    _, v = grid_coords(size)
    # Wind ripples, domain-warped so the rows wander instead of being dead straight.
    ripple = 0.5 + 0.5 * np.sin(v * TAU * 22.0 + (warp(fbm(size, 6, 3, rng), 20.0, rng) - 0.5) * 9.0)
    height = 0.5 * dunes + 0.32 * ripple + 0.18 * grain
    t = np.clip(0.4 * dunes + 0.45 * grain + 0.15 * ripple, 0, 1)
    color = colorize(t, (0.72, 0.62, 0.44), (0.96, 0.90, 0.70))
    color = specks(size, rng, 90, 0.84, (1.0, 0.97, 0.85), color)  # shell/quartz sparkle
    color = color * macro_mottle(size, rng, 0.14)
    color = shade(color, height, 0.28)
    rough = np.clip(0.84 + 0.12 * grain, 0, 1)
    return {"color": color, "normal": height_to_normalgl(height, 0.5), "rough": rough}


def grass_tropic(size, rng):
    clump = warp(fbm(size, 6, 5, rng), 28.0, rng)
    blades = fbm(size, 140, 3, rng)
    fine = fbm(size, 320, 2, rng)         # crisp per-blade detail
    patch = fbm(size, 3, 2, rng)          # broad lush/dry variation
    height = 0.5 * clump + 0.35 * blades + 0.15 * fine
    t = np.clip(0.42 * clump + 0.43 * blades + 0.15 * fine, 0, 1)
    green = colorize(t, (0.12, 0.30, 0.08), (0.46, 0.72, 0.24))  # richer, wider ramp
    dry = colorize(t, (0.40, 0.46, 0.18), (0.68, 0.66, 0.34))
    mask = np.clip((patch - 0.52) * 2.5, 0, 1)[..., None]
    color = green * (1 - mask) + dry * mask
    color = specks(size, rng, 64, 0.82, (0.92, 0.86, 0.42), color)  # dry tips / tiny flowers
    color = color * macro_mottle(size, rng, 0.26)
    color = shade(color, height, 0.45)
    rough = np.clip(0.80 + 0.15 * blades, 0, 1)
    return {"color": color, "normal": height_to_normalgl(height, 0.8), "rough": rough}


def dirt_path(size, rng):
    base = warp(fbm(size, 6, 4, rng), 18.0, rng)
    pebbles = 1.0 - np.clip(worley(size, 26, rng) * 1.3, 0, 1)  # bright stone tops
    fine = fbm(size, 110, 2, rng)
    height = 0.5 * base + 0.4 * pebbles + 0.1 * fine
    t = np.clip(0.55 * base + 0.25 * fine + 0.2 * (1 - pebbles), 0, 1)
    color = colorize(t, (0.26, 0.18, 0.11), (0.58, 0.45, 0.30))  # wider earth ramp
    # pebbles slightly lighter/grayer
    pmask = np.clip((pebbles - 0.6) * 3.0, 0, 1)[..., None]
    color = color * (1 - pmask) + np.array([0.52, 0.48, 0.42], np.float32) * pmask
    color = specks(size, rng, 40, 0.8, (0.62, 0.58, 0.5), color)  # scattered grit/gravel
    color = color * macro_mottle(size, rng, 0.18)                 # damp/dry patches
    color = shade(color, height, 0.42)
    rough = np.clip(0.85 + 0.1 * (1 - pebbles), 0, 1)
    return {"color": color, "normal": height_to_normalgl(height, 0.75), "rough": rough}


def jungle_floor(size, rng):
    soil = warp(fbm(size, 8, 4, rng), 20.0, rng)
    litter = 1.0 - np.clip(worley(size, 18, rng) * 1.2, 0, 1)
    flecks = fbm(size, 140, 2, rng)
    height = 0.45 * soil + 0.45 * litter + 0.1 * flecks
    t = np.clip(0.6 * soil + 0.4 * litter, 0, 1)
    color = colorize(t, (0.14, 0.11, 0.07), (0.30, 0.26, 0.15))
    leaf = np.clip((litter - 0.55) * 3.0, 0, 1)[..., None]
    leaf_col = colorize(flecks, (0.22, 0.30, 0.12), (0.40, 0.48, 0.18))
    color = color * (1 - leaf) + leaf_col * leaf
    color = shade(color, height, 0.45)
    rough = np.full((size, size), 0.92, np.float32)
    return {"color": color, "normal": height_to_normalgl(height, 0.6), "rough": rough}


def thatch_roof(size, rng):
    _, v = grid_coords(size)
    rows = 26.0
    row_phase = v * rows
    row_id = np.floor(row_phase).astype(int)
    # per-row vertical offset + brightness so courses read as stacked bundles
    row_rng = rng.random(int(rows) + 2).astype(np.float32)
    row_off = row_rng[row_id % len(row_rng)]
    band = 0.5 + 0.5 * np.cos((row_phase - row_off) * TAU)
    strands = fbm(size, 200, 2, rng)  # fine straw streaks
    height = 0.6 * band + 0.4 * strands
    t = np.clip(0.5 * band + 0.3 * strands + 0.2 * row_off, 0, 1)
    wisps = fbm(size, 380, 2, rng)  # individual straw highlights
    color = colorize(t, (0.38, 0.26, 0.11), (0.84, 0.68, 0.36))  # wider straw ramp
    color = color * (0.84 + 0.16 * wisps[..., None])
    color = color * macro_mottle(size, rng, 0.2)                 # sun-bleached patches
    color = shade(color, band, 0.45)
    rough = np.clip(0.9 + 0.08 * wisps, 0, 1)
    return {"color": color, "normal": height_to_normalgl(height, 0.95), "rough": rough}


def tropic_wood(size, rng):
    u, _ = grid_coords(size)
    planks = 7.0
    plank_phase = u * planks
    plank_id = np.floor(plank_phase).astype(int)
    pf = plank_phase - np.floor(plank_phase)
    # dark groove between planks
    groove = np.clip(np.minimum(pf, 1 - pf) * 6.0, 0, 1)
    # grain runs along the plank (vertical): stretched noise
    grain = fbm(size, 220, 3, rng)  # near-isotropic; stretch via blend with vertical noise
    grain_v = value_noise(size, 8, rng)[:, :]  # broad along-plank tone
    prng = rng.random(int(planks) + 1).astype(np.float32)
    plank_tone = prng[plank_id % len(prng)]
    knots = 1.0 - np.clip(worley(size, 9, rng) * 2.0, 0, 1)
    height = 0.5 * grain + 0.3 * groove + 0.2 * knots
    t = np.clip(0.4 * grain + 0.3 * grain_v + 0.3 * plank_tone, 0, 1)
    streak = fbm(size, 420, 2, rng)  # fine length-wise grain streaks
    color = colorize(t, (0.30, 0.18, 0.09), (0.66, 0.48, 0.28))  # wider warm ramp
    color = color * (0.5 + 0.5 * groove[..., None])              # darker grooves
    color = color * (0.85 + 0.15 * streak[..., None])            # grain shimmer
    kmask = np.clip((knots - 0.7) * 4.0, 0, 1)[..., None]
    color = color * (1 - kmask) + np.array([0.20, 0.12, 0.07], np.float32) * kmask
    color = color * macro_mottle(size, rng, 0.16)               # plank-to-plank tone
    color = shade(color, height, 0.32)
    rough = np.clip(0.68 + 0.22 * grain, 0, 1)
    return {"color": color, "normal": height_to_normalgl(height, 0.7), "rough": rough}


def roof_tile(size, rng):
    """WHITE-ish shingle/tile relief; tinted per-building via pbr_mat tint."""
    u, v = grid_coords(size)
    cols, rows = 12.0, 16.0
    # brick-style half offset each row
    row = np.floor(v * rows).astype(int)
    offset = (row % 2) * 0.5
    cu = (u * cols + offset)
    tile_u = cu - np.floor(cu)
    tile_v = v * rows - np.floor(v * rows)
    # rounded bump per tile, dark grout at edges
    bump = np.clip(1.0 - ((tile_u - 0.5) ** 2 + (tile_v - 0.45) ** 2) * 5.0, 0, 1)
    grout_u = np.clip(np.minimum(tile_u, 1 - tile_u) * 10.0, 0, 1)
    grout_v = np.clip(np.minimum(tile_v, 1 - tile_v) * 12.0, 0, 1)
    grout = np.minimum(grout_u, grout_v)
    wear = fbm(size, 80, 3, rng)
    height = 0.7 * bump * grout + 0.3 * wear
    base = 0.78 + 0.14 * wear  # light grey base so tint shows
    color = np.stack([base, base, base], -1)
    color = color * (0.45 + 0.55 * grout[..., None])  # dark grout lines
    color = shade(color, height, 0.25)
    rough = np.clip(0.62 + 0.2 * wear, 0, 1)
    return {"color": color, "normal": height_to_normalgl(height, 0.95), "rough": rough}


def temple_stone(size, rng):
    u, v = grid_coords(size)
    cols, rows = 5.0, 7.0
    row = np.floor(v * rows).astype(int)
    offset = (row % 2) * 0.5
    cu = u * cols + offset
    bu = cu - np.floor(cu)
    bv = v * rows - np.floor(v * rows)
    seam_u = np.clip(np.minimum(bu, 1 - bu) * 7.0, 0, 1)
    seam_v = np.clip(np.minimum(bv, 1 - bv) * 9.0, 0, 1)
    seam = np.minimum(seam_u, seam_v)
    rough_stone = fbm(size, 70, 4, rng)
    cracks = np.clip(1.0 - worley(size, 22, rng) * 3.0, 0, 1)
    moss = np.clip((fbm(size, 5, 3, rng) - 0.5) * 3.0, 0, 1)
    height = 0.55 * seam + 0.3 * rough_stone + 0.15 * (1 - cracks)
    t = np.clip(0.6 * rough_stone + 0.4 * seam, 0, 1)
    grit = fbm(size, 240, 2, rng)  # fine pitting across each block
    stone = colorize(t, (0.30, 0.29, 0.26), (0.62, 0.60, 0.54))  # wider value range
    stone = stone * (0.46 + 0.54 * seam[..., None])
    stone = stone * (0.9 + 0.1 * grit[..., None])
    mossy = colorize(moss, (0.18, 0.26, 0.12), (0.36, 0.44, 0.20))
    mmask = (moss * (1 - seam))[..., None] * 0.75               # moss settles in seams
    color = stone * (1 - mmask) + mossy * mmask
    color = color * macro_mottle(size, rng, 0.18)               # block-to-block weathering
    color = shade(color, height, 0.42)
    rough = np.clip(0.82 + 0.12 * rough_stone, 0, 1)
    return {"color": color, "normal": height_to_normalgl(height, 0.85), "rough": rough}


def volcanic_rock(size, rng):
    base = warp(fbm(size, 9, 4, rng), 14.0, rng)
    cracks = np.clip(worley(size, 16, rng) * 2.0, 0, 1)  # 0 at crack centers
    crack_line = 1.0 - np.clip(cracks * 1.4, 0, 1)
    fine = fbm(size, 150, 2, rng)
    height = 0.5 * base + 0.4 * cracks + 0.1 * fine
    t = np.clip(0.6 * base + 0.4 * fine, 0, 1)
    color = colorize(t, (0.07, 0.06, 0.06), (0.22, 0.20, 0.19))
    color = color * (0.4 + 0.6 * cracks[..., None])  # darken cracks
    color = shade(color, height, 0.35)
    rough = np.clip(0.88 + 0.1 * base, 0, 1)
    # faint molten glow deep in the cracks
    glow = np.clip((crack_line - 0.45) * 2.5, 0, 1)
    emission = np.stack([glow, glow * 0.32, glow * 0.05], -1)
    return {"color": color, "normal": height_to_normalgl(height, 0.8), "rough": rough,
            "emission": emission}


def water_normal(size, rng):
    """Turquoise water: flat-ish albedo + dual-scale ripple normal. The map's
    water material scrolls this normal; albedo/rough are fallbacks."""
    big = fbm(size, 10, 3, rng)
    small = fbm(size, 40, 3, rng)
    height = 0.65 * big + 0.35 * small
    color = colorize(normalize(height), (0.05, 0.42, 0.46), (0.12, 0.62, 0.62))
    rough = np.full((size, size), 0.08, np.float32)
    return {"color": color, "normal": height_to_normalgl(height, 0.5), "rough": rough}


SURFACES = {
    "sand_beach": sand_beach,
    "grass_tropic": grass_tropic,
    "dirt_path": dirt_path,
    "jungle_floor": jungle_floor,
    "thatch_roof": thatch_roof,
    "tropic_wood": tropic_wood,
    "roof_tile": roof_tile,
    "temple_stone": temple_stone,
    "volcanic_rock": volcanic_rock,
    "water_normal": water_normal,
}

# Fixed per-surface seeds so regeneration is deterministic.
SEEDS = {name: 0x7000 + i * 17 for i, name in enumerate(SURFACES)}


def _save(arr: np.ndarray, path: str, quality: int) -> None:
    img = (np.clip(arr, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)
    if img.ndim == 2:
        img = np.stack([img, img, img], -1)
    Image.fromarray(img, "RGB").save(path, quality=quality)


def build(name: str, size: int) -> None:
    rng = np.random.default_rng(SEEDS[name])
    maps = SURFACES[name](size, rng)
    base = os.path.join(TEX_DIR, name)
    _save(maps["color"], base + "_color.jpg", 92)
    _save(maps["normal"], base + "_normalgl.jpg", 95)
    _save(maps["rough"], base + "_roughness.jpg", 92)
    if "emission" in maps:
        _save(maps["emission"], base + "_emission.jpg", 92)
    extra = " +emission" if "emission" in maps else ""
    print(f"[tex] {name} -> {name}_{{color,normalgl,roughness}}.jpg{extra}")


def main() -> None:
    args = [a for a in sys.argv[1:]]
    size = 1024
    if "--size" in args:
        i = args.index("--size")
        size = int(args[i + 1])
        del args[i:i + 2]
    names = args if args else list(SURFACES)
    os.makedirs(TEX_DIR, exist_ok=True)
    for name in names:
        if name not in SURFACES:
            print(f"[tex] unknown surface: {name}; known: {', '.join(SURFACES)}")
            continue
        build(name, size)


if __name__ == "__main__":
    main()
