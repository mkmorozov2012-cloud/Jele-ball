"""Render Poly Haven trees into impostor atlases for the forest (two side views, RGBA).

    bvenv/bin/python tree_impostors.py -- <models dir> <out dir> name [name...]
Writes <out>/<name>.png (1024x1024: left half = front view, right half = side view) and <out>/<name>.json
with the tree's height and width in metres.
"""
import bpy, sys, json, math
from mathutils import Vector

args = sys.argv[sys.argv.index('--') + 1:]
src, out, names = args[0], args[1], args[2:]

import numpy as np
TH = 1024; TW = TH // 2  # one variant tile (portrait 1:2)

def bbox(objs):
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    return [min(p.x for p in pts), max(p.x for p in pts), min(p.y for p in pts), max(p.y for p in pts), min(p.z for p in pts), max(p.z for p in pts)]

for name in names:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=f'{src}/{name}/{name}.gltf')
    meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    x0, x1, y0, y1, z0, z1 = bbox(meshes)
    w, h = x1 - x0, z1 - z0
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'; scene.cycles.samples = 40; scene.cycles.device = 'CPU'
    scene.render.film_transparent = True
    W = int(round(TH * w / h)); scene.render.resolution_x, scene.render.resolution_y = W, TH
    scene.render.image_settings.file_format = 'PNG'; scene.render.image_settings.color_mode = 'RGBA'
    scene.view_settings.view_transform = 'Standard'
    world = bpy.data.worlds.new('w'); scene.world = world; world.use_nodes = True
    world.node_tree.nodes['Background'].inputs[0].default_value = (0.55, 0.62, 0.7, 1)
    world.node_tree.nodes['Background'].inputs[1].default_value = 0.9
    sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN')); scene.collection.objects.link(sun)
    sun.data.energy = 3.2; sun.rotation_euler = (math.radians(50), 0, math.radians(30))
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); scene.collection.objects.link(cam); scene.camera = cam
    cam.data.type = 'ORTHO'; cam.data.clip_end = 1000; cam.data.ortho_scale = max(w, h)
    cam.location = ((x0 + x1) / 2, (y0 + y1) / 2 - 200, (z0 + z1) / 2); cam.rotation_euler = (math.radians(90), 0, 0)
    scene.render.filepath = f'{out}/_{name}.png'
    bpy.ops.render.render(write_still=True)
    im = bpy.data.images.load(scene.render.filepath)
    px = np.array(im.pixels[:], dtype=np.float32).reshape(TH, W, 4)
    col = px[:, :, 3].sum(axis=0) > 0.5
    segs, c = [], 0
    while c < W:  # runs of non-empty columns, gaps of < 4 px are bridged
        if not col[c]: c += 1; continue
        s0 = c
        while c < W and (col[c] or col[c:c + 4].any()): c += 1
        if c - s0 > 20: segs.append((s0, c))
    mpp = h / TH  # metres per pixel
    tiles = []
    for s0, s1 in segs:
        t = np.zeros((TH, TW, 4), np.float32)
        cw = min(TW, s1 - s0); mid = (s0 + s1) // 2
        a = max(0, mid - cw // 2)
        t[:, (TW - cw) // 2:(TW - cw) // 2 + cw] = px[:, a:a + cw]
        rows = np.nonzero(t[:, :, 3].sum(axis=1) > 0.5)[0]
        tiles.append((t, (rows.max() + 1) * mpp))
    atlas = np.concatenate([t for t, _ in tiles], axis=1)
    img = bpy.data.images.new('atlas', atlas.shape[1], TH, alpha=True)
    img.pixels = atlas.ravel().tolist()
    img.filepath_raw = f'{out}/{name}.png'; img.file_format = 'PNG'; img.save()
    meta = [{'w': TW * mpp, 'h': TH * mpp, 'tree': round(float(th), 2)} for _, th in tiles]
    json.dump({'variants': meta}, open(f'{out}/{name}.json', 'w'))
    print('impostor', name, meta)
# NOTE: run tools/bleed_alpha.py on the atlases afterwards (fills transparent texels with leaf colour so
# mipmaps do not get dark fringes).
