"""Aircraft and animals for NOVOGRAD (Godot build). Blender 5.x, headless:

    python make_aircraft.py <out_dir>

Aircraft nose points to Blender +Y (= Godot -Z). Materials: Paint (recoloured in game), White, Glass,
Trim, Metal, Lamp. Moving parts are separate objects with the origin at their pivot:
plane: Prop; heli: Rotor, TailRotor. Animals face Blender -Y (= Godot +Z, like the cars and people);
legs are objects Leg_FL/FR/RL/RR with the origin at the hip/shoulder so the game can swing them,
plus Head and Tail. Materials: Fur, Fur2 (belly/accent), Dark (hooves, nose, eyes), Antler.
"""
import bpy, bmesh, math, sys, os
from mathutils import Vector, Matrix

OUT = sys.argv[sys.argv.index('--') + 1] if '--' in sys.argv else sys.argv[1]


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name, color, metal=0.0, rough=0.5, emit=None, coat=0.0, alpha=1.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*color, 1)
    b.inputs['Metallic'].default_value = metal
    b.inputs['Roughness'].default_value = rough
    if coat:
        b.inputs['Coat Weight'].default_value = coat
    if emit:
        b.inputs['Emission Color'].default_value = (*emit, 1)
        b.inputs['Emission Strength'].default_value = 3.0
    if alpha < 1:
        b.inputs['Alpha'].default_value = alpha
    return m


def link(ob):
    bpy.context.scene.collection.objects.link(ob)
    return ob


def loft(name, rings, material, segs=24, cap=True, smooth=2, vertical=False):
    """rings: list of (y, rx, rz, zc[, squash_top]) ellipses along +Y; vertical: (z, rx, ry, yc) along +Z."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    loops = []
    for r in rings:
        y, rx, rz, zc = r[:4]
        top = r[4] if len(r) > 4 else 1.0
        loop = []
        for i in range(segs):
            a = 2 * math.pi * i / segs
            z = math.sin(a) * rz * (top if math.sin(a) > 0 else 1.0)
            loop.append(bm.verts.new((math.cos(a) * rx, zc + z, y) if vertical else (math.cos(a) * rx, y, zc + z)))
        loops.append(loop)
    for l0, l1 in zip(loops, loops[1:]):
        for i in range(segs):
            j = (i + 1) % segs
            bm.faces.new((l0[i], l0[j], l1[j], l1[i]))
    if cap:
        bm.faces.new(list(reversed(loops[0])))
        bm.faces.new(loops[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = link(bpy.data.objects.new(name, me))
    ob.data.materials.append(material)
    if smooth:
        m = ob.modifiers.new('s', 'SUBSURF')
        m.levels = smooth
        m.render_levels = smooth
        apply(ob)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def apply(ob):
    bpy.context.view_layer.objects.active = ob
    for m in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def wing(name, root_y, span, chord_root, chord_tip, thick, sweep, z, material, dihedral=0.0, side=1, vertical=False):
    """Tapered airfoil panel from x=0 to x=side*span (or up for a fin)."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    prof = [(0.0, 0.0), (0.08, 0.6), (0.3, 1.0), (0.6, 0.7), (1.0, 0.05), (0.6, -0.4), (0.3, -0.5), (0.08, -0.35)]
    secs = []
    for s in (0.0, 1.0):
        c = chord_root + (chord_tip - chord_root) * s
        lead = root_y + c * 0.0 - sweep * s
        sec = []
        for f, t in prof:
            yy = lead - f * c
            tt = t * thick * c
            if vertical:
                sec.append(bm.verts.new((tt, yy, z + s * span)))
            else:
                sec.append(bm.verts.new((side * s * span, yy, z + tt + dihedral * s * span)))
        secs.append(sec)
    n = len(prof)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((secs[0][i], secs[0][j], secs[1][j], secs[1][i]))
    bm.faces.new(secs[0])
    bm.faces.new(list(reversed(secs[1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = link(bpy.data.objects.new(name, me))
    ob.data.materials.append(material)
    m = ob.modifiers.new('b', 'BEVEL')
    m.width = 0.01
    m.segments = 2
    apply(ob)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def cyl(name, r, depth, loc, material, rot=(0, 0, 0), verts=16):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=depth, location=loc, rotation=rot, vertices=verts)
    ob = bpy.context.active_object
    ob.name = name
    ob.data.materials.append(material)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def box(name, size, loc, material, bevel=0.02):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = size
    bpy.ops.object.transform_apply(scale=True)
    ob.data.materials.append(material)
    if bevel:
        m = ob.modifiers.new('b', 'BEVEL')
        m.width = bevel
        m.segments = 2
        apply(ob)
    return ob


def glass_by(ob, glass, test):
    """Assign the glass material to faces whose centre passes test(x, y, z)."""
    ob.data.materials.append(glass)
    gi = len(ob.data.materials) - 1
    for p in ob.data.polygons:
        c = p.center
        if test(c.x, c.y, c.z):
            p.material_index = gi


def join(objs, name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    objs[0].name = name
    return objs[0]


def set_origin(ob, p):
    cur = bpy.context.scene.cursor
    cur.location = p
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')


def export(name):
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + '.glb'), export_format='GLB', export_apply=True, export_yup=True)


def materials():
    return dict(
        paint=mat('Paint', (0.6, 0.1, 0.08), 0.4, 0.3, coat=1.0),
        white=mat('White', (0.86, 0.86, 0.84), 0.1, 0.35, coat=0.5),
        glass=mat('Glass', (0.03, 0.05, 0.07), 0.9, 0.05),
        trim=mat('Trim', (0.05, 0.05, 0.055), 0.2, 0.6),
        metal=mat('Metal', (0.6, 0.62, 0.65), 1.0, 0.3),
        tire=mat('Tire', (0.03, 0.03, 0.03), 0.0, 0.9),
        lamp=mat('Lamp', (1, 1, 1), emit=(1, 0.95, 0.85)),
    )


# ---------------------------------------------------------------------------------------- plane
def plane():
    reset()
    M = materials()
    # fuselage: nose at +Y 4.6, tail at -Y 5
    rings = [(4.7, 0.05, 0.05, 1.55), (4.55, 0.38, 0.38, 1.55), (4.2, 0.55, 0.55, 1.55), (3.4, 0.62, 0.66, 1.6),
             (2.4, 0.64, 0.72, 1.65, 1.25), (1.0, 0.64, 0.74, 1.68, 1.35), (-0.2, 0.6, 0.66, 1.66, 1.2), (-1.5, 0.48, 0.52, 1.62),
             (-3.0, 0.3, 0.36, 1.66), (-4.4, 0.13, 0.22, 1.78), (-4.9, 0.05, 0.12, 1.85)]
    fus = loft('Fuselage', rings, M['white'], segs=28)
    glass_by(fus, M['glass'], lambda x, y, z: 0.2 < y < 2.6 and z > 1.95 and (z > 2.2 or abs(x) < 0.55) and not (abs(x) < 0.06))
    parts = [fus]
    # low wings with dihedral, tail plane, fin
    for side in (1, -1):
        parts.append(wing('Wing', 1.9, 5.3, 1.8, 1.0, 0.13, 0.35, 1.05, M['paint'], dihedral=0.08, side=side))
        parts.append(wing('Stab', -3.6, 1.8, 1.0, 0.55, 0.1, 0.3, 1.78, M['paint'], side=side))
    parts.append(wing('Fin', -3.3, 1.5, 1.4, 0.7, 0.1, 0.9, 1.85, M['paint'], vertical=True))
    # stripe and cowling ring
    parts.append(loft('Stripe', [(2.0, 0.66, 0.08, 1.45), (-3.2, 0.31, 0.06, 1.62)], M['paint'], segs=12, smooth=0))
    parts.append(cyl('Spinner', 0.2, 0.35, (0, 4.75, 1.55), M['metal'], rot=(math.pi / 2, 0, 0)))
    # landing gear
    for x in (-1.35, 1.35):
        parts.append(cyl('Strut', 0.05, 1.0, (x, 1.3, 0.7), M['metal'], rot=(0, math.radians(18 * (1 if x > 0 else -1)), 0)))
        parts.append(cyl('Wheel', 0.3, 0.18, (x * 1.12, 1.3, 0.3), M['tire'], rot=(0, math.pi / 2, 0), verts=20))
        parts.append(loft('Fairing', [(1.65, 0.05, 0.05, 0.35), (1.5, 0.14, 0.28, 0.35), (1.0, 0.14, 0.3, 0.35), (0.85, 0.05, 0.08, 0.4)], M['paint'], segs=12))
        parts[-1].location.x = x * 1.12
    parts.append(cyl('NoseStrut', 0.05, 0.9, (0, 3.6, 0.65), M['metal']))
    parts.append(cyl('NoseWheel', 0.22, 0.14, (0, 3.6, 0.22), M['tire'], rot=(0, math.pi / 2, 0), verts=20))
    parts.append(box('NavL', (0.1, 0.2, 0.06), (-5.3, 1.2, 1.5), M['lamp'], 0))
    parts.append(box('NavR', (0.1, 0.2, 0.06), (5.3, 1.2, 1.5), M['lamp'], 0))
    body = join(parts, 'Body')
    # propeller
    blades = []
    for k in range(2):
        b = box('Blade', (0.14, 0.04, 1.0), (0, 4.95, 1.55 + (0.55 if k == 0 else -0.55)), M['trim'], 0.01)
        b.rotation_euler.y = 0.0
        blades.append(b)
    prop = join(blades, 'Prop')
    set_origin(prop, (0, 4.95, 1.55))
    export('plane')


# ---------------------------------------------------------------------------------------- helicopter
def heli():
    reset()
    M = materials()
    rings = [(2.6, 0.05, 0.05, 1.45), (2.45, 0.55, 0.6, 1.5), (2.0, 0.95, 0.95, 1.6), (1.2, 1.1, 1.1, 1.7, 1.05),
             (0.0, 1.08, 1.12, 1.75, 1.1), (-1.2, 0.95, 1.0, 1.85), (-2.0, 0.6, 0.6, 2.05), (-2.6, 0.32, 0.3, 2.2)]
    fus = loft('Fuselage', rings, M['paint'], segs=28)
    glass_by(fus, M['glass'], lambda x, y, z: (y > 1.3 and z > 1.25) or (0.0 < y < 1.3 and z > 1.8 and abs(x) > 0.75))
    boom = loft('Boom', [(-2.4, 0.3, 0.3, 2.15), (-4.5, 0.2, 0.2, 2.3), (-7.0, 0.12, 0.14, 2.45)], M['paint'], segs=16, smooth=1)
    fin = wing('Fin', -6.3, 1.4, 1.1, 0.6, 0.12, 0.7, 2.35, M['paint'], vertical=True)
    stab = [wing('Stab', -5.6, 0.9, 0.7, 0.45, 0.1, 0.15, 2.3, M['paint'], side=s) for s in (1, -1)]
    hub = cyl('Mast', 0.13, 0.6, (0, 0.1, 3.1), M['metal'])
    engine = loft('Engine', [(0.9, 0.05, 0.05, 2.9), (0.7, 0.45, 0.32, 2.9), (-1.6, 0.45, 0.3, 2.85), (-2.1, 0.1, 0.1, 2.7)], M['white'], segs=16)
    parts = [fus, boom, fin, *stab, hub, engine]
    for x in (-1.05, 1.05):
        parts.append(cyl('Skid', 0.06, 4.2, (x, -0.2, 0.08), M['metal'], rot=(math.pi / 2, 0, 0)))
        for y in (0.9, -1.1):
            parts.append(cyl('Strut', 0.05, 0.9, (x * 0.85, y, 0.5), M['metal'], rot=(0, math.radians(-14 if x > 0 else 14), 0)))
    parts.append(box('Lamp', (0.1, 0.1, 0.1), (0, 2.3, 1.0), M['lamp'], 0))
    join(parts, 'Body')
    blades = [box('Blade', (5.6, 0.32, 0.05), (2.85 * s, 0.1, 3.42), M['trim'], 0.01) for s in (1, -1)]
    blades += [box('Blade', (0.32, 5.6, 0.05), (0, 0.1 + 2.85 * s, 3.42), M['trim'], 0.01) for s in (1, -1)]
    blades.append(cyl('Hub', 0.25, 0.2, (0, 0.1, 3.42), M['metal']))
    rotor = join(blades, 'Rotor')
    set_origin(rotor, (0, 0.1, 3.42))
    tb = [box('TB', (0.04, 0.16, 0.8), (0.25, -6.75, 2.45 + 0.4 * s), M['trim'], 0.005) for s in (1, -1)]
    tr = join(tb, 'TailRotor')
    set_origin(tr, (0.25, -6.75, 2.45))
    export('heli')


# ---------------------------------------------------------------------------------------- animals
ANIMALS = {
    # body length L, height of back H, body radius R, leg radius, neck/head, colours
    'deer':  dict(L=1.5, H=1.0, R=0.26, leg=0.045, neck=0.55, head=0.32, fur=(0.42, 0.27, 0.15), fur2=(0.85, 0.78, 0.68), antler=True, tail=0.12),
    'moose': dict(L=2.2, H=1.6, R=0.42, leg=0.08, neck=0.55, head=0.55, fur=(0.2, 0.13, 0.08), fur2=(0.33, 0.24, 0.16), antler=True, tail=0.08),
    'bear':  dict(L=1.6, H=0.85, R=0.45, leg=0.13, neck=0.25, head=0.38, fur=(0.17, 0.11, 0.07), fur2=(0.24, 0.16, 0.1), tail=0.06, stocky=True, ear=1.0),
    'wolf':  dict(L=1.1, H=0.68, R=0.2, leg=0.045, neck=0.3, head=0.3, fur=(0.42, 0.4, 0.38), fur2=(0.75, 0.72, 0.68), tail=0.4, snout=True),
    'fox':   dict(L=0.7, H=0.4, R=0.12, leg=0.025, neck=0.18, head=0.2, fur=(0.75, 0.35, 0.1), fur2=(0.95, 0.92, 0.88), tail=0.42, snout=True),
    'boar':  dict(L=1.1, H=0.6, R=0.27, leg=0.05, neck=0.1, head=0.32, fur=(0.22, 0.18, 0.15), fur2=(0.3, 0.26, 0.22), tail=0.1, stocky=True, snout=True),
}


def animal(key, a):
    reset()
    fur = mat('Fur', a['fur'], 0.0, 0.9)
    fur2 = mat('Fur2', a['fur2'], 0.0, 0.9)
    dark = mat('Dark', (0.03, 0.025, 0.02), 0.0, 0.4)
    ant = mat('Antler', (0.55, 0.47, 0.36), 0.0, 0.7)
    L, H, R = a['L'], a['H'], a['R']
    zc = H - R * 0.6
    sq = 1.15 if a.get('stocky') else 1.0
    # body along Y: rear at +L/2, chest at -L/2 (faces -Y)
    rings = [(L * 0.55, R * 0.2, R * 0.2, zc), (L * 0.45, R * 0.85, R * 0.9, zc), (L * 0.2, R * sq, R * 1.0, zc - R * 0.05),
             (-L * 0.15, R * sq, R * 1.05, zc - R * 0.05), (-L * 0.42, R * 0.9 * sq, R * 1.05, zc + R * 0.05), (-L * 0.55, R * 0.3, R * 0.4, zc + R * 0.2)]
    body = loft('Body', rings, fur, segs=20)
    glass_by(body, fur2, lambda x, y, z: z < zc - R * 0.55)
    # head + neck as one object pivoting at the neck root
    ny = -L * 0.45
    nz = zc + R * 0.3
    hy = ny - a['neck'] * 0.55
    hz = nz + a['neck'] * 0.8
    hr = a['head'] * 0.45
    neck = loft('Neck', [(ny + 0.05, R * 0.55, R * 0.6, nz - 0.05), (hy, hr * 0.75, hr * 0.85, hz)], fur, segs=14, smooth=1)
    snout_len = a['head'] * (1.3 if a.get('snout') else 0.9)
    head = loft('HeadM', [(hy + hr * 0.6, hr * 0.5, hr * 0.5, hz), (hy, hr, hr, hz), (hy - snout_len * 0.6, hr * 0.62, hr * 0.6, hz - hr * 0.3),
                          (hy - snout_len, hr * 0.3, hr * 0.32, hz - hr * 0.45)], fur, segs=14)
    nose = cyl('Nose', hr * 0.22, 0.05, (0, hy - snout_len, hz - hr * 0.45), dark, rot=(math.pi / 2, 0, 0), verts=10)
    eyes = [cyl('Eye', hr * 0.12, 0.04, (s * hr * 0.75, hy - hr * 0.3, hz + hr * 0.25), dark, rot=(0, math.pi / 2, 0), verts=8) for s in (1, -1)]
    ears = [loft('Ear', [(hy + hr * 0.3, hr * 0.22, hr * 0.12, hz + hr * 0.8), (hy + hr * 0.35, hr * 0.02, hr * 0.02, hz + hr * a.get('ear', 1.6))], fur, segs=8, smooth=0) for s in (1, -1)]
    ears[0].location.x = hr * 0.55
    ears[1].location.x = -hr * 0.55
    hp = [neck, head, nose, *eyes, *ears]
    if a.get('antler') is True:
        for s in (1, -1):
            k = a['head'] / 0.32
            hp.append(cyl('Ant', 0.025 * k, 0.55 * k, (s * hr * 0.5, hy + hr * 0.1, hz + hr + 0.25 * k), ant, rot=(0.3, s * 0.35, 0), verts=6))
            hp.append(cyl('Ant2', 0.02 * k, 0.3 * k, (s * (hr * 0.5 + 0.2 * k), hy - 0.05, hz + hr + 0.35 * k), ant, rot=(-0.4, s * 0.8, 0), verts=6))
    elif a.get('antler') == 'palm':
        for s in (1, -1):
            hp.append(box('Palm', (0.75, 0.3, 0.05), (s * (hr + 0.35), hy + 0.1, hz + hr + 0.15), ant, 0.02))
            hp[-1].rotation_euler = (0, s * 0.35, 0)
    hd = join(hp, 'Head')
    set_origin(hd, (0, ny, nz))
    # legs: pivot at the top
    lr = a['leg']
    legs = []
    for name, x, y in (('Leg_FL', 1, -1), ('Leg_FR', -1, -1), ('Leg_RL', 1, 1), ('Leg_RR', -1, 1)):
        lx = x * R * 0.6
        ly = y * L * 0.32
        top = zc - R * 0.2
        upper = loft('U', [(top + lr, lr * 2.0, lr * 2.4, 0), (top * 0.6, lr * 1.6, lr * 1.8, 0), (top * 0.3, lr * 1.0, lr * 1.1, 0), (0.1, lr, lr, 0)], fur, segs=10, smooth=1, vertical=True)
        upper.location = (lx, ly, 0)
        bpy.ops.object.select_all(action='DESELECT')
        upper.select_set(True)
        bpy.context.view_layer.objects.active = upper
        bpy.ops.object.transform_apply(location=True)
        hoof = cyl('Hoof', lr * 1.1, 0.1, (lx, ly, 0.05), dark, verts=10)
        lg = join([upper, hoof], name)
        set_origin(lg, (lx, ly, top))
        legs.append(lg)
    # tail
    tl = a['tail']
    tail = loft('Tail', [(L * 0.5, R * 0.18, R * 0.18, zc + R * 0.3), (L * 0.5 + tl * 0.7, R * 0.2 if tl > 0.3 else R * 0.12, R * 0.22 if tl > 0.3 else R * 0.12, zc - tl * 0.2),
                         (L * 0.5 + tl, R * 0.04, R * 0.04, zc - tl * 0.4)], fur2 if key == 'fox' else fur, segs=10, smooth=1)
    tail.name = 'Tail'
    set_origin(tail, (0, L * 0.5, zc + R * 0.3))
    export(key)


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    plane()
    heli()
    for k, a in ANIMALS.items():
        animal(k, a)
    print('done')
