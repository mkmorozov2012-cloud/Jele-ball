"""Make game-ready props from the Poly Haven glTFs: keep one variant, centre it, decimate, export GLB.
Run: python decimate_props.py -- tools/cache/models public/assets/props [names...]
"""
import sys, bpy
from mathutils import Vector

src, out = sys.argv[sys.argv.index('--') + 1:][:2]
# name -> (keep(node_name) predicate, target triangles)
JOBS = {
    'fire_hydrant': (lambda n: 'aged' not in n, 1800),
    'metal_trash_can': (lambda n: 'rust' in n, 1500),
    'utility_box_01': (lambda n: True, 900),
    'planter_box_01': (lambda n: True, 1500),
    'street_lamp_01': (lambda n: True, 2500),
    'painted_wooden_bench': (lambda n: True, 700),
    'outdoor_table_chair_set_01': (lambda n: True, 2500),
    'potted_plant_02': (lambda n: True, 2500),
    'trashbag': (lambda n: True, 600),
    'concrete_road_barrier': (lambda n: True, 400),
}
only = sys.argv[sys.argv.index('--') + 3:]  # optional names to rebuild
if only: JOBS = {k: v for k, v in JOBS.items() if k in only}

def tris(objs):
    return sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs)

for name, (keep, target) in JOBS.items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=f'{src}/{name}/{name}.gltf')
    for o in list(bpy.data.objects):
        if o.type == 'MESH' and not keep(o.name):
            bpy.data.objects.remove(o, do_unlink=True)
    meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    bpy.ops.object.select_all(action='DESELECT')
    for o in meshes: o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # centre on x/z (glTF), keep the base on the ground
    pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
    cx = (min(p.x for p in pts) + max(p.x for p in pts)) / 2
    cy = (min(p.y for p in pts) + max(p.y for p in pts)) / 2
    before = tris(meshes)
    ratio = min(1.0, target / max(1, before))
    for o in meshes:
        o.location.x -= cx; o.location.y -= cy
        if ratio < 1:
            m = o.modifiers.new('dec', 'DECIMATE'); m.ratio = ratio
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier='dec')
    for o in bpy.data.objects:
        if o.type != 'MESH': bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.export_scene.gltf(filepath=f'{out}/{name}.glb', export_format='GLB', export_image_format='JPEG', export_jpeg_quality=85)
    print(name, before, '->', tris([o for o in bpy.data.objects if o.type == 'MESH']))
