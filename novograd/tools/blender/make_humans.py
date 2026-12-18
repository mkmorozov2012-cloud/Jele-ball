"""Realistic people for NOVOGRAD from the CC0 MakeHuman base mesh (MPFB2 data).

One GLB with: skinned body (head + hands visible), clothes generated from the body surface (jacket, pants,
shoes), two hair styles, eyes; morph targets for body types (M1..M6 male, F1..F5 female) so every
pedestrian can look different from a single file; game-engine skeleton + weights from MPFB; baked clips
Walk, Run, Crouch, Idle, Jump, Sit.

Run: python make_humans.py -- <mpfb2/src/mpfb/data> <out.glb> [preview_prefix]
"""
import sys, gzip, json, math
import bpy, bmesh
from mathutils import Vector, Matrix

args = sys.argv[sys.argv.index('--') + 1:]
D, OUT = args[0], args[1]
PREVIEW = args[2] if len(args) > 2 else None
S = 0.1  # MakeHuman decimetres -> metres
cv = lambda x, y, z: Vector((x * S, -z * S, y * S))  # OBJ y-up, +z front  ->  Blender z-up, -y front

# ---------- base mesh ----------
V, F, G, groups = [], [], [], {}
cur = None
for l in open(f'{D}/3dobjs/base.obj'):
    if l.startswith('v '): V.append(cv(*map(float, l.split()[1:4])))
    elif l.startswith('g '): cur = l[2:].strip()
    elif l.startswith('f '):
        f = [int(t.split('/')[0]) - 1 for t in l.split()[1:]]
        F.append(f); G.append(cur); groups.setdefault(cur, set()).update(f)


def target(rel):
    d = {}
    for l in gzip.open(f'{D}/targets/{rel}.target.gz', 'rt'):
        p = l.split()
        if len(p) == 4 and not l.startswith('#'): d[int(p[0])] = Vector((float(p[1]) * S, -float(p[3]) * S, float(p[2]) * S))
    return d


_tcache = {}
def shape(parts):
    co = [v.copy() for v in V]
    for rel, w in parts:
        if rel not in _tcache: _tcache[rel] = target(rel)
        for i, dv in _tcache[rel].items(): co[i] += dv * w
    return co


U = 'macrodetails/universal-'
R = lambda g, age='young', races=('african', 'asian', 'caucasian'), w=None: [(f'macrodetails/{r}-{g}-{age}', w or 1 / len(races)) for r in races]
KEYS = {
    'M1': [(U + 'male-young-averagemuscle-averageweight', 1)] + R('male', races=('caucasian',)),
    'M2': [(U + 'male-young-averagemuscle-averageweight', 1)] + R('male', races=('african',)),
    'M3': [(U + 'male-young-averagemuscle-averageweight', 1)] + R('male', races=('asian',)),
    'M4': [(U + 'male-young-averagemuscle-maxweight', 1)] + R('male', races=('caucasian',)),
    'M5': [(U + 'male-young-maxmuscle-minweight', 1)] + R('male'),
    'M6': [(U + 'male-old-averagemuscle-averageweight', 1)] + R('male', 'old', ('caucasian',)),
    'F1': [(U + 'female-young-averagemuscle-averageweight', 1)] + R('female', races=('caucasian',)),
    'F2': [(U + 'female-young-averagemuscle-averageweight', 1)] + R('female', races=('african',)),
    'F3': [(U + 'female-young-averagemuscle-averageweight', 1)] + R('female', races=('asian',)),
    'F4': [(U + 'female-young-averagemuscle-maxweight', 1)] + R('female'),
    'F5': [(U + 'female-old-averagemuscle-averageweight', 1)] + R('female', 'old', ('caucasian',)),
}
HEIGHT = {'M': 1.79, 'F': 1.67}
body_idx = groups['body']
shapes = {}
for k, parts in KEYS.items():
    co = shape(parts)
    zs = [co[i].z for i in body_idx]
    h = max(zs) - min(zs)
    sc = HEIGHT[k[0]] * (0.97 if k in ('M6', 'F5') else 1) / h
    zmin = min(zs) * sc
    shapes[k] = [Vector((c.x * sc, c.y * sc, c.z * sc - zmin + 0.012)) for c in co]  # +12 mm: shoe soles
basis = [(a + b) / 2 for a, b in zip(shapes['M1'], shapes['F1'])]

# ---------- skeleton ----------
rig = json.load(open(f'{D}/rigs/standard/rig.game_engine.json'))
weights = json.load(open(f'{D}/rigs/standard/weights.game_engine.json'))['weights']
mean = lambda idx: sum((basis[i] for i in idx), Vector()) / len(idx)
def jpos(spec):
    return mean(groups[spec['cube_name']]) if spec['strategy'] == 'CUBE' else mean(spec['vertex_indices'])

for o in list(bpy.data.objects): bpy.data.objects.remove(o, do_unlink=True)
sc = bpy.context.scene
arm_data = bpy.data.armatures.new('Armature')
arm = bpy.data.objects.new('Armature', arm_data)
sc.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode='EDIT')
order, seen = [], set()
def visit(n):
    if n in seen: return
    p = rig[n]['parent']
    if p: visit(p)
    seen.add(n); order.append(n)
for n in rig: visit(n)
for n in order:
    b = arm_data.edit_bones.new(n)
    b.head, b.tail = jpos(rig[n]['head']), jpos(rig[n]['tail'])
    if (b.tail - b.head).length < 1e-4: b.tail = b.head + Vector((0, 0, 0.02))
    b.roll = rig[n]['roll']
    if rig[n]['parent']: b.parent = arm_data.edit_bones[rig[n]['parent']]; b.use_connect = rig[n].get('use_connect', False)
bpy.ops.object.mode_set(mode='OBJECT')

# dominant bone per vertex -> body region
dom = {}
for bone, lst in weights.items():
    for i, w in lst:
        if w > dom.get(i, ('', 0))[1]: dom[i] = (bone, w)
def region(bone):
    if bone in ('head', 'neck_01'): return 'head'
    if bone.startswith(('hand', 'thumb', 'index', 'middle', 'ring', 'pinky')): return 'hand'
    if bone.startswith(('foot', 'ball')): return 'shoes'
    if bone.startswith(('pelvis', 'thigh', 'calf')): return 'pants'
    return 'top'

B = {n: arm_data.bones[n] for n in rig}
ankle_z = B['foot_l'].head_local.z
waist_z = B['spine_01'].head_local.z - 0.05
eye = mean(groups['helper-l-eye']); eye_r = mean(groups['helper-r-eye'])
eye_z, eye_y = eye.z, eye.y

# ---------- materials ----------
def mat(name, color, rough=0.6, metal=0.0):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*color, 1); b.inputs['Roughness'].default_value = rough; b.inputs['Metallic'].default_value = metal
    return m
M = {n: mat(n, c, r) for n, c, r in [('Skin', (0.62, 0.42, 0.32), 0.55), ('Jacket', (0.03, 0.03, 0.035), 0.55), ('Shirt', (0.7, 0.7, 0.68), 0.8),
     ('Pants', (0.06, 0.09, 0.16), 0.85), ('Shoes', (0.12, 0.08, 0.05), 0.45), ('Hair', (0.03, 0.02, 0.015), 0.65),
     ('Eyes', (0.03, 0.025, 0.02), 0.1), ('EyeWhite', (0.8, 0.78, 0.74), 0.25)]}


def smooth_pos(co, used, faces, iters):
    """Laplacian smoothing of one shape on the subset (open boundary fixed) - removes nipples, navel, toes."""
    if not iters: return co
    nb, ecount = {i: set() for i in used}, {}
    for f in faces:
        for a, b in zip(f, f[1:] + f[:1]):
            nb[a].add(b); nb[b].add(a); e = (min(a, b), max(a, b)); ecount[e] = ecount.get(e, 0) + 1
    fixed = {v for e, n in ecount.items() if n == 1 for v in e}
    p = {i: co[i].copy() for i in used}
    for _ in range(iters):
        p = {i: (p[i] if i in fixed else p[i] * 0.4 + sum((p[j] for j in nb[i]), Vector()) * (0.6 / len(nb[i]))) for i in used}
    return p


def make_obj(name, face_ids, mat_of, offset=None, smooth=0, taper=False):
    """Mesh from a subset of base faces with all shape keys, weights, optional smoothing and outward offset (m)."""
    used = sorted({i for fi in face_ids for i in F[fi]})
    remap = {v: k for k, v in enumerate(used)}
    faces = [F[fi] for fi in face_ids]
    P = {kn: smooth_pos(shapes[kn], used, faces, smooth) for kn in KEYS}
    P0 = {i: (P['M1'][i] + P['F1'][i]) / 2 for i in used}
    me = bpy.data.meshes.new(name)
    me.from_pydata([P0[i] for i in used], [], [[remap[i] for i in f] for f in faces])
    mats = []
    for fi, p in zip(face_ids, me.polygons):
        m = mat_of(fi)
        if m not in mats: mats.append(m); me.materials.append(M[m])
        p.material_index = mats.index(m); p.use_smooth = True
    ob = bpy.data.objects.new(name, me); sc.collection.objects.link(ob)
    me.update()
    nrm = [v.normal.copy() for v in me.vertices]
    off = [offset(used[k]) if offset else 0 for k in range(len(used))]
    if taper:  # edges sink into the surface: no ledge at the hairline
        ec = {}
        for f in faces:
            for a, b in zip(f, f[1:] + f[:1]): e = (min(a, b), max(a, b)); ec[e] = ec.get(e, 0) + 1
        edge = {v for e, n in ec.items() if n == 1 for v in e}
        ring = {v for f in faces if edge & set(f) for v in f} - edge
        off = [o * (0.1 if used[k] in edge else 0.55 if used[k] in ring else 1) for k, o in enumerate(off)]
    for k, v in enumerate(me.vertices): v.co += nrm[k] * off[k]
    ob.shape_key_add(name='Basis', from_mix=False)
    for kn in KEYS:
        sk = ob.shape_key_add(name=kn, from_mix=False)
        for k, i in enumerate(used): sk.data[k].co = P[kn][i] + nrm[k] * off[k]
    for bone, lst in weights.items():
        vg = None
        for i, w in lst:
            if i in remap:
                vg = vg or ob.vertex_groups.new(name=bone)
                vg.add([remap[i]], w, 'REPLACE')
    ob.parent = arm
    mod = ob.modifiers.new('Armature', 'ARMATURE'); mod.object = arm
    return ob


# Per-vertex class by simple geometric cuts (straight hems), then faces by majority.
neck_cut = B['neck_01'].head_local.z + 0.005
def vclass(i):
    p, r = basis[i], region(dom.get(i, ('spine_01', 0))[0])
    if r in ('hand', 'top') and abs(p.x) > 0.12:   # arms
        s = 'l' if p.x > 0 else 'r'
        h, t = B[f'lowerarm_{s}'].head_local, B[f'lowerarm_{s}'].tail_local
        return 'hand' if (p - h).dot(t - h) / (t - h).length_squared > 0.93 else 'top'
    if p.z < ankle_z + 0.035: return 'shoes'
    if r in ('head', 'top') and p.z > neck_cut: return 'head'
    if r in ('pants', 'shoes') or p.z < waist_z: return 'pants'
    return 'top'
VC = {i: vclass(i) for i in groups['body']}
body_faces = [fi for fi, g in enumerate(G) if g == 'body']
def freg(fi):
    votes = {}
    for i in F[fi]: votes[VC[i]] = votes.get(VC[i], 0) + 1
    return max(votes, key=lambda k: (votes[k], k != 'head' and k != 'hand'))
REG = {fi: freg(fi) for fi in body_faces}
fz = lambda fi: sum(basis[i].z for i in F[fi]) / len(F[fi])
fc = lambda fi: sum((basis[i] for i in F[fi]), Vector()) / len(F[fi])

# Body: only skin that clothes do not cover. Eyebrows painted with the hair material; eyelashes kept.
def body_mat(fi):
    if G[fi].startswith('helper'): return 'Hair'
    c = fc(fi)
    if REG[fi] == 'head' and eye_z + 0.017 < c.z < eye_z + 0.023 and c.y < eye_y + 0.012 and 0.008 < min(abs(c.x - eye.x), abs(c.x - eye_r.x)) + 0.012 < 0.034: return 'Hair'
    return 'Skin'
lash = [fi for fi, g in enumerate(G) if 'eyelashes' in g]
make_obj('Body', [fi for fi in body_faces if REG[fi] in ('head', 'hand')] + lash, body_mat)

# Eyes: white with a dark iris/pupil at the front.
def eye_mat(fi):
    c = fc(fi); e = eye if c.x > 0 else eye_r
    return 'Eyes' if c.y < e.y - 0.0085 else 'EyeWhite'
make_obj('Eyes', [fi for fi, g in enumerate(G) if g in ('helper-l-eye', 'helper-r-eye')], eye_mat)

# Jacket over torso and arms; a V-neck shows the shirt.
def jacket_mat(fi):
    c = fc(fi); d = neck_cut - c.z
    return 'Shirt' if c.y < -0.04 and 0 < d < 0.14 and abs(c.x) < 0.01 + d * 0.28 else 'Jacket'
make_obj('Jacket', [fi for fi in body_faces if REG[fi] == 'top'], jacket_mat, lambda i: 0.014, smooth=6)
make_obj('Pants', [fi for fi in body_faces if REG[fi] == 'pants'], lambda fi: 'Pants', lambda i: 0.008, smooth=3)
# Shoes: a rounded sole-flat shell around each foot (the toes of the base mesh are hidden), rigid on the foot bone.
def shoes():
    me = bpy.data.meshes.new('Shoes'); keyed, verts, faces = [], [], []
    for s, sg in (('l', 1), ('r', -1)):
        idx = [i for i in groups['body'] if VC[i] == 'shoes' and basis[i].x * sg > 0]
        def box(co, idx=idx):
            lo = Vector([min(co[i][a] for i in idx) for a in range(3)]); hi = Vector([max(co[i][a] for i in idx) for a in range(3)])
            return lo, hi
        bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=10, radius=0.5)
        n0 = len(verts)
        for v in bm.verts:
            u = v.co.copy(); u.z = max(u.z, -0.32)        # flat sole
            if u.y < 0: u.z = min(u.z, 0.28 + u.y * 0.5)  # toe box lower than the heel
            verts.append(u)
        faces += [[n0 + v.index for v in f.verts] for f in bm.faces]; bm.free()
        keyed.append((s, idx, box, list(range(n0, len(verts)))))
    me.from_pydata(verts, [], faces)
    ob = bpy.data.objects.new('Shoes', me); sc.collection.objects.link(ob); me.materials.append(M['Shoes'])
    for p in me.polygons: p.use_smooth = True
    unit = [v.co.copy() for v in me.vertices]
    def place(co):
        out = [None] * len(unit)
        for s, idx, box, vs in keyed:
            lo, hi = box(co); size = hi - lo; c = (lo + hi) / 2
            size = Vector((size.x * 1.12, size.y * 1.1, (ankle_z + 0.05 - lo.z) / 0.82))
            for vi in vs:
                u = unit[vi]
                out[vi] = Vector((c.x + u.x * size.x, c.y + u.y * size.y, lo.z - 0.006 + (u.z + 0.32) * size.z))
        return out
    for v, p in zip(me.vertices, place(basis)): v.co = p
    ob.shape_key_add(name='Basis', from_mix=False)
    for kn in KEYS:
        sk = ob.shape_key_add(name=kn, from_mix=False)
        for d, p in zip(sk.data, place(shapes[kn])): d.co = p
    for s, idx, box, vs in keyed: ob.vertex_groups.new(name=f'foot_{s}').add(vs, 1.0, 'REPLACE')
    ob.parent = arm; ob.modifiers.new('Armature', 'ARMATURE').object = arm
shoes()

# Hair: short cut and a longer style to the shoulders; ears stay free.
head_faces = [fi for fi in body_faces if REG[fi] == 'head']
def is_hair(fi, long):
    c = fc(fi); back = c.y - eye_y; up = c.z - eye_z
    if up > 0.05 - 0.15 * max(0, back - 0.02): return True          # crown, hairline rises at the temples
    if back > 0.035 and up > 0.018: return True                     # above the ears
    if back > 0.11 and up > (-0.06 if not long else -0.13): return True   # back of the head / nape
    return long and back > 0.03 and up > -0.07 and abs(c.x) > 0.06       # long: over the ears
make_obj('HairShort', [fi for fi in head_faces if is_hair(fi, False)], lambda fi: 'Hair', lambda i: 0.011, smooth=2, taper=True)
make_obj('HairLong', [fi for fi in head_faces if is_hair(fi, True)], lambda fi: 'Hair',
         lambda i: 0.02 + max(0, eye_z + 0.02 - basis[i].z) * 0.3, smooth=3, taper=True)

# ---------- animation ----------
pb = arm.pose.bones
for b in pb: b.rotation_mode = 'QUATERNION'
REST = {n: B[n].matrix_local.to_3x3() for n in rig}
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
dirn = lambda n: (B[n].tail_local - B[n].head_local).normalized()
Rot = lambda ax, a: Matrix.Rotation(a, 3, ax)

# arms: lower from the A-pose to hang at the sides (~8 degrees out), forearms almost straight
def lower_angle(side):
    d = dirn(f'upperarm_{side}')
    return math.atan2(abs(d.x), -d.z) - math.radians(8)
LOW = {s: Rot(Y, (1 if s == 'l' else -1) * lower_angle(s)) for s in ('l', 'r')}
def fore_fix(side):
    up = LOW[side] @ dirn(f'upperarm_{side}')
    want = (Rot(X, -0.18) @ up).normalized()   # slight forward bend at the elbow
    cur = LOW[side] @ dirn(f'lowerarm_{side}')
    return cur.rotation_difference(want).to_matrix()
FORE = {s: fore_fix(s) for s in ('l', 'r')}


def pose(frame, p):
    """p: bone -> 3x3 rotation in parent-relative world axes; 'pelvis_z' -> vertical offset (m)."""
    for b in pb:
        b.rotation_quaternion = (1, 0, 0, 0); b.location = (0, 0, 0)
    for k, R3 in p.items():
        if k == 'pelvis_z':
            pb['pelvis'].location = REST['pelvis'].inverted() @ Vector((0, 0, R3)); continue
        Bm = REST[k]
        pb[k].rotation_quaternion = (Bm.inverted() @ R3 @ Bm).to_quaternion()
    for b in pb:
        b.keyframe_insert('rotation_quaternion', frame=frame); b.keyframe_insert('location', frame=frame)


def action(name, frames):
    a = bpy.data.actions.new(name); a.use_fake_user = True
    arm.animation_data_create(); arm.animation_data.action = a
    for f, p in frames: pose(f, p)
    tr = arm.animation_data.nla_tracks.new(); tr.name = name
    tr.strips.new(name, int(frames[0][0]), a)
    arm.animation_data.action = None


def base_pose(armout=0.0, elbow=0.0):
    p = {}
    for s, sg in (('l', 1), ('r', -1)):
        p[f'upperarm_{s}'] = Rot(Y, -sg * armout) @ LOW[s]
        p[f'lowerarm_{s}'] = Rot(X, -elbow) @ FORE[s]
        for f in ('index', 'middle', 'ring', 'pinky'):
            for j in ('01', '02', '03'): p[f'{f}_{j}_{s}'] = Rot(Y, sg * 0.3)
    return p


def gait(t, stride, knee, armsw, elbow, lean, bob, crouch=0.0):
    s, c = math.sin(t * 2 * math.pi), math.cos(t * 2 * math.pi)
    p = base_pose(0.0, elbow)
    p['pelvis_z'] = -crouch + bob * abs(c)
    p['spine_01'] = Rot(X, lean + crouch * 0.4)
    p['spine_03'] = Rot(Z, 0.1 * s * stride)
    p['neck_01'] = Rot(X, -lean * 0.6)
    for n, ph in (('l', 0), ('r', math.pi)):
        sw = math.sin(t * 2 * math.pi + ph)
        p[f'thigh_{n}'] = Rot(X, -(stride * sw + crouch * 1.6))
        p[f'calf_{n}'] = Rot(X, knee * max(0, math.sin(t * 2 * math.pi + ph - 1.2)) + 0.08 + crouch * 2.2)
        p[f'foot_{n}'] = Rot(X, -(0.25 * max(0, -sw) - crouch * 0.6))
        p[f'upperarm_{n}'] = Rot(X, armsw * sw) @ p[f'upperarm_{n}']
    return p


cyc = lambda name, n, **kw: action(name, [(i, gait(i / n, **kw)) for i in range(n + 1)])
cyc('Walk', 32, stride=.42, knee=.95, armsw=.32, elbow=.25, lean=.03, bob=.025)
cyc('Run', 20, stride=.75, knee=1.7, armsw=.7, elbow=1.3, lean=.2, bob=.05)
cyc('Crouch', 40, stride=.28, knee=.5, armsw=.12, elbow=.6, lean=.12, bob=.01, crouch=.32)
idle = []
for i in range(0, 91, 15):
    b = math.sin(i / 90 * 2 * math.pi)
    p = base_pose(0.02 + 0.015 * b, 0.12)
    p['spine_02'] = Rot(X, 0.015 * b); p['head'] = Rot(Z, 0.06 * b)
    p['thigh_l'] = Rot(Y, 0.04); p['thigh_r'] = Rot(Y, -0.04)
    idle.append((i, p))
action('Idle', idle)
jp = base_pose(0.5, 0.6)
jp.update({'thigh_l': Rot(X, -0.9), 'calf_l': Rot(X, 1.3), 'thigh_r': Rot(X, -0.2), 'calf_r': Rot(X, 0.5)})
jp['upperarm_l'] = Rot(X, -0.6) @ jp['upperarm_l']; jp['upperarm_r'] = Rot(X, 0.4) @ jp['upperarm_r']
action('Jump', [(0, jp), (10, jp)])
sp = base_pose(0.1, 0.9)
sp.update({'pelvis_z': -0.42, 'thigh_l': Rot(X, -1.45), 'thigh_r': Rot(X, -1.45), 'calf_l': Rot(X, 1.4), 'calf_r': Rot(X, 1.4),
           'spine_01': Rot(X, -0.08)})
sp['upperarm_l'] = Rot(X, -0.85) @ sp['upperarm_l']; sp['upperarm_r'] = Rot(X, -0.85) @ sp['upperarm_r']
action('Sit', [(0, sp), (10, sp)])

bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_animations=True, export_animation_mode='NLA_TRACKS',
                          export_yup=True, export_apply=False, export_skins=True, export_morph=True, export_morph_normal=False)
print('EXPORTED', OUT, 'tris', sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == 'MESH'))

if PREVIEW:
    sc.render.engine = 'CYCLES'; sc.cycles.samples = 24
    sc.render.resolution_x, sc.render.resolution_y = 500, 800
    w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True
    w.node_tree.nodes['Background'].inputs['Color'].default_value = (.5, .52, .55, 1)
    bpy.ops.object.light_add(type='SUN', rotation=(.7, .2, .5)); bpy.context.active_object.data.energy = 4
    bpy.ops.object.camera_add(location=(1.3, -3.4, 1.15), rotation=(math.radians(88), 0, math.radians(21)))
    sc.camera = bpy.context.active_object
    meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    for key, act, fr, hair in (('M1', 'Idle', 1, 'HairShort'), ('F2', 'Walk', 8, 'HairLong'), ('M4', 'Run', 5, 'HairShort'), ('F5', 'Idle', 1, 'HairLong')):
        for o in meshes:
            for kb in o.data.shape_keys.key_blocks[1:]: kb.value = 1.0 if kb.name == key else 0.0
            o.hide_render = o.name.startswith('Hair') and o.name != hair
        arm.animation_data.action = bpy.data.actions[act]; sc.frame_set(fr)
        sc.render.filepath = f'{PREVIEW}_{key}.png'
        bpy.ops.render.render(write_still=True)
    cam = sc.camera
    cam.location, cam.rotation_euler = (0.25, -0.75, 1.62), (math.radians(90), 0, math.radians(18))
    sc.render.resolution_x, sc.render.resolution_y = 600, 600
    for key, hair in (('M2', 'HairShort'), ('F1', 'HairLong')):
        for o in meshes:
            for kb in o.data.shape_keys.key_blocks[1:]: kb.value = 1.0 if kb.name == key else 0.0
            o.hide_render = o.name.startswith('Hair') and o.name != hair
        arm.animation_data.action = bpy.data.actions['Idle']; sc.frame_set(1)
        cam.location.z = 1.62 if key[0] == 'M' else 1.5
        sc.render.filepath = f'{PREVIEW}_face_{key}.png'
        bpy.ops.render.render(write_still=True)
