"""Low-detail copies of the car GLBs for distance rendering: everything joined into one mesh and decimated.
Run: python make_car_lods.py -- public/assets/cars
"""
import sys, os, bpy

d = sys.argv[sys.argv.index('--') + 1]
TARGET = 3500
for f in sorted(os.listdir(d)):
    if not f.endswith('.glb') or f.endswith('_lod.glb'): continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(d, f))
    meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    bpy.ops.object.select_all(action='DESELECT')
    for o in meshes: o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = 'LOD'
    n = sum(len(p.vertices) - 2 for p in o.data.polygons)
    m = o.modifiers.new('dec', 'DECIMATE'); m.ratio = min(1, TARGET / n)
    bpy.ops.object.modifier_apply(modifier='dec')
    for x in list(bpy.data.objects):
        if x.type != 'MESH': bpy.data.objects.remove(x, do_unlink=True)
    out = os.path.join(d, f.replace('.glb', '_lod.glb'))
    bpy.ops.export_scene.gltf(filepath=out, export_format='GLB')
    print('LOD', f, n, '->', sum(len(p.vertices) - 2 for p in o.data.polygons))
