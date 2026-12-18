class_name House
## Detailed procedural house written into a MeshBuilder: plinth, walls with real recessed openings
## (reveals, glass, frames, mullions, sills, casings, shutters), front door, corner boards, a thick
## overhanging gable roof (soffits, barge boards, fascia, gutters, downspouts) or a flat roof with a
## parapet, and a chimney. Material keys: hw_* walls, frame, trim, found, door, shutter, metal, hglass,
## house_b_trim (chimney) and the roof key passed in style.roof.

const STOREY := 2.8
const PLINTH := 0.5
const D := 0.2   # depth of window reveals

## Quad with automatic winding (MeshBuilder wants CCW seen from the normal side).
static func q(B: MeshBuilder, k: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, col := Color.WHITE) -> void:
	if (b - a).cross(c - a).dot(n) < 0.0:
		B.quad(k, a, d, c, b, n, ua, ud, uc, ub, col)
	else:
		B.quad(k, a, b, c, d, n, ua, ub, uc, ud, col)

## Axis-aligned box given two opposite corners in any order.
static func bx(B: MeshBuilder, k: String, p: Vector3, r: Vector3, col := Color.WHITE) -> void:
	B.box(k, minf(p.x, r.x), maxf(p.x, r.x), minf(p.y, r.y), maxf(p.y, r.y), minf(p.z, r.z), maxf(p.z, r.z), col)

## style: {wall, paint: Color, roof, storeys, flat, casing, shutters, shutter_col, ridge_x, pitch}
static func build(B: MeshBuilder, x0: float, x1: float, z0: float, z1: float, front_z: float, style: Dictionary, rng: RandomNumberGenerator) -> void:
	var base := City.CURB
	var y0 := base + PLINTH
	var storeys: int = style.storeys
	var y1 := y0 + storeys * STOREY
	bx(B, "found", Vector3(x0 - 0.06, base - 0.3, z0 - 0.06), Vector3(x1 + 0.06, y0, z1 + 0.06))
	# four facades: origin, along (right when seen from outside), outward normal, length
	var sides := [
		[Vector3(x0, 0, z1), Vector3.RIGHT, Vector3.BACK, x1 - x0],
		[Vector3(x1, 0, z0), Vector3.LEFT, Vector3.FORWARD, x1 - x0],
		[Vector3(x1, 0, z1), Vector3.FORWARD, Vector3.RIGHT, z1 - z0],
		[Vector3(x0, 0, z0), Vector3.BACK, Vector3.LEFT, z1 - z0]]
	for s in sides:
		var is_front: bool = s[2].z != 0.0 and signf(s[2].z) == signf(front_z - (z0 + z1) / 2)
		_facade(B, style, s[0], s[1], s[2], s[3], y0, y1, storeys, is_front, rng)
	if style.casing:  # corner boards
		for c in [Vector2(x0, z0), Vector2(x1, z0), Vector2(x0, z1), Vector2(x1, z1)]:
			bx(B, "trim", Vector3(c.x - 0.1, y0, c.y - 0.1), Vector3(c.x + 0.1, y1, c.y + 0.1))
	if style.flat:
		_flat_roof(B, x0, x1, z0, z1, y1)
	else:
		_gable_roof(B, style, x0, x1, z0, z1, y1, base, rng)

# ---------------------------------------------------------------------------------------------- walls
static func _facade(B: MeshBuilder, st: Dictionary, O: Vector3, U: Vector3, N: Vector3, L: float, y0: float, y1: float, storeys: int, front: bool, rng: RandomNumberGenerator) -> void:
	var P := func(u: float, y: float, d: float) -> Vector3: return O + U * u + Vector3.UP * y + N * d
	var wk: String = st.wall
	var paint: Color = st.paint
	var ww: float = st.ww
	var n := maxi(1, int((L - 1.2) / (ww + 1.6)))
	if front and n % 2 == 0:
		n = maxi(1, n - 1)
	var sp := L / n
	var cols: Array = []
	for i in n:
		var uc := sp * (i + 0.5)
		var ops: Array = []
		for s in storeys:
			var ys := y0 + s * STOREY
			if front and s == 0 and i == n / 2:
				ops.append([y0, y0 + 2.25, true])
			else:
				ops.append([ys + 0.85, ys + 0.85 + st.wh, false])
		cols.append([uc - ww / 2, uc + ww / 2, ops])
	var wq := func(u0: float, u1: float, ya: float, yb: float) -> void:
		if u1 - u0 > 0.001 and yb - ya > 0.001:
			q(B, wk, P.call(u0, ya, 0), P.call(u1, ya, 0), P.call(u1, yb, 0), P.call(u0, yb, 0), N, Vector2(u0, ya), Vector2(u1, ya), Vector2(u1, yb), Vector2(u0, yb), paint)
	var prev := 0.0
	for c in cols:
		var ua: float = c[0]
		var ub: float = c[1]
		wq.call(prev, ua, y0, y1)
		var yb := y0
		for o in c[2]:
			wq.call(ua, ub, yb, o[0])
			_opening(B, st, P, U, N, ua, ub, o[0], o[1], o[2], rng)
			yb = o[1]
		wq.call(ua, ub, yb, y1)
		prev = ub
	wq.call(prev, L, y0, y1)

static func _opening(B: MeshBuilder, st: Dictionary, P: Callable, U: Vector3, N: Vector3, ua: float, ub: float, ya: float, yb: float, door: bool, rng: RandomNumberGenerator) -> void:
	var wk: String = st.wall
	var paint: Color = st.paint
	var dd := 0.12 if door else D
	# reveals: the four sides of the hole, in wall material
	q(B, wk, P.call(ua, ya, 0), P.call(ub, ya, 0), P.call(ub, ya, -dd), P.call(ua, ya, -dd), Vector3.UP, Vector2(ua, 0), Vector2(ub, 0), Vector2(ub, dd), Vector2(ua, dd), paint)
	q(B, wk, P.call(ua, yb, 0), P.call(ub, yb, 0), P.call(ub, yb, -dd), P.call(ua, yb, -dd), Vector3.DOWN, Vector2(ua, 0), Vector2(ub, 0), Vector2(ub, dd), Vector2(ua, dd), paint)
	q(B, wk, P.call(ua, ya, 0), P.call(ua, yb, 0), P.call(ua, yb, -dd), P.call(ua, ya, -dd), U, Vector2(ya, 0), Vector2(yb, 0), Vector2(yb, dd), Vector2(ya, dd), paint)
	q(B, wk, P.call(ub, ya, 0), P.call(ub, yb, 0), P.call(ub, yb, -dd), P.call(ub, ya, -dd), -U, Vector2(ya, 0), Vector2(yb, 0), Vector2(yb, dd), Vector2(ya, dd), paint)
	if door:
		q(B, "hdoor", P.call(ua + 0.08, ya, -dd), P.call(ub - 0.08, ya, -dd), P.call(ub - 0.08, yb - 0.08, -dd), P.call(ua + 0.08, yb - 0.08, -dd), N, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), st.door_col)
		# door frame and handle
		bx(B, "frame", P.call(ua, ya, -dd), P.call(ua + 0.08, yb, -dd + 0.05))
		bx(B, "frame", P.call(ub - 0.08, ya, -dd), P.call(ub, yb, -dd + 0.05))
		bx(B, "frame", P.call(ua, yb - 0.08, -dd), P.call(ub, yb, -dd + 0.05))
		bx(B, "hmetal", P.call(ub - 0.3, ya + 1.0, -dd), P.call(ub - 0.22, ya + 1.08, -dd + 0.07))
		# canopy over the door
		bx(B, "trim", P.call(ua - 0.4, yb + 0.25, 0), P.call(ub + 0.4, yb + 0.37, 1.0))
	else:
		var gcol := Color(rng.randf(), rng.randf(), 0)
		q(B, "hglass", P.call(ua, ya, -dd), P.call(ub, ya, -dd), P.call(ub, yb, -dd), P.call(ua, yb, -dd), N, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), gcol)
		var ft := 0.06
		var fd0 := -dd
		var fd1 := -dd + 0.07
		bx(B, "frame", P.call(ua, ya, fd0), P.call(ua + ft, yb, fd1))
		bx(B, "frame", P.call(ub - ft, ya, fd0), P.call(ub, yb, fd1))
		bx(B, "frame", P.call(ua, ya, fd0), P.call(ub, ya + ft, fd1))
		bx(B, "frame", P.call(ua, yb - ft, fd0), P.call(ub, yb, fd1))
		var um := (ua + ub) / 2
		bx(B, "frame", P.call(um - 0.03, ya, fd0), P.call(um + 0.03, yb, fd1 - 0.02))
		var yt := ya + (yb - ya) * 0.66
		bx(B, "frame", P.call(ua, yt - 0.03, fd0), P.call(ub, yt + 0.03, fd1 - 0.02))
		# sill sticking out of the wall
		bx(B, "trim", P.call(ua - 0.08, ya - 0.07, -0.1), P.call(ub + 0.08, ya, 0.08))
		if st.shutters:
			bx(B, "shutter", P.call(ua - 0.62, ya, 0.02), P.call(ua - 0.1, yb, 0.06), st.shutter_col)
			bx(B, "shutter", P.call(ub + 0.1, ya, 0.02), P.call(ub + 0.62, yb, 0.06), st.shutter_col)
	if st.casing:
		bx(B, "trim", P.call(ua - 0.11, ya - (0.0 if door else 0.07), 0), P.call(ua, yb + 0.12, 0.035))
		bx(B, "trim", P.call(ub, ya - (0.0 if door else 0.07), 0), P.call(ub + 0.11, yb + 0.12, 0.035))
		bx(B, "trim", P.call(ua - 0.15, yb, 0), P.call(ub + 0.15, yb + 0.14, 0.05))
	elif not door:
		# lintel over the opening
		bx(B, "trim", P.call(ua - 0.1, yb, 0), P.call(ub + 0.1, yb + 0.18, 0.03))

# ---------------------------------------------------------------------------------------------- roofs
static func _gable_roof(B: MeshBuilder, st: Dictionary, x0: float, x1: float, z0: float, z1: float, y1: float, base: float, rng: RandomNumberGenerator) -> void:
	var rx: bool = st.ridge_x
	# work in (s along the ridge, t across); M maps back to world
	var s0 := x0 if rx else z0
	var s1 := x1 if rx else z1
	var t0 := z0 if rx else x0
	var t1 := z1 if rx else x1
	var M := func(s: float, y: float, t: float) -> Vector3: return Vector3(s, y, t) if rx else Vector3(t, y, s)
	var MN := func(ns: float, ny: float, nt: float) -> Vector3: return Vector3(ns, ny, nt).normalized() if rx else Vector3(nt, ny, ns).normalized()
	var rk: String = st.roof
	var hs := (t1 - t0) / 2
	var tc := (t0 + t1) / 2
	var k := tan(st.pitch)
	var rise := hs * k
	var ov := 0.5
	var og := 0.35
	var th := 0.2
	var e := y1 - ov * k
	var top := y1 + rise
	var sa := s0 - og
	var sb := s1 + og
	var slope_len := (hs + ov) / cos(st.pitch)
	var wk: String = st.wall
	for side in [-1.0, 1.0]:
		var te: float = tc + side * (hs + ov)   # eave line
		var nrm: Vector3 = MN.call(0.0, 1.0, side * k)
		# top of the slope (tiles)
		q(B, rk, M.call(sa, e + th, te), M.call(sb, e + th, te), M.call(sb, top + th, tc), M.call(sa, top + th, tc), nrm,
			Vector2(sa, 0), Vector2(sb, 0), Vector2(sb, slope_len), Vector2(sa, slope_len))
		# soffit / underside (painted boards)
		q(B, "trim", M.call(sa, e, te), M.call(sb, e, te), M.call(sb, top, tc), M.call(sa, top, tc), -nrm,
			Vector2(sa, 0), Vector2(sb, 0), Vector2(sb, slope_len), Vector2(sa, slope_len))
		# fascia board on the eave edge, gutter under it
		var tf: float = te + side * 0.03
		bx(B, "trim", M.call(sa, e - 0.12, te), M.call(sb, e + th, tf))
		bx(B, "hmetal", M.call(sa, e - 0.22, tf), M.call(sb, e - 0.06, tf + side * 0.14))
		# barge boards: end caps of the slab at both gable ends
		for se in [sa, sb]:
			var ns: float = -1.0 if se == sa else 1.0
			q(B, "trim", M.call(se, e - 0.1, te), M.call(se, top - 0.1, tc), M.call(se, top + th, tc), M.call(se, e + th, te), MN.call(ns, 0.0, 0.0),
				Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
		# downspouts at both ends of this eave, down the wall corner
		for sd in [s0 + 0.15, s1 - 0.15]:
			var tw: float = tc + side * hs
			bx(B, "hmetal", M.call(sd - 0.05, base + 0.1, tw + side * 0.02), M.call(sd + 0.05, e - 0.15, tw + side * 0.12))
			bx(B, "hmetal", M.call(sd - 0.05, e - 0.25, tw + side * 0.02), M.call(sd + 0.05, e - 0.15, tf + side * 0.1))
	# gable triangles in the wall material
	for se in [s0, s1]:
		var ns: float = -1.0 if se == s0 else 1.0
		q(B, wk, M.call(se, y1, t0), M.call(se, y1, t1), M.call(se, top, tc), M.call(se, top, tc), MN.call(ns, 0.0, 0.0),
			Vector2(t0, y1), Vector2(t1, y1), Vector2(tc, top), Vector2(tc, top), st.paint)
		# small vent window in the gable
		bx(B, "frame", M.call(se + ns * 0.05, y1 + rise * 0.35, tc - 0.35), M.call(se, y1 + rise * 0.35 + 0.5, tc + 0.35))
	# ridge cap
	bx(B, rk, M.call(sa, top + th - 0.05, tc - 0.14), M.call(sb, top + th + 0.08, tc + 0.14))
	# chimney near one gable end, through the roof
	var cs := lerpf(s0, s1, 0.2 if rng.randf() < 0.5 else 0.8)
	var ct := tc + rng.randf_range(-hs * 0.4, hs * 0.4)
	bx(B, "house_b_trim", M.call(cs - 0.4, y1 - 0.5, ct - 0.35), M.call(cs + 0.4, top + 1.1, ct + 0.35))
	bx(B, "trim", M.call(cs - 0.48, top + 1.1, ct - 0.43), M.call(cs + 0.48, top + 1.22, ct + 0.43))

static func _flat_roof(B: MeshBuilder, x0: float, x1: float, z0: float, z1: float, y1: float) -> void:
	B.top("roof", x0 - 0.3, x1 + 0.3, y1 + 0.25, z0 - 0.3, z1 + 0.3)
	bx(B, "trim", Vector3(x0 - 0.3, y1, z0 - 0.3), Vector3(x1 + 0.3, y1 + 0.25, z1 + 0.3))
	for p in [[x0 - 0.3, x1 + 0.3, z0 - 0.3, z0 - 0.1], [x0 - 0.3, x1 + 0.3, z1 + 0.1, z1 + 0.3], [x0 - 0.3, x0 - 0.1, z0 - 0.1, z1 + 0.1], [x1 + 0.1, x1 + 0.3, z0 - 0.1, z1 + 0.1]]:
		bx(B, "trim", Vector3(p[0], y1 + 0.25, p[2]), Vector3(p[1], y1 + 0.8, p[3]))
		bx(B, "hmetal", Vector3(p[0], y1 + 0.8, p[2]), Vector3(p[1], y1 + 0.86, p[3]))

## A random style for a house in a given town style.
static func random_style(rng: RandomNumberGenerator, town: String) -> Dictionary:
	var kinds := ["siding", "siding", "plaster", "brick", "blue"]
	var kind: String = kinds[rng.randi() % kinds.size()]
	var pal := {
		"siding": [Color(0.95, 0.94, 0.9), Color(0.85, 0.88, 0.9), Color(0.78, 0.84, 0.76), Color(0.93, 0.88, 0.72), Color(0.7, 0.72, 0.74), Color(0.62, 0.7, 0.78)],
		"plaster": [Color(0.96, 0.94, 0.88), Color(0.93, 0.85, 0.72), Color(0.95, 0.8, 0.68), Color(0.88, 0.75, 0.65), Color(0.9, 0.9, 0.86)],
		"brick": [Color.WHITE], "blue": [Color.WHITE]}
	var cols: Array = pal[kind]
	var shutters := [Color(0.1, 0.2, 0.14), Color(0.08, 0.1, 0.15), Color(0.35, 0.1, 0.08), Color(0.15, 0.15, 0.15), Color(0.25, 0.35, 0.45)]
	var doors := [Color(0.45, 0.1, 0.08), Color(0.1, 0.15, 0.3), Color(0.12, 0.25, 0.15), Color(0.3, 0.2, 0.12), Color(0.1, 0.1, 0.1)]
	return {
		"wall": "hw_" + kind,
		"paint": cols[rng.randi() % cols.size()],
		"roof": "slate" if town == "ski" or rng.randf() < 0.35 else ("slate2" if rng.randf() < 0.4 else "tiles"),
		"storeys": 1 if rng.randf() < 0.3 else 2,
		"flat": kind == "plaster" and rng.randf() < 0.3,
		"casing": kind == "siding" or kind == "blue",
		"shutters": kind != "brick" and rng.randf() < 0.45,
		"shutter_col": shutters[rng.randi() % shutters.size()],
		"door_col": doors[rng.randi() % doors.size()],
		"ridge_x": rng.randf() < 0.65,
		"pitch": deg_to_rad(rng.randf_range(28, 42)),
		"ww": rng.randf_range(1.0, 1.35),
		"wh": rng.randf_range(1.3, 1.55),
	}
