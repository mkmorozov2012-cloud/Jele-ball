"""Procedural car generator for NOVOGRAD (Blender 5.x, run headless).

    python make_cars.py <out_dir> [preview]

Builds each car from a loft of cross-sections, smooths it with subdivision,
cuts wheel arches with booleans, adds lights/grille/mirrors/wheels and exports
one .glb per car. Material names are a contract with the game:
Paint (recoloured per car), Glass, Trim, Chrome, Tire, Rim, Head, Tail.
Wheel objects are named Wheel_FL/FR/RL/RR with origin at the hub.
"""
import bpy, bmesh, math, sys, os
from mathutils import Vector

OUT = sys.argv[sys.argv.index('--') + 1] if '--' in sys.argv else sys.argv[1]
PREVIEW = 'preview' in sys.argv

# x = length (front +), y = width, z = up. Top profile: list of (x_frac 0=rear..1=front, height_frac of H).
STYLES = {
    'coupe':  dict(top=[(0, .55), (.05, .64), (.2, .66), (.3, .68), (.45, .98), (.6, 1), (.7, .96), (.78, .64), (.9, .54), (.97, .45), (1, .36)], cabin=(.33, .76), belt=.6, clear=.13),
    'sedan':  dict(top=[(0, .55), (.05, .62), (.2, .64), (.28, .67), (.4, .97), (.6, 1), (.68, .96), (.76, .67), (.9, .6), (.98, .52), (1, .42)], cabin=(.3, .74), belt=.6, clear=.15),
    'hatch':  dict(top=[(0, .55), (.04, .7), (.1, .9), (.2, .99), (.55, 1), (.68, .9), (.76, .64), (.9, .58), (.98, .5), (1, .42)], cabin=(.08, .73), belt=.6, clear=.15),
    'suv':    dict(top=[(0, .55), (.02, .7), (.05, .96), (.15, 1), (.6, 1), (.7, .9), (.78, .64), (.9, .6), (.98, .55), (1, .48)], cabin=(.04, .75), belt=.58, clear=.2),
    'van':    dict(top=[(0, .5), (.02, .95), (.05, 1), (.72, 1), (.82, .82), (.88, .6), (.96, .55), (1, .45)], cabin=(.04, .86), belt=.5, clear=.17),
    'pickup': dict(top=[(0, .6), (.02, .62), (.38, .62), (.4, .64), (.42, .98), (.6, 1), (.68, .95), (.76, .64), (.9, .6), (.98, .54), (1, .46)], cabin=(.41, .74), belt=.6, clear=.22),
    'hyper':  dict(top=[(0, .6), (.05, .66), (.2, .72), (.33, .82), (.45, .98), (.55, 1), (.68, .86), (.8, .77), (.9, .69), (.97, .56), (1, .42)], cabin=(.36, .72), belt=.62, clear=.1),
}

CARS = {
    'vesta':  dict(style='hatch',  L=3.9, W=1.72, H=1.48, r=.31),
    'orion':  dict(style='sedan',  L=4.7, W=1.82, H=1.45, r=.33),
    'taxi':   dict(style='sedan',  L=4.7, W=1.82, H=1.45, r=.33, roofsign=True),
    'strela': dict(style='coupe',  L=4.4, W=1.88, H=1.32, r=.34, spoiler=True),
    'bizon':  dict(style='coupe',  L=4.9, W=1.92, H=1.36, r=.35, scoop=True),
    'taiga':  dict(style='suv',    L=4.8, W=1.96, H=1.8,  r=.39),
    'gruz':   dict(style='pickup', L=5.3, W=1.96, H=1.85, r=.40),
    'volna':  dict(style='van',    L=5.0, W=1.96, H=2.1,  r=.35),
    'komet':  dict(style='hyper',  L=4.6, W=2.0,  H=1.16, r=.33, spoiler=True),
    'patrol': dict(style='sedan',  L=4.8, W=1.86, H=1.47, r=.34, lightbar=True),
}


def interp(pts, f):
    for (a, ha), (b, hb) in zip(pts, pts[1:]):
        if a <= f <= b:
            t = (f - a) / (b - a) if b > a else 0
            return ha + (hb - ha) * t
    return pts[-1][1]


def mat(name, color, metal=0.0, rough=0.5, emit=None, coat=0.0, alpha=1.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*color, 1)
    b.inputs['Metallic'].default_value = metal
    b.inputs['Roughness'].default_value = rough
    if coat:
        b.inputs['Coat Weight'].default_value = coat
        b.inputs['Coat Roughness'].default_value = 0.03
    if emit:
        b.inputs['Emission Color'].default_value = (*emit, 1)
        b.inputs['Emission Strength'].default_value = 2.0
    return m


def materials():
    return dict(
        Paint=mat('Paint', (0.05, 0.12, 0.35), 0.6, 0.28, coat=1.0),
        Glass=mat('Glass', (0.02, 0.025, 0.03), 0.9, 0.04),
        Trim=mat('Trim', (0.015, 0.015, 0.017), 0.2, 0.45),
        Chrome=mat('Chrome', (0.9, 0.9, 0.9), 1.0, 0.08),
        Tire=mat('Tire', (0.02, 0.02, 0.02), 0.0, 0.85),
        Rim=mat('Rim', (0.25, 0.26, 0.28), 1.0, 0.25),
        Head=mat('Head', (0.9, 0.92, 1.0), 0.3, 0.05, emit=(1.0, 0.95, 0.85)),
        Tail=mat('Tail', (0.4, 0.0, 0.0), 0.1, 0.15, emit=(1.0, 0.02, 0.02)),
        Under=mat('Under', (0.01, 0.01, 0.01), 0.0, 1.0),
    )


def link(obj):
    bpy.context.collection.objects.link(obj)
    return obj


def body_mesh(c, M):
    """Loft a half-profile along the length; materials are set on the cage so that
    after subdivision the window and trim borders stay clean."""
    s = STYLES[c['style']]
    L, W, H = c['L'], c['W'], c['H']
    belt = max(H * s['belt'], 2 * c['r'] + 0.22)
    clear = s['clear']
    NX = 30
    stations = []
    for i in range(NX + 1):
        f = i / NX
        end = min(f, 1 - f)
        w = W / 2 * (1 - 0.14 * max(0, 1 - end / 0.08) ** 2)   # rounded nose/tail in plan view
        top = H * interp(s['top'], f)
        cab = s['cabin'][0] <= f <= s['cabin'][1] and top > belt + 0.06
        bz = min(belt, top - 0.03)
        lo = clear + 0.1 * max(0, 1 - end / 0.06)
        # (y, z, tag) from bottom centre up to roof centre
        if cab:
            prof = [(0, lo, 'u'), (w * .88, lo, 'u'), (w * .985, lo + .07, 'b'), (w, lo + .2, 'b'), (w, bz - .22, 'b'),
                    (w * .995, bz - .07, 'sh'), (w * .96, bz - .01, 't'), (w * .9, bz + .015, 'g'),
                    (w * .74, top - .06, 'r'), (w * .55, top - .01, 'r'), (0, top, 'r')]
        else:
            prof = [(0, lo, 'u'), (w * .88, lo, 'u'), (w * .985, lo + .07, 'b'), (w, lo + .2, 'b'), (w, bz - .22, 'b'),
                    (w * .995, top - .12, 'sh'), (w * .95, top - .045, 'b'), (w * .85, top - .015, 'b'),
                    (w * .62, top - .003, 'b'), (w * .3, top, 'b'), (0, top + .002, 'b')]
        stations.append((-L / 2 + f * L, prof, cab, top))
    bm = bmesh.new()
    crease = bm.edges.layers.float.new('crease_edge')
    rings = []
    for x, prof, cab, top in stations:
        ring = [bm.verts.new((x, y, z)) for (y, z, _) in prof]
        ring += [bm.verts.new((x, -y, z)) for (y, z, _) in reversed(prof[1:-1])]
        rings.append(ring)
    P = len(stations[0][1])
    n = len(rings[0])
    seg = lambda k: k if k < P - 1 else (n - 1 - k)     # profile segment index of ring face k
    for j, (a, b) in enumerate(zip(rings, rings[1:])):
        (xa, pa, ca, ta), (xb, pb, cb, tb) = stations[j], stations[j + 1]
        steep = abs(tb - ta) / (xb - xa) > 0.45
        for k in range(n):
            f = bm.faces.new((a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]))
            sg = seg(k)
            tag = pa[sg + 1][2] if sg + 1 < P else 'r'
            if ca and cb:
                if sg == 6: f.material_index = 2                      # black window seal
                elif sg == 7 or (steep and sg >= 7): f.material_index = 1   # side glass / windscreens
            if sg == 0: f.material_index = 3                          # underbody
    # crisp shoulder and window lines
    for a, b in zip(rings, rings[1:]):
        for k in range(n):
            sg = seg(k)
            if sg in (5, 7):
                e = bm.edges.get((a[k], b[k]))
                if e: e[crease] = 0.75
    f0 = bm.faces.new(list(reversed(rings[0]))); f0.material_index = 0
    f1 = bm.faces.new(rings[-1]); f1.material_index = 0
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new('Body')
    bm.to_mesh(me)
    for m in ('Paint', 'Glass', 'Trim', 'Under'):
        me.materials.append(M[m])
    ob = link(bpy.data.objects.new('Body', me))
    for p in me.polygons: p.use_smooth = True
    sub = ob.modifiers.new('sub', 'SUBSURF'); sub.levels = 2; sub.render_levels = 2
    apply_mods(ob)
    return ob, belt, clear


def apply_mods(ob):
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.selected_objects: o.select_set(False)
    ob.select_set(True)
    for m in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def cylinder(name, r, depth, loc, verts=40, rot=(math.pi / 2, 0, 0)):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    o = bpy.context.active_object; o.name = name
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    return o


def box(name, size, loc, material, bevel=0.0, parent=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = bpy.context.active_object; o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    if bevel:
        bv = o.modifiers.new('bv', 'BEVEL'); bv.width = bevel; bv.segments = 3
        apply_mods(o)
    o.data.materials.append(material)
    for p in o.data.polygons: p.use_smooth = bevel > 0
    return o


def wheel(name, c, M, loc, side):
    """Low-profile tyre (bevelled cylinder) with a multi-spoke rim flush on the outer face."""
    r, tw = c['r'], 0.25
    tire = cylinder('tire', r, tw, (0, 0, 0), 48)
    bv = tire.modifiers.new('bv', 'BEVEL'); bv.width = 0.045; bv.segments = 4
    apply_mods(tire)
    tire.data.materials.append(M['Tire'])
    bpy.ops.object.shade_smooth()
    parts = [tire]
    face = side * (tw / 2 + 0.004)
    barrel = cylinder('barrel', r * .7, 0.02, (0, face - side * .012, 0), 40)
    barrel.data.materials.append(M['Under']); parts.append(barrel)
    lip = cylinder('lip', r * .72, 0.012, (0, face, 0), 48)
    lip.data.materials.append(M['Chrome']); parts.append(lip)
    for k in range(10):  # 5 double spokes
        a = k * math.pi / 5 + (0.12 if k % 2 else -0.12)
        bpy.ops.mesh.primitive_cube_add(size=1, location=(math.cos(a) * r * .36, face + side * .006, math.sin(a) * r * .36), rotation=(0, -a, 0))
        sp = bpy.context.active_object; sp.scale = (r * .62, .02, .045)
        bpy.ops.object.transform_apply(scale=True)
        sp.data.materials.append(M['Rim']); parts.append(sp)
    hub = cylinder('hub', r * .16, .03, (0, face + side * .01, 0), 20); hub.data.materials.append(M['Rim']); parts.append(hub)
    cap = cylinder('cap', r * .07, .02, (0, face + side * .025, 0), 16); cap.data.materials.append(M['Chrome']); parts.append(cap)
    disc = cylinder('rotor', r * .58, .03, (0, face - side * .05, 0), 32); disc.data.materials.append(M['Chrome']); parts.append(disc)
    cal = box('cal', (.16, .07, .12), (r * .3, face - side * .03, r * .3), M['Tail'] if c.get('spoiler') else M['Trim'], .01)
    parts.append(cal)
    for o in bpy.context.selected_objects: o.select_set(False)
    for p in parts: p.select_set(True)
    bpy.context.view_layer.objects.active = tire
    bpy.ops.object.join()
    tire.name = name
    tire.location = loc
    return tire


def surface_x(body, y, z, front=True):
    """Where a ray along -x (front) or +x (rear) first hits the body at height z, lateral y."""
    L = 20
    o = Vector((L if front else -L, y, z))
    ok, loc, n, _ = body.ray_cast(o, Vector((-1 if front else 1, 0, 0)))
    return loc.x if ok else None


def surface_z(body, x, y):
    ok, loc, n, _ = body.ray_cast(Vector((x, y, 10)), Vector((0, 0, -1)))
    return loc.z if ok else None


def surface_y(body, x, z):
    ok, loc, n, _ = body.ray_cast(Vector((x, 10, z)), Vector((0, -1, 0)))
    return loc.y if ok else None


def build(key, c):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    M = materials()
    L, W, H, r = c['L'], c['W'], c['H'], c['r']
    body, belt, clear = body_mesh(c, M)
    wb = L * 0.3
    wf, wr = wb + L * .02, -wb + L * .01
    # Wheel arches: boolean out a cylinder at each axle, then line the well in black.
    for x in (wf, wr):
        cut = cylinder('cut', r + .07, W + 1, (x, 0, r), 48)
        cut.data.materials.append(M['Under'])
        b = body.modifiers.new('arch', 'BOOLEAN'); b.object = cut; b.operation = 'DIFFERENCE'; b.solver = 'EXACT'
        apply_mods(body)
        bpy.data.objects.remove(cut)
        for s in (1, -1):
            liner = cylinder('liner', r + .065, .32, (x, s * (W / 2 - .2), r), 40)
            liner.data.materials.append(M['Under'])
            bpy.ops.object.shade_smooth()
    s = STYLES[c['style']]
    # Front/rear details snapped onto the body surface.
    bpy.context.view_layer.update()
    fz = clear + .3
    gx = surface_x(body, 0, fz) or L / 2
    box('grille', (.05, W * .42, .2), (gx - .015, 0, fz), M['Trim'], .02)
    box('intake', (.05, W * .72, .1), ((surface_x(body, 0, clear + .12) or L / 2) - .015, 0, clear + .12), M['Trim'], .02)
    hz = min(belt - .14, H * interp(s['top'], .97) - .1)
    for sgn in (1, -1):
        hy = sgn * W * .32
        hx = surface_x(body, hy, hz) or L / 2
        box('head', (.1, W * .2, .085), (hx - .03, hy, hz), M['Head'], .03)
        box('drl', (.04, W * .17, .018), (hx - .005, hy, hz - .07), M['Head'], .005)
        tx = surface_x(body, sgn * W * .3, belt - .1, front=False) or -L / 2
        box('tail', (.08, W * .26, .07), (tx + .025, sgn * W * .3, belt - .1), M['Tail'], .02)
        mx = -L / 2 + s['cabin'][1] * L - .32   # at the base of the A-pillar
        my = surface_y(body, mx, belt + .02) or W / 2
        box('mirror', (.16, .13, .1), (mx, sgn * (my + .07), belt + .1), M['Paint'], .03)
    rx = surface_x(body, 0, belt - .1, front=False) or -L / 2
    box('tailbar', (.04, W * .3, .03), (rx + .015, 0, belt - .1), M['Tail'], .005)
    box('diff', (.08, W * .6, .1), ((surface_x(body, 0, clear + .12, front=False) or -L / 2) + .02, 0, clear + .12), M['Trim'], .02)
    for sgn in (1, -1):
        box('exhaust', (.06, .09, .09), (-L / 2 + .05, sgn * W * .25, clear + .1), M['Chrome'], .02)
    box('splitter', (.12, W * .76, .025), (gx - .06, 0, clear + .02), M['Trim'], .01)
    if c.get('spoiler'):
        rz = H * interp(s['top'], .04)
        box('wing', (.28, W * .85, .025), (-L / 2 + .2, 0, rz + .12), M['Trim'], .01)
        for sgn in (1, -1): box('post', (.06, .03, .12), (-L / 2 + .22, sgn * W * .3, rz + .05), M['Trim'])
    if c.get('scoop'):
        box('scoop', (.6, .45, .08), (L * .28, 0, H * interp(s['top'], .8) + .02), M['Trim'], .03)
    if c['style'] == 'pickup':
        box('bed', (L * .36, W - .25, .5), (-L * .3, 0, H * .62 - .2), M['Trim'])
    if c.get('roofsign'):
        box('taxisign', (.25, .7, .18), (0, 0, H + .09), M['Head'], .02)
    if c.get('lightbar'):
        box('bar', (.25, 1.1, .1), (-.1, 0, H + .06), M['Trim'], .02)
        box('LightRed', (.22, .45, .08), (-.1, .28, H + .1), mat('Siren_Red', (.3, 0, 0), emit=(1, 0, 0)), .01)
        box('LightBlue', (.22, .45, .08), (-.1, -.28, H + .1), mat('Siren_Blue', (0, 0, .3), emit=(0, .1, 1)), .01)
    for x, tag in ((wf, 'F'), (wr, 'R')):
        for sgn, side in ((1, 'L'), (-1, 'R')):
            wheel(f'Wheel_{tag}{side}', c, M, (x, sgn * (W / 2 - .16), r), sgn)
    # Blender here has +X forward. glTF export maps Blender -Y to +Z, and the game drives along +Z,
    # so bake a -90 deg turn about Z into every object (car's left ends up on +X, as the game expects).
    for o in bpy.context.scene.objects:
        if o.type != 'MESH': continue
        o.location = (o.location.y, -o.location.x, o.location.z)
        o.data.transform(__import__('mathutils').Matrix.Rotation(-math.pi / 2, 4, 'Z'))
    # Merge all non-wheel parts into one body mesh per material-set to keep draw calls low.
    for o in bpy.context.selected_objects: o.select_set(False)
    parts = [o for o in bpy.context.scene.objects if o.type == 'MESH' and not o.name.startswith(('Wheel_', 'LightRed', 'LightBlue'))]
    for p in parts: p.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    body.name = 'Body'
    return body


def preview(path, root):
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.samples = 48
    sc.cycles.device = 'CPU'
    sc.render.resolution_x, sc.render.resolution_y = 960, 540
    w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True
    w.node_tree.nodes['Background'].inputs['Color'].default_value = (.35, .38, .42, 1)
    w.node_tree.nodes['Background'].inputs['Strength'].default_value = .8
    bpy.ops.mesh.primitive_plane_add(size=40)
    bpy.context.active_object.data.materials.append(mat('Floor', (.08, .08, .085), 0, .6))
    bpy.ops.object.light_add(type='AREA', location=(3, -3, 5)); l = bpy.context.active_object; l.data.energy = 900; l.data.size = 5
    bpy.ops.object.light_add(type='AREA', location=(-4, 3, 3)); l = bpy.context.active_object; l.data.energy = 300; l.data.size = 4
    bpy.ops.object.camera_add(location=(5.2, -5.6, 1.9))
    cam = bpy.context.active_object
    cam.data.lens = 50
    tr = cam.constraints.new('TRACK_TO'); tr.target = root; tr.track_axis = 'TRACK_NEGATIVE_Z'; tr.up_axis = 'UP_Y'
    sc.camera = cam
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


os.makedirs(OUT, exist_ok=True)
only = [a for a in sys.argv if a in CARS]
for key, c in CARS.items():
    if only and key not in only: continue
    root = build(key, c)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, key + '.glb'), export_format='GLB', export_apply=True, export_yup=True)
    if PREVIEW: preview(os.path.join(OUT, '..', 'previews', key + '.png'), root)
    print('built', key)
