"""Rigged, animated character for NOVOGRAD (Blender 5.x headless).

    python make_character.py -- <out.glb> [preview.png]

Body = skin-modifier mesh grown from the skeleton, smoothed, auto-weighted to an
armature. Materials (game contract): Skin, Jacket, Shirt, Pants, Shoes, Hair, Eyes.
Actions: Idle, Walk, Run, Jump, Crouch, Sit. Facing -Y in Blender = +Z in glTF.
"""
import bpy, bmesh, math, sys
from mathutils import Vector

args = sys.argv[sys.argv.index('--') + 1:]
OUT = args[0]
PREVIEW = args[1] if len(args) > 1 else None
FPS = 30

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.fps = FPS


def mat(name, color, rough=0.6, metal=0.0, sheen=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*color, 1)
    b.inputs['Roughness'].default_value = rough
    b.inputs['Metallic'].default_value = metal
    return m


M = dict(Skin=mat('Skin', (0.62, 0.42, 0.32), 0.5), Jacket=mat('Jacket', (0.03, 0.03, 0.035), 0.45),
         Shirt=mat('Shirt', (0.55, 0.08, 0.08), 0.8), Pants=mat('Pants', (0.06, 0.09, 0.16), 0.85),
         Shoes=mat('Shoes', (0.12, 0.08, 0.05), 0.4), Hair=mat('Hair', (0.03, 0.02, 0.015), 0.7),
         Eyes=mat('Eyes', (0.02, 0.02, 0.02), 0.1), EyeWhite=mat('EyeWhite', (0.85, 0.83, 0.8), 0.3),
         Lips=mat('Lips', (0.42, 0.2, 0.17), 0.55))

# ---- skeleton: name -> (head, tail, parent) ; x = character's left, -y = forward
J = {
    'hips': ((0, 0, .96), (0, 0, 1.08), None),
    'spine': ((0, 0, 1.08), (0, 0, 1.28), 'hips'),
    'chest': ((0, 0, 1.28), (0, 0, 1.47), 'spine'),
    'neck': ((0, 0, 1.47), (0, -.01, 1.57), 'chest'),
    'head': ((0, -.01, 1.57), (0, -.01, 1.8), 'neck'),
}
for s, n in ((1, 'L'), (-1, 'R')):
    J.update({
        f'shoulder.{n}': ((s * .04, 0, 1.43), (s * .17, .01, 1.45), 'chest'),
        f'upperarm.{n}': ((s * .19, .01, 1.44), (s * .24, .02, 1.17), f'shoulder.{n}'),
        f'forearm.{n}': ((s * .24, .02, 1.17), (s * .26, -.02, .93), f'upperarm.{n}'),
        f'hand.{n}': ((s * .26, -.02, .93), (s * .265, -.03, .83), f'forearm.{n}'),
        f'thigh.{n}': ((s * .095, 0, .94), (s * .105, -.01, .52), 'hips'),
        f'shin.{n}': ((s * .105, -.01, .52), (s * .11, .02, .1), f'thigh.{n}'),
        f'foot.{n}': ((s * .11, .02, .1), (s * .115, -.13, .03), f'shin.{n}'),
    })

bpy.ops.object.armature_add(location=(0, 0, 0))
arm = bpy.context.active_object
arm.name = 'Rig'
bpy.ops.object.mode_set(mode='EDIT')
eb = arm.data.edit_bones
eb.remove(eb[0])
for name, (h, t, p) in J.items():
    b = eb.new(name)
    b.head, b.tail = Vector(h), Vector(t)
    b.roll = 0
for name, (h, t, p) in J.items():
    if p:
        eb[name].parent = eb[p]
        eb[name].use_connect = (Vector(J[p][1]) - Vector(h)).length < 1e-4
bpy.ops.object.mode_set(mode='OBJECT')

# ---- body from a skin-modified skeleton graph
R = {  # vertex position -> (rx, ry) skin radii
    'pelvis': ((0, 0, .93), (.15, .11)), 'waist': ((0, 0, 1.08), (.135, .095)), 'ribs': ((0, 0, 1.28), (.165, .11)),
    'chest': ((0, -.005, 1.40), (.18, .115)), 'neckb': ((0, 0, 1.49), (.055, .055)), 'neckt': ((0, -.01, 1.58), (.05, .05)),
}
for s, n in ((1, 'L'), (-1, 'R')):
    R.update({
        f'sh{n}': ((s * .19, .01, 1.44), (.065, .06)), f'el{n}': ((s * .24, .02, 1.17), (.045, .045)), f'wr{n}': ((s * .26, -.02, .93), (.035, .03)),
        f'hd{n}': ((s * .265, -.03, .86), (.04, .02)),
        f'hip{n}': ((s * .095, 0, .9), (.085, .085)), f'kn{n}': ((s * .105, -.01, .52), (.058, .058)), f'an{n}': ((s * .11, .02, .1), (.042, .042)),
        f'toe{n}': ((s * .115, -.12, .04), (.045, .03)),
    })
E = [('pelvis', 'waist'), ('waist', 'ribs'), ('ribs', 'chest'), ('chest', 'neckb'), ('neckb', 'neckt')]
for n in 'LR':
    E += [('chest', f'sh{n}'), (f'sh{n}', f'el{n}'), (f'el{n}', f'wr{n}'), (f'wr{n}', f'hd{n}'),
          ('pelvis', f'hip{n}'), (f'hip{n}', f'kn{n}'), (f'kn{n}', f'an{n}'), (f'an{n}', f'toe{n}')]
keys = list(R)
me = bpy.data.meshes.new('BodySkin')
me.from_pydata([R[k][0] for k in keys], [(keys.index(a), keys.index(b)) for a, b in E], [])
body = bpy.data.objects.new('Body', me)
sc.collection.objects.link(body)
bpy.context.view_layer.objects.active = body
body.select_set(True)
sk = body.modifiers.new('skin', 'SKIN')
for i, k in enumerate(keys):
    me.skin_vertices[0].data[i].radius = R[k][1]
me.skin_vertices[0].data[0].use_root = True
sub = body.modifiers.new('sub', 'SUBSURF'); sub.levels = 2
for m in list(body.modifiers):
    bpy.ops.object.modifier_apply(modifier=m.name)
for k in M: body.data.materials.append(M[k])
names = list(M)
for p in body.data.polygons:
    x, y, z = p.center
    if z > 1.5 or (z < .99 and abs(x) > .2 and z > .8):
        p.material_index = names.index('Skin')          # neck, hands
    elif z > .9:
        p.material_index = names.index('Shirt') if (y < -.08 and abs(x) < max(0, (z - 1.0) * .2) and z > 1.0) else names.index('Jacket')  # V of an open jacket
    elif z > .115:
        p.material_index = names.index('Pants')
    else:
        p.material_index = names.index('Shoes')
    p.use_smooth = True

# ---- head, hair, face
bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=.105, location=(0, -.015, 1.68))
head = bpy.context.active_object; head.scale = (.9, 1.02, 1.12)
bpy.ops.object.transform_apply(scale=True); head.data.materials.append(M['Skin']); bpy.ops.object.shade_smooth()
# face shape: taper the jaw to a chin, flatten the back of the skull slightly
bm = bmesh.new(); bm.from_mesh(head.data)
for v in bm.verts:
    z = v.co.z
    if z < 1.665:
        k = max(0.0, min(1.0, (1.665 - z) / 0.1))
        v.co.x *= 1 - 0.28 * k
        if v.co.y < -0.02: v.co.y -= 0.006 * k  # chin forward
    if v.co.y > 0.04: v.co.y -= (v.co.y - 0.04) * 0.25
    if abs(z - 1.69) < 0.03 and v.co.y < -0.06: v.co.y += 0.006  # brow ridge / eye sockets
bm.to_mesh(head.data); bm.free()
bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=.112, location=(0, -.005, 1.705))
hair = bpy.context.active_object; hair.scale = (.92, 1.04, 1.0)
bpy.ops.object.transform_apply(scale=True)
bm = bmesh.new(); bm.from_mesh(hair.data)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < 1.67 - (0.0 if v.co.y > -.05 else -.035)], context='VERTS')
bm.to_mesh(hair.data); bm.free()
hair.data.materials.append(M['Hair']); bpy.ops.object.shade_smooth()
parts = [head, hair]
for s in (1, -1):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=10, radius=.016, location=(s * .036, -.094, 1.69))
    e = bpy.context.active_object; e.scale = (1, .7, .8); bpy.ops.object.transform_apply(scale=True)
    e.data.materials.append(M['EyeWhite']); parts.append(e)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=6, radius=.0075, location=(s * .036, -.1055, 1.69))
    e = bpy.context.active_object; e.scale = (1, .5, 1); bpy.ops.object.transform_apply(scale=True)
    e.data.materials.append(M['Eyes']); parts.append(e)
    bpy.ops.mesh.primitive_cube_add(size=1, location=(s * .037, -.104, 1.713), rotation=(0, s * -.15, 0))
    e = bpy.context.active_object; e.scale = (.03, .008, .0065); bpy.ops.object.transform_apply(scale=True, rotation=True)
    e.data.materials.append(M['Hair']); parts.append(e)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=.02, location=(s * .095, -.01, 1.67))
    ear = bpy.context.active_object; ear.scale = (.4, 1, 1.3); bpy.ops.object.transform_apply(scale=True)
    ear.data.materials.append(M['Skin']); parts.append(ear)
bpy.ops.mesh.primitive_cone_add(vertices=12, radius1=.016, radius2=.004, depth=.04, location=(0, -.118, 1.66), rotation=(math.pi / 2 + .3, 0, 0))
nose = bpy.context.active_object; nose.data.materials.append(M['Skin']); parts.append(nose)
bpy.ops.mesh.primitive_torus_add(major_radius=.017, minor_radius=.0045, location=(0, -.103, 1.627), rotation=(math.pi / 2, 0, 0))
mouth = bpy.context.active_object; mouth.scale = (1.1, 1, .32); bpy.ops.object.transform_apply(scale=True, rotation=True)
mouth.data.materials.append(M['Lips']); parts.append(mouth)
# jacket collar
bpy.ops.mesh.primitive_torus_add(major_radius=.07, minor_radius=.022, location=(0, 0, 1.49))
col = bpy.context.active_object; col.scale = (1.1, 1, 1); bpy.ops.object.transform_apply(scale=True)
col.data.materials.append(M['Jacket']); parts.append(col)
for o in bpy.context.selected_objects: o.select_set(False)
for p in parts: p.select_set(True)
bpy.context.view_layer.objects.active = head
bpy.ops.object.join()
head.name = 'Head'

# ---- skinning: body auto weights, head rigid to the head bone
for o in bpy.context.selected_objects: o.select_set(False)
body.select_set(True); arm.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.parent_set(type='ARMATURE_AUTO')
for o in bpy.context.selected_objects: o.select_set(False)
head.select_set(True); arm.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.parent_set(type='ARMATURE_NAME')
vg = head.vertex_groups['head']
vg.add(range(len(head.data.vertices)), 1.0, 'REPLACE')
# collar belongs to the chest
for v in head.data.vertices:
    if v.co.z < 1.53:
        vg.remove([v.index]); head.vertex_groups['chest'].add([v.index], 1.0, 'REPLACE')

# ---- animation helpers
pb = arm.pose.bones
for b in pb: b.rotation_mode = 'XYZ'


def fwd_sign():
    """+1 if a positive X rotation of the thigh swings the foot forward (-Y)."""
    bpy.context.view_layer.update()
    y0 = (arm.matrix_world @ pb['thigh.L'].tail).y
    pb['thigh.L'].rotation_euler.x = 0.5
    bpy.context.view_layer.update()
    y1 = (arm.matrix_world @ pb['thigh.L'].tail).y
    pb['thigh.L'].rotation_euler.x = 0
    return 1 if y1 < y0 else -1


F = fwd_sign()          # forward swing for limbs
ARM_SIDE = {'L': 1, 'R': -1}


def pose(frame, p):
    """p: bone -> (x, y, z) euler (x is 'forward swing' already sign-corrected) ; 'hips_loc' -> up offset."""
    for b in pb:
        b.rotation_euler = (0, 0, 0)
        b.location = (0, 0, 0)
    for k, v in p.items():
        if k == 'hips_loc':
            pb['hips'].location = (0, v, 0)  # bone-space Y is up for the hips bone
            continue
        x, y, z = v
        pb[k].rotation_euler = (F * x, y, z)
    for b in pb:
        b.keyframe_insert('rotation_euler', frame=frame)
        b.keyframe_insert('location', frame=frame)


def action(name, frames, cyc=True):
    a = bpy.data.actions.new(name)
    a.use_fake_user = True
    arm.animation_data_create()
    arm.animation_data.action = a
    for f, p in frames:
        pose(f, p)
    if cyc:
        for fc in getattr(a, 'fcurves', []):
            for kp in fc.keyframe_points: kp.interpolation = 'BEZIER'
    track = arm.animation_data.nla_tracks.new(); track.name = name
    track.strips.new(name, int(frames[0][0]), a)
    arm.animation_data.action = None
    return a


def arms_down(extra=0.0):
    # upper arms hang slightly out from the body; forearm a little bent
    return {'upperarm.L': (0, 0, -0.08 - extra), 'upperarm.R': (0, 0, 0.08 + extra), 'forearm.L': (0.15, 0, 0), 'forearm.R': (0.15, 0, 0)}


def gait(t, stride, knee, armsw, elbow, lean, bob, crouch=0.0):
    s = math.sin(t * 2 * math.pi)
    c = math.cos(t * 2 * math.pi)
    p = arms_down()
    p['hips_loc'] = -crouch + bob * abs(c)
    p['spine'] = (-lean - crouch * 0.4, 0, 0)
    p['chest'] = (0, 0, 0.08 * s * (stride > .6))
    for n, ph in (('L', 0), ('R', math.pi)):
        sw = math.sin(t * 2 * math.pi + ph)
        p[f'thigh.{n}'] = (stride * sw + crouch * 1.6, 0, 0)
        p[f'shin.{n}'] = (-(knee * max(0, math.sin(t * 2 * math.pi + ph - 1.2)) + 0.12 + crouch * 2.2), 0, 0)
        p[f'foot.{n}'] = (0.2 * max(0, -sw) - crouch * 0.6, 0, 0)
        a = -armsw * sw
        p[f'upperarm.{n}'] = (a, 0, (-0.08 if n == 'L' else 0.08))
        p[f'forearm.{n}'] = (elbow, 0, 0)
    return p


def cycle(name, n, **kw):
    return action(name, [(i, gait(i / n, **kw)) for i in range(n + 1)])


cycle('Walk', 32, stride=.45, knee=.9, armsw=.35, elbow=.35, lean=.04, bob=.03)
cycle('Run', 20, stride=.8, knee=1.7, armsw=.75, elbow=1.3, lean=.22, bob=.06)
cycle('Crouch', 40, stride=.3, knee=.5, armsw=.15, elbow=.6, lean=.1, bob=.01, crouch=.3)
idle = []
for i in range(0, 91, 15):
    b = math.sin(i / 90 * 2 * math.pi)
    p = arms_down(0.02 * b)
    p['chest'] = (0.02 * b, 0, 0); p['head'] = (0, 0.05 * b, 0)
    p['thigh.L'] = (0, 0, 0.03); p['thigh.R'] = (0, 0, -0.03)
    idle.append((i, p))
action('Idle', idle)
jp = arms_down(0.4)
jp.update({'thigh.L': (.9, 0, 0), 'shin.L': (-1.3, 0, 0), 'thigh.R': (.2, 0, 0), 'shin.R': (-.5, 0, 0),
           'upperarm.L': (-.6, 0, -.5), 'upperarm.R': (.4, 0, .5), 'hips_loc': 0})
action('Jump', [(0, jp), (10, jp)])
sp = {'hips_loc': -.45, 'thigh.L': (1.45, 0, .05), 'thigh.R': (1.45, 0, -.05), 'shin.L': (-1.4, 0, 0), 'shin.R': (-1.4, 0, 0),
      'foot.L': (.3, 0, 0), 'foot.R': (.3, 0, 0), 'spine': (.1, 0, 0),
      'upperarm.L': (.9, 0, -.15), 'upperarm.R': (.9, 0, .15), 'forearm.L': (.6, 0, 0), 'forearm.R': (.6, 0, 0)}
action('Sit', [(0, sp), (10, sp)])

bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_animations=True, export_animation_mode='NLA_TRACKS',
                          export_yup=True, export_apply=False, export_skins=True)
print('exported', OUT)

if PREVIEW:
    # T-pose sanity render with the Walk action
    arm.animation_data.action = bpy.data.actions['Walk']
    sc.frame_set(8)
    sc.render.engine = 'CYCLES'; sc.cycles.samples = 32
    sc.render.resolution_x, sc.render.resolution_y = 600, 800
    w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True
    w.node_tree.nodes['Background'].inputs['Color'].default_value = (.5, .52, .55, 1)
    bpy.ops.object.light_add(type='SUN', rotation=(.6, .2, .4)); bpy.context.active_object.data.energy = 4
    bpy.ops.object.camera_add(location=(1.6, -3.2, 1.3), rotation=(math.radians(85), 0, math.radians(27)))
    sc.camera = bpy.context.active_object
    sc.render.filepath = PREVIEW
    bpy.ops.render.render(write_still=True)
