"""The ground close to the pad, finer than its aerial picture.

The aerial picture of the two kilometres round the pad has a metre to a pixel, which shows as a blur from a
camera near the ground. This cuts its middle out, enlarges it and adds the grain of sand and scrub, lighter and
darker by a few percent at three sizes. The grain is noise, by eye: it adds no knowledge of the place.

    python3 tools/ground_bake.py .cache/sim/textures/starbase_near.jpg starbase_pad.jpg

Publish the new picture and name its address and SHA-256 in Assets.toml.
"""
import sys
import numpy as np
from PIL import Image, ImageFilter

HALF_M = 300.0          # the picture covers this far from the mount, each way
NEAR_HALF_M = 1000.0    # as the aerial picture it is cut from (tools/build_scenes.py)
SIZE = 4096


def hashed(i, j, seed):
    n = (np.asarray(i, np.int64)*374761393 + np.asarray(j, np.int64)*668265263 + seed*974711) & 0xFFFFFFFF
    n = ((n ^ (n >> 13))*1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFFFF)/float(0xFFFFFF)


def noise(x, y, seed):
    xi = np.floor(x).astype(np.int64); yi = np.floor(y).astype(np.int64); fx = x - xi; fy = y - yi
    fx = fx*fx*(3 - 2*fx); fy = fy*fy*(3 - 2*fy)
    return (hashed(xi, yi, seed)*(1 - fx) + hashed(xi + 1, yi, seed)*fx)*(1 - fy) + (hashed(xi, yi + 1, seed)*(1 - fx) + hashed(xi + 1, yi + 1, seed)*fx)*fy


def bake(source, out):
    near = Image.open(source).convert("RGB"); w = near.width; cut = HALF_M/NEAR_HALF_M*w/2
    part = near.crop((round(w/2 - cut), round(w/2 - cut), round(w/2 + cut), round(w/2 + cut))).resize((SIZE, SIZE), Image.BICUBIC)
    part = part.filter(ImageFilter.GaussianBlur(3))         # the squares of the aerial picture's compression
    rgb = np.asarray(part, np.float64)/255.0
    m = (np.arange(SIZE) + 0.5)/SIZE*2*HALF_M; x, y = np.meshgrid(m, m)
    grain = sum(a*(noise(x/s, y/s, k) - 0.5) for k, (s, a) in enumerate(((0.3, 0.26), (1.1, 0.20), (4.5, 0.12), (17.0, 0.06))))
    rgb = np.clip(rgb*(1.0 + grain[..., None]), 0.0, 1.0)
    Image.fromarray((rgb*255).astype(np.uint8), "RGB").save(out, quality=90)


if __name__ == "__main__":
    bake(sys.argv[1], sys.argv[2]); print(sys.argv[2], Image.open(sys.argv[2]).size)
