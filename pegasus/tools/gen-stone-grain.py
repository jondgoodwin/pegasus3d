#!/usr/bin/env python3
"""Make the plain-stone surface of worlds/lodge-stone-sample.ddd: one seamless tile of grain and mottling, no joints.

patterns.rock.granite always draws its blocks' cracks (two blocks a tile at least), which on a single stone reads as
a picture stuck on. This tile has none. Writes worlds/textures/stone-grain.png and stone-grain_n.png (512 x 512, to be
laid at 1.2 m a tile); the materials tint it. Needs numpy and Pillow. Usage: python pegasus/tools/gen-stone-grain.py
"""
import pathlib

import numpy as np
from PIL import Image

N = 512
rng = np.random.default_rng(641)


def noise(size_texels, fall=1.0):
    """Periodic noise with features about size_texels across, zero mean, unit deviation."""
    f = np.fft.fftfreq(N)
    r = np.hypot(f[None, :], f[:, None]) * size_texels
    spectrum = np.fft.fft2(rng.standard_normal((N, N))) * np.exp(-((r - 1.0) ** 2) / (0.5 * fall))
    spectrum[0, 0] = 0
    out = np.fft.ifft2(spectrum).real
    return out / out.std()


mottle = noise(140) * 0.6 + noise(60) * 0.4
blotch = noise(22)
grain = noise(5)
fleck = noise(3)

value = 188 + 14 * mottle + 7 * blotch + 9 * grain
value -= 38 * np.clip(fleck - 1.6, 0, 1)          # sparse dark mineral flecks
value += 30 * np.clip(-fleck - 1.7, 0, 1)         # and light ones
warm = noise(120) * 4                              # warmer and cooler patches
rgb = np.stack([value + warm, value, value - warm], axis=-1)

out = pathlib.Path(__file__).resolve().parent.parent / "worlds" / "textures"
Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8)).save(out / "stone-grain.png", optimize=True)

height = 1.6 * noise(40) + 0.8 * noise(14) + 0.35 * grain      # in texels
dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) / 2
dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) / 2
normal = np.stack([-dx, dy, np.ones_like(dx)], axis=-1)
normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
Image.fromarray(np.round(127.5 + 127.5 * normal).astype(np.uint8)).save(out / "stone-grain_n.png", optimize=True)
print("wrote", out / "stone-grain.png", "and stone-grain_n.png")
