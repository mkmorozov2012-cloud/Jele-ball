"""Fill fully transparent texels of RGBA PNGs with the mean colour of the opaque ones (no dark mip fringes).
    python tools/bleed_alpha.py public/assets/trees/*.png
"""
import sys
import numpy as np
from PIL import Image

for p in sys.argv[1:]:
    a = np.asarray(Image.open(p).convert('RGBA')).astype(np.float32)
    solid = a[..., 3] > 128
    mean = a[solid][:, :3].mean(axis=0)
    a[~solid, :3] = mean
    Image.fromarray(a.astype(np.uint8)).save(p, optimize=True)
    print(p, mean.round())
