class_name House
## Detailed procedural house written into a MeshBuilder.
## Plan: a single block or an L-shape (main block set back + a cross wing with its gable to the street).
## Each block: plinth with a ledge, facades with recessed openings (reveals, glass, frames, mullions, transoms,
## sills, casings or lintels, shutters), belt courses, corner boards, a gable / hip / flat roof (thick slab,
## overhang, soffit, fascia, gutters, downspouts, barge boards, ridge cap), chimney with flue pots.
## Attachments: entrance steps sized to the plinth, covered porch with posts and railings, balcony with a glass
## door, wall lamp by the door, air-conditioner units, electricity meter box with conduit, gas pipe.
## Material keys: hw_* walls, htrim, frame, found, hdoor, shutter, hmetal, hglass, hlamp, house_b_trim
## (chimney brick) and st.roof.

const STOREY := 2.8   # nominal storey height (styles vary 2.7..3.0)
const PLINTH := 0.5   # nominal plinth height (styles vary 0.35..0.8)
const D := 0.2        # depth of window reveals

## Quad with automatic winding (MeshBuilder wants CCW seen from the normal side).
static func q(B: MeshBuilder, k: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, col := Color.WHITE) -> void:
	if (b - a).cross(c - a).dot(n) < 0.0:
		B.quad(k, a, d, c, b, n, ua, ud, uc, ub, col)
	else:
		B.quad(k, a, b, c, d, n, ua, ub, uc, ud, col)

## Axis-aligned box given two opposite corners in any order.
static func bx(B: MeshBuilder, k: String, p: Vector3, r: Vector3, col := Color.WHITE) -> void:
	B.box(k, minf(p.x, r.x), maxf(p.x, r.x), minf(p.y, r.y), maxf(p.y, r.y), minf(p.z, r.z), maxf(p.z, r.z), col)

## Builds the house on the footprint. front_z is the z of the street the house faces.
## Returns collision boxes: [[x0, x1, z0, z1, top_y], ...].
static func build(B: MeshBuilder, x0: float, x1: float, z0: float, z1: float, front_z: float, st: Dictionary, rng: RandomNumberGenerator) -> Array:
	var f := 1.0 if front_z > (z0 + z1) / 2 else -1.0
	var w := x1 - x0
	var d := z1 - z0
	var storeys: int = st.storeys
	var proj: float = minf(st.wing_proj, d - 6.5)
	if st.wing and not st.flat and proj >= 1.5:
		var mz0 := z0 + (proj if f < 0 else 0.0)
		var mz1 := z1 - (proj if f > 0 else 0.0)
		var ww := minf(clampf(w * 0.4, 3.8, 5.5), (mz1 - mz0) * 0.9)
		var wx0 := x0 if st.wing_left else x1 - ww
		var wx1 := wx0 + ww
		var fe := z1 if f > 0 else z0
		var mid := (mz0 + mz1) / 2
		var main := st.duplicate()
		main.ridge_x = true
		main.porch = false
		var top_m := _block(B, x0, x1, mz0, mz1, f, main, rng, true, storeys)
		var wing := st.duplicate()
		wing.ridge_x = false
		wing.hip = false
		wing.porch = false
		wing.balcony = false
		var ws := storeys if rng.randf() < 0.5 else maxi(1, storeys - 1)
		var top_w := _block(B, wx0, wx1, minf(fe, mid), maxf(fe, mid), f, wing, rng, false, ws)
		return [[x0, x1, mz0, mz1, top_m], [wx0, wx1, minf(fe, mid), maxf(fe, mid), top_w]]
	var top := _block(B, x0, x1, z0, z1, f, st, rng, true, storeys)
	return [[x0, x1, z0, z1, top]]

## One rectangular block. main: has the entrance, chimney and wall equipment. Returns the eave height.
static func _block(B: MeshBuilder, x0: float, x1: float, z0: float, z1: float, f: float, st: Dictionary, rng: RandomNumberGenerator, main: bool, storeys: int) -> float:
	var base := City.CURB
	var pl: float = st.plinth
	var sh: float = st.storey_h
	var y0 := base + pl
	var y1 := y0 + storeys * sh
	var cx := (x0 + x1) / 2
	var fz := z1 if f > 0 else z0
	# plinth with a projecting ledge on top
	bx(B, "found", Vector3(x0 - 0.06, base - 0.3, z0 - 0.06), Vector3(x1 + 0.06, y0 - 0.06, z1 + 0.06))
	bx(B, "found", Vector3(x0 - 0.11, y0 - 0.06, z0 - 0.11), Vector3(x1 + 0.11, y0, z1 + 0.11))
	# four facades: origin, along (right when seen from outside), outward normal, length
	var sides := [
		[Vector3(x0, 0, z1), Vector3.RIGHT, Vector3.BACK, x1 - x0],
		[Vector3(x1, 0, z0), Vector3.LEFT, Vector3.FORWARD, x1 - x0],
		[Vector3(x1, 0, z1), Vector3.FORWARD, Vector3.RIGHT, z1 - z0],
		[Vector3(x0, 0, z0), Vector3.BACK, Vector3.LEFT, z1 - z0]]
	var meter_done := false
	var ac_left: int = st.ac
	for s in sides:
		var O: Vector3 = s[0]
		var U: Vector3 = s[1]
		var N: Vector3 = s[2]
		var L: float = s[3]
		var is_front := N.z != 0.0 and signf(N.z) == f
		var n := _facade(B, st, O, U, N, L, y0, y1, storeys, sh, main and is_front, rng)
		if not main or N.x == 0.0:
			continue
		var P := func(u: float, y: float, dd: float) -> Vector3: return O + U * u + Vector3.UP * y + N * dd
		var front_u := 0.0 if is_equal_approx(O.z, fz) else L
		var inward := 1.0 if front_u == 0.0 else -1.0
		if not meter_done:
			_meter(B, P, front_u + inward * 1.3, base, y0, y1 - 0.15)
			meter_done = true
		if ac_left > 0:
			var sp := L / n
			var u := L / 2
			if n >= 2:
				u = sp * (1 + rng.randi() % (n - 1))
			else:
				u = L / 2 + (st.ww / 2.0 + 0.8) * (1.0 if rng.randf() < 0.5 else -1.0)
			if absf(u - (front_u + inward * 1.3)) > 1.6 and u > 0.8 and u < L - 0.8:
				var sy := y0 + (rng.randi() % storeys) * sh + 0.25
				_ac(B, P, N, u, sy)
				ac_left -= 1
	# belt courses between storeys
	if st.belt:
		for k in range(1, storeys):
			var yb := y0 + k * sh
			bx(B, "htrim", Vector3(x0 - 0.07, yb - 0.09, z0 - 0.07), Vector3(x1 + 0.07, yb + 0.09, z1 + 0.07))
	if st.casing:  # corner boards
		for c in [Vector2(x0, z0), Vector2(x1, z0), Vector2(x0, z1), Vector2(x1, z1)]:
			bx(B, "htrim", Vector3(c.x - 0.1, y0, c.y - 0.1), Vector3(c.x + 0.1, y1, c.y + 0.1))
	if st.flat:
		_flat_roof(B, x0, x1, z0, z1, y1)
	elif st.hip:
		var hst := st.duplicate()
		hst.ridge_x = (x1 - x0) >= (z1 - z0)
		_hip_roof(B, hst, x0, x1, z0, z1, y1, base, rng, main)
	else:
		_gable_roof(B, st, x0, x1, z0, z1, y1, base, rng, main)
	if main:
		var hw: float = st.ww / 2.0
		if st.porch and storeys >= 2:
			_porch(B, st, cx, fz, f, base, y0, minf(x1 - x0 - 1.0, st.porch_w))
		else:
			bx(B, "found", Vector3(cx - hw - 0.35, base - 0.1, fz), Vector3(cx + hw + 0.35, y0, fz + f * 1.1))
			_steps(B, cx, fz + f * 1.1, f, base, y0, hw * 2.0 + 0.5)
		# wall lamp beside the door
		var lx := cx + hw + 0.35
		bx(B, "hmetal", Vector3(lx - 0.05, y0 + 1.95, fz), Vector3(lx + 0.05, y0 + 2.05, fz + f * 0.14))
		bx(B, "hlamp", Vector3(lx - 0.08, y0 + 1.85, fz + f * 0.1), Vector3(lx + 0.08, y0 + 2.15, fz + f * 0.26))
	return y1

# ---------------------------------------------------------------------------------------------- walls
## Wall with a grid of openings. Returns the number of window columns.
static func _facade(B: MeshBuilder, st: Dictionary, O: Vector3, U: Vector3, N: Vector3, L: float, y0: float, y1: float, storeys: int, sh: float, door: bool, rng: RandomNumberGenerator) -> int:
	var P := func(u: float, y: float, d: float) -> Vector3: return O + U * u + Vector3.UP * y + N * d
	var wk: String = st.wall
	var paint: Color = st.paint
	var ww: float = st.ww
	var wh: float = st.wh
	var n := maxi(1, int((L - 1.2) / (ww + 1.6)))
	if door and n % 2 == 0:
		n = maxi(1, n - 1)
	var sp := L / n
	var balcony: bool = door and st.balcony and storeys >= 2 and not st.porch
	var cols: Array = []
	for i in n:
		var uc := sp * (i + 0.5)
		var ops: Array = []
		for s in storeys:
			var ys := y0 + s * sh
			if door and s == 0 and i == n / 2:
				ops.append([y0, y0 + 2.25, 1])
			elif balcony and s == 1 and i == n / 2:
				ops.append([ys + 0.02, ys + 2.25, 2])
			else:
				ops.append([ys + 0.85, ys + 0.85 + wh, 0])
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
	if balcony:
		_balcony(B, P, L / 2, y0 + sh, ww / 2 + 0.9)
	return n

## kind 0: window, 1: entrance door, 2: glazed balcony door.
static func _opening(B: MeshBuilder, st: Dictionary, P: Callable, U: Vector3, N: Vector3, ua: float, ub: float, ya: float, yb: float, kind: int, rng: RandomNumberGenerator) -> void:
	var wk: String = st.wall
	var paint: Color = st.paint
	var dd := 0.12 if kind == 1 else D
	# reveals: the four sides of the hole, in wall material
	q(B, wk, P.call(ua, ya, 0), P.call(ub, ya, 0), P.call(ub, ya, -dd), P.call(ua, ya, -dd), Vector3.UP, Vector2(ua, 0), Vector2(ub, 0), Vector2(ub, dd), Vector2(ua, dd), paint)
	q(B, wk, P.call(ua, yb, 0), P.call(ub, yb, 0), P.call(ub, yb, -dd), P.call(ua, yb, -dd), Vector3.DOWN, Vector2(ua, 0), Vector2(ub, 0), Vector2(ub, dd), Vector2(ua, dd), paint)
	q(B, wk, P.call(ua, ya, 0), P.call(ua, yb, 0), P.call(ua, yb, -dd), P.call(ua, ya, -dd), U, Vector2(ya, 0), Vector2(yb, 0), Vector2(yb, dd), Vector2(ya, dd), paint)
	q(B, wk, P.call(ub, ya, 0), P.call(ub, yb, 0), P.call(ub, yb, -dd), P.call(ub, ya, -dd), -U, Vector2(ya, 0), Vector2(yb, 0), Vector2(yb, dd), Vector2(ya, dd), paint)
	if kind == 1:
		# door leaf with raised panels, frame, handle, letter slot
		var dc: Color = st.door_col
		q(B, "hdoor", P.call(ua + 0.08, ya, -dd), P.call(ub - 0.08, ya, -dd), P.call(ub - 0.08, yb - 0.08, -dd), P.call(ua + 0.08, yb - 0.08, -dd), N, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), dc)
		var leaves := 2 if ub - ua > 1.5 else 1
		var lw := (ub - ua - 0.16) / leaves
		for l in leaves:
			var la := ua + 0.08 + l * lw
			for r in [[0.15, 0.95], [1.15, 1.95]]:
				bx(B, "hdoor", P.call(la + 0.14, ya + r[0], -dd), P.call(la + lw - 0.14, ya + r[1], -dd + 0.025), dc * 0.85)
		if leaves == 2:
			bx(B, "frame", P.call((ua + ub) / 2 - 0.02, ya, -dd), P.call((ua + ub) / 2 + 0.02, yb, -dd + 0.03))
		bx(B, "frame", P.call(ua, ya, -dd), P.call(ua + 0.08, yb, -dd + 0.05))
		bx(B, "frame", P.call(ub - 0.08, ya, -dd), P.call(ub, yb, -dd + 0.05))
		bx(B, "frame", P.call(ua, yb - 0.08, -dd), P.call(ub, yb, -dd + 0.05))
		bx(B, "hmetal", P.call(ub - 0.3, ya + 1.0, -dd), P.call(ub - 0.22, ya + 1.08, -dd + 0.07))
		bx(B, "hmetal", P.call(ub - 0.29, ya + 0.95, -dd), P.call(ub - 0.23, ya + 1.2, -dd + 0.03))
		if not st.porch and not st.balcony:
			# canopy on two brackets
			bx(B, "htrim", P.call(ua - 0.4, yb + 0.25, 0), P.call(ub + 0.4, yb + 0.37, 1.0))
			for bu in [ua - 0.3, ub + 0.3]:
				bx(B, "htrim", P.call(bu - 0.04, yb - 0.15, 0), P.call(bu + 0.04, yb + 0.25, 0.7))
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
		var panes := 3 if ub - ua > 1.6 else 2
		for m in range(1, panes):
			var um := ua + (ub - ua) * m / panes
			bx(B, "frame", P.call(um - 0.03, ya, fd0), P.call(um + 0.03, yb, fd1 - 0.01))
		var yt := ya + (yb - ya) * (0.8 if kind == 2 else 0.68)
		bx(B, "frame", P.call(ua, yt - 0.03, fd0), P.call(ub, yt + 0.03, fd1 - 0.01))
		if kind == 0:
			# sill sticking out of the wall with a drip edge
			bx(B, "htrim", P.call(ua - 0.08, ya - 0.07, -0.1), P.call(ub + 0.08, ya, 0.08))
			bx(B, "hmetal", P.call(ua - 0.09, ya - 0.1, 0.06), P.call(ub + 0.09, ya - 0.07, 0.1))
			if st.shutters:
				var sc: Color = st.shutter_col
				for sd in [[ua - 0.62, ua - 0.1], [ub + 0.1, ub + 0.62]]:
					bx(B, "shutter", P.call(sd[0], ya, 0.02), P.call(sd[1], yb, 0.06), sc)
					# louvre slats
					var ly := ya + 0.12
					while ly < yb - 0.1:
						bx(B, "shutter", P.call(sd[0] + 0.05, ly, 0.06), P.call(sd[1] - 0.05, ly + 0.03, 0.075), sc * 0.85)
						ly += 0.11
					bx(B, "hmetal", P.call(sd[0] + 0.03, ya + 0.3, 0.06), P.call(sd[0] + 0.08, ya + 0.34, 0.09))
	if st.casing:
		var low := 0.0 if kind != 0 else 0.07
		bx(B, "htrim", P.call(ua - 0.11, ya - low, 0), P.call(ua, yb + 0.12, 0.035))
		bx(B, "htrim", P.call(ub, ya - low, 0), P.call(ub + 0.11, yb + 0.12, 0.035))
		bx(B, "htrim", P.call(ua - 0.15, yb, 0), P.call(ub + 0.15, yb + 0.14, 0.05))
		bx(B, "htrim", P.call(ua - 0.18, yb + 0.14, 0), P.call(ub + 0.18, yb + 0.18, 0.08))
	elif kind != 1:
		# lintel over the opening
		bx(B, "htrim", P.call(ua - 0.1, yb, 0), P.call(ub + 0.1, yb + 0.18, 0.03))

# ------------------------------------------------------------------------------------------ attachments
## Stair flight from z0 (outward direction f) down to the ground: risers of about 18 cm, treads 30 cm.
static func _steps(B: MeshBuilder, cx: float, z0: float, f: float, base: float, y0: float, w: float) -> void:
	var n := maxi(1, ceili((y0 - base) / 0.18))
	var rise := (y0 - base) / n
	for i in range(1, n):
		bx(B, "found", Vector3(cx - w / 2, base - 0.1, z0), Vector3(cx + w / 2, y0 - i * rise, z0 + f * 0.3 * i))

## Covered porch across the entrance: deck, posts on bases, beam, shed roof, railings and steps.
static func _porch(B: MeshBuilder, st: Dictionary, cx: float, fz: float, f: float, base: float, y0: float, pw: float) -> void:
	var pd := 2.4
	var Z := func(d: float) -> float: return fz + f * d
	var xa := cx - pw / 2
	var xb := cx + pw / 2
	bx(B, "found", Vector3(xa, base - 0.1, Z.call(0.0)), Vector3(xb, y0 - 0.04, Z.call(pd)))
	bx(B, "hdoor", Vector3(xa + 0.03, y0 - 0.04, Z.call(0.0)), Vector3(xb - 0.03, y0 + 0.02, Z.call(pd - 0.03)), Color(0.42, 0.3, 0.2))
	var cnt := 2 if pw < 4.5 else 3
	for i in cnt:
		var px := xa + 0.2 + i * (pw - 0.4) / (cnt - 1)
		bx(B, "htrim", Vector3(px - 0.14, y0, Z.call(pd - 0.42)), Vector3(px + 0.14, y0 + 0.3, Z.call(pd - 0.14)))
		bx(B, "htrim", Vector3(px - 0.09, y0 + 0.3, Z.call(pd - 0.37)), Vector3(px + 0.09, y0 + 2.55, Z.call(pd - 0.19)))
		bx(B, "htrim", Vector3(px - 0.13, y0 + 2.45, Z.call(pd - 0.41)), Vector3(px + 0.13, y0 + 2.55, Z.call(pd - 0.15)))
	bx(B, "htrim", Vector3(xa, y0 + 2.55, Z.call(pd - 0.4)), Vector3(xb, y0 + 2.78, Z.call(pd - 0.16)))
	# shed roof from the wall down to the beam
	var rk: String = st.roof
	var th := 0.14
	var ya := y0 + 3.25
	var yb := y0 + 2.78
	var zo := pd + 0.3
	var s := (ya - yb) / zo
	var nrm := Vector3(0, 1, f * s).normalized()
	var ln := sqrt(zo * zo + (ya - yb) * (ya - yb))
	var ra := xa - 0.25
	var rb := xb + 0.25
	q(B, rk, Vector3(ra, ya + th, Z.call(0.0)), Vector3(rb, ya + th, Z.call(0.0)), Vector3(rb, yb + th, Z.call(zo)), Vector3(ra, yb + th, Z.call(zo)), nrm, Vector2(ra, 0), Vector2(rb, 0), Vector2(rb, ln), Vector2(ra, ln))
	q(B, "htrim", Vector3(ra, ya, Z.call(0.0)), Vector3(rb, ya, Z.call(0.0)), Vector3(rb, yb, Z.call(zo)), Vector3(ra, yb, Z.call(zo)), -nrm, Vector2(ra, 0), Vector2(rb, 0), Vector2(rb, ln), Vector2(ra, ln))
	for ex in [ra, rb]:
		var en := Vector3(-1 if ex == ra else 1, 0, 0)
		q(B, "htrim", Vector3(ex, ya, Z.call(0.0)), Vector3(ex, yb, Z.call(zo)), Vector3(ex, yb + th, Z.call(zo)), Vector3(ex, ya + th, Z.call(0.0)), en, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
	bx(B, "htrim", Vector3(ra, yb - 0.1, Z.call(zo)), Vector3(rb, yb + th, Z.call(zo + 0.04)))
	bx(B, "hmetal", Vector3(ra, yb - 0.2, Z.call(zo + 0.04)), Vector3(rb, yb - 0.05, Z.call(zo + 0.18)))
	# railings: front (with a gap for the steps) and both sides
	var gap := 0.9
	for seg in [[xa + 0.2, cx - gap], [cx + gap, xb - 0.2]]:
		_rail_x(B, seg[0], seg[1], Z.call(pd - 0.28), y0)
	for ex in [xa + 0.2, xb - 0.2]:
		_rail_z(B, ex, Z.call(0.05), Z.call(pd - 0.28), y0)
	bx(B, "found", Vector3(cx - gap, base - 0.1, Z.call(pd)), Vector3(cx + gap, y0 - 0.04, Z.call(pd + 0.01)))
	_steps(B, cx, Z.call(pd), f, base, y0, gap * 2.0)

static func _rail_x(B: MeshBuilder, a: float, b: float, z: float, y0: float) -> void:
	if b - a < 0.3:
		return
	bx(B, "htrim", Vector3(a, y0 + 0.85, z - 0.05), Vector3(b, y0 + 0.93, z + 0.05))
	bx(B, "htrim", Vector3(a, y0 + 0.1, z - 0.03), Vector3(b, y0 + 0.16, z + 0.03))
	var x := a + 0.08
	while x < b - 0.04:
		bx(B, "htrim", Vector3(x - 0.02, y0 + 0.16, z - 0.02), Vector3(x + 0.02, y0 + 0.85, z + 0.02))
		x += 0.14

static func _rail_z(B: MeshBuilder, x: float, a: float, b: float, y0: float) -> void:
	var lo := minf(a, b)
	var hi := maxf(a, b)
	bx(B, "htrim", Vector3(x - 0.05, y0 + 0.85, lo), Vector3(x + 0.05, y0 + 0.93, hi))
	bx(B, "htrim", Vector3(x - 0.03, y0 + 0.1, lo), Vector3(x + 0.03, y0 + 0.16, hi))
	var z := lo + 0.08
	while z < hi - 0.04:
		bx(B, "htrim", Vector3(x - 0.02, y0 + 0.16, z - 0.02), Vector3(x + 0.02, y0 + 0.85, z + 0.02))
		z += 0.14

## Balcony slab on brackets with a metal balustrade, in facade coordinates (P: u, y, out).
static func _balcony(B: MeshBuilder, P: Callable, uc: float, ys: float, hw: float) -> void:
	var dep := 1.3
	bx(B, "found", P.call(uc - hw, ys - 0.12, 0), P.call(uc + hw, ys + 0.06, dep))
	bx(B, "hmetal", P.call(uc - hw - 0.01, ys - 0.14, dep - 0.02), P.call(uc + hw + 0.01, ys - 0.1, dep + 0.02))
	for bu in [uc - hw + 0.3, uc + hw - 0.3]:
		bx(B, "hmetal", P.call(bu - 0.03, ys - 0.7, 0), P.call(bu + 0.03, ys - 0.12, 0.25))
		bx(B, "hmetal", P.call(bu - 0.03, ys - 0.3, 0), P.call(bu + 0.03, ys - 0.12, dep - 0.2))
	var y := ys + 0.06
	bx(B, "hmetal", P.call(uc - hw + 0.03, y + 0.95, dep - 0.09), P.call(uc + hw - 0.03, y + 1.0, dep - 0.03))
	bx(B, "hmetal", P.call(uc - hw + 0.03, y + 0.1, dep - 0.08), P.call(uc + hw - 0.03, y + 0.13, dep - 0.04))
	var u := uc - hw + 0.1
	while u < uc + hw - 0.05:
		bx(B, "hmetal", P.call(u - 0.012, y, dep - 0.075), P.call(u + 0.012, y + 0.95, dep - 0.05))
		u += 0.12
	for eu in [uc - hw + 0.03, uc + hw - 0.09]:
		bx(B, "hmetal", P.call(eu, y + 0.95, 0), P.call(eu + 0.06, y + 1.0, dep - 0.03))
		bx(B, "hmetal", P.call(eu, y + 0.1, 0), P.call(eu + 0.06, y + 0.13, dep - 0.03))
		var dd := 0.1
		while dd < dep - 0.1:
			bx(B, "hmetal", P.call(eu + 0.018, y, dd - 0.012), P.call(eu + 0.042, y + 0.95, dd + 0.012))
			dd += 0.12

## Split air-conditioner outdoor unit on wall brackets, with fan grille and refrigerant lines.
static func _ac(B: MeshBuilder, P: Callable, N: Vector3, u: float, y: float) -> void:
	bx(B, "htrim", P.call(u - 0.42, y, 0.06), P.call(u + 0.42, y + 0.58, 0.38))
	q(B, "hdoor", P.call(u - 0.08, y + 0.07, 0.385), P.call(u + 0.36, y + 0.07, 0.385), P.call(u + 0.36, y + 0.51, 0.385), P.call(u - 0.08, y + 0.51, 0.385), N,
		Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Color(0.06, 0.06, 0.06))
	for gy in [0.14, 0.22, 0.3, 0.38, 0.46]:
		bx(B, "hmetal", P.call(u - 0.08, y + gy, 0.385), P.call(u + 0.36, y + gy + 0.015, 0.395))
	for bu in [u - 0.32, u + 0.32]:
		bx(B, "hmetal", P.call(bu - 0.025, y - 0.05, 0), P.call(bu + 0.025, y, 0.42))
		bx(B, "hmetal", P.call(bu - 0.025, y - 0.4, 0), P.call(bu + 0.025, y - 0.05, 0.05))
	bx(B, "htrim", P.call(u - 0.62, y + 0.12, 0), P.call(u - 0.42, y + 0.24, 0.14))
	bx(B, "htrim", P.call(u - 0.62, y + 0.24, 0), P.call(u - 0.52, y + 1.4, 0.1))
	bx(B, "hmetal", P.call(u + 0.3, y - 1.2, 0.02), P.call(u + 0.33, y, 0.05))

## Electricity meter cabinet with a conduit to the eave and a yellow gas pipe.
static func _meter(B: MeshBuilder, P: Callable, u: float, base: float, y0: float, ytop: float) -> void:
	var grey := Color(0.55, 0.57, 0.55)
	bx(B, "hdoor", P.call(u - 0.3, y0 + 0.8, 0), P.call(u + 0.3, y0 + 1.6, 0.2), grey)
	bx(B, "hdoor", P.call(u - 0.33, y0 + 1.6, 0), P.call(u + 0.33, y0 + 1.65, 0.25), grey * 0.9)
	bx(B, "hmetal", P.call(u - 0.26, y0 + 1.3, 0.2), P.call(u - 0.02, y0 + 1.52, 0.205))
	bx(B, "hmetal", P.call(u - 0.03, y0 + 1.65, 0.04), P.call(u + 0.03, ytop, 0.1))
	var yel := Color(0.85, 0.65, 0.05)
	bx(B, "hdoor", P.call(u + 0.6, base, 0.03), P.call(u + 0.66, y0 + 1.2, 0.09), yel)
	bx(B, "hdoor", P.call(u + 0.6, y0 + 1.14, 0.03), P.call(u + 1.3, y0 + 1.2, 0.09), yel)
	bx(B, "hdoor", P.call(u + 0.55, y0 + 0.6, 0.0), P.call(u + 0.71, y0 + 0.72, 0.13), yel * 0.8)

# ---------------------------------------------------------------------------------------------- roofs
static func _chimney(B: MeshBuilder, M: Callable, cs: float, ct: float, ybot: float, ytop: float) -> void:
	bx(B, "house_b_trim", M.call(cs - 0.4, ybot, ct - 0.35), M.call(cs + 0.4, ytop, ct + 0.35))
	bx(B, "htrim", M.call(cs - 0.48, ytop, ct - 0.43), M.call(cs + 0.48, ytop + 0.12, ct + 0.43))
	bx(B, "found", M.call(cs - 0.3, ytop + 0.12, ct - 0.12), M.call(cs - 0.06, ytop + 0.45, ct + 0.12))
	bx(B, "found", M.call(cs + 0.06, ytop + 0.12, ct - 0.12), M.call(cs + 0.3, ytop + 0.38, ct + 0.12))
	# lead flashing ring where it meets the roof is hidden by the slab; a drip band near the top
	bx(B, "found", M.call(cs - 0.44, ytop - 0.35, ct - 0.39), M.call(cs + 0.44, ytop - 0.27, ct + 0.39))

static func _gable_roof(B: MeshBuilder, st: Dictionary, x0: float, x1: float, z0: float, z1: float, y1: float, base: float, rng: RandomNumberGenerator, chimney := true) -> void:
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
		q(B, "htrim", M.call(sa, e, te), M.call(sb, e, te), M.call(sb, top, tc), M.call(sa, top, tc), -nrm,
			Vector2(sa, 0), Vector2(sb, 0), Vector2(sb, slope_len), Vector2(sa, slope_len))
		# fascia board on the eave edge, gutter under it
		var tf: float = te + side * 0.03
		bx(B, "htrim", M.call(sa, e - 0.12, te), M.call(sb, e + th, tf))
		bx(B, "hmetal", M.call(sa, e - 0.22, tf), M.call(sb, e - 0.06, tf + side * 0.14))
		# barge boards: end caps of the slab at both gable ends
		for se in [sa, sb]:
			var ns: float = -1.0 if se == sa else 1.0
			q(B, "htrim", M.call(se, e - 0.1, te), M.call(se, top - 0.1, tc), M.call(se, top + th, tc), M.call(se, e + th, te), MN.call(ns, 0.0, 0.0),
				Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
		# downspouts at both ends of this eave, down the wall corner, with a shoe at the bottom
		for sd in [s0 + 0.15, s1 - 0.15]:
			var tw: float = tc + side * hs
			bx(B, "hmetal", M.call(sd - 0.05, base + 0.25, tw + side * 0.02), M.call(sd + 0.05, e - 0.15, tw + side * 0.12))
			bx(B, "hmetal", M.call(sd - 0.05, e - 0.25, tw + side * 0.02), M.call(sd + 0.05, e - 0.15, tf + side * 0.1))
			bx(B, "hmetal", M.call(sd - 0.05, base + 0.05, tw + side * 0.02), M.call(sd + 0.05, base + 0.25, tw + side * 0.35))
	# gable triangles in the wall material
	for se in [s0, s1]:
		var ns: float = -1.0 if se == s0 else 1.0
		q(B, wk, M.call(se, y1, t0), M.call(se, y1, t1), M.call(se, top, tc), M.call(se, top, tc), MN.call(ns, 0.0, 0.0),
			Vector2(t0, y1), Vector2(t1, y1), Vector2(tc, top), Vector2(tc, top), st.paint)
		# louvred vent in the gable
		var vy := y1 + rise * 0.35
		bx(B, "frame", M.call(se + ns * 0.04, vy, tc - 0.35), M.call(se, vy + 0.55, tc + 0.35))
		var ly := vy + 0.08
		while ly < vy + 0.5:
			bx(B, "frame", M.call(se + ns * 0.09, ly, tc - 0.3), M.call(se, ly + 0.04, tc + 0.3))
			ly += 0.1
	# ridge cap
	bx(B, rk, M.call(sa, top + th - 0.05, tc - 0.14), M.call(sb, top + th + 0.08, tc + 0.14))
	if chimney:
		_chimney(B, M, lerpf(s0, s1, 0.2 if rng.randf() < 0.5 else 0.8), tc + rng.randf_range(-hs * 0.4, hs * 0.4), y1 - 0.5, top + 1.1)

## Hip roof: four slopes, ridge along the longer side (st.ridge_x must point along it).
static func _hip_roof(B: MeshBuilder, st: Dictionary, x0: float, x1: float, z0: float, z1: float, y1: float, base: float, rng: RandomNumberGenerator, chimney := true) -> void:
	var rx: bool = st.ridge_x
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
	var ov := 0.5
	var th := 0.2
	var e := y1 - ov * k
	var top := y1 + hs * k
	var sa := s0 - ov
	var sb := s1 + ov
	var ta := t0 - ov
	var tb := t1 + ov
	var ra := s0 + hs
	var rb := s1 - hs
	if rb < ra:
		ra = (s0 + s1) / 2
		rb = ra
	var sl := (hs + ov) / cos(st.pitch)
	for side in [-1.0, 1.0]:
		var te: float = tc + side * (hs + ov)
		var nrm: Vector3 = MN.call(0.0, 1.0, side * k)
		q(B, rk, M.call(sa, e + th, te), M.call(sb, e + th, te), M.call(rb, top + th, tc), M.call(ra, top + th, tc), nrm,
			Vector2(sa, 0), Vector2(sb, 0), Vector2(rb, sl), Vector2(ra, sl))
		q(B, "htrim", M.call(sa, e, te), M.call(sb, e, te), M.call(rb, top, tc), M.call(ra, top, tc), -nrm,
			Vector2(sa, 0), Vector2(sb, 0), Vector2(rb, sl), Vector2(ra, sl))
		var tf: float = te + side * 0.03
		bx(B, "htrim", M.call(sa, e - 0.12, te), M.call(sb, e + th, tf))
		bx(B, "hmetal", M.call(sa - 0.03, e - 0.22, tf), M.call(sb + 0.03, e - 0.06, tf + side * 0.14))
	for end in [-1.0, 1.0]:
		var se: float = sa if end < 0 else sb
		var sr: float = ra if end < 0 else rb
		var nrm: Vector3 = MN.call(end * k, 1.0, 0.0)
		q(B, rk, M.call(se, e + th, ta), M.call(se, e + th, tb), M.call(sr, top + th, tc), M.call(sr, top + th, tc), nrm,
			Vector2(ta, 0), Vector2(tb, 0), Vector2(tc, sl), Vector2(tc, sl))
		q(B, "htrim", M.call(se, e, ta), M.call(se, e, tb), M.call(sr, top, tc), M.call(sr, top, tc), -nrm,
			Vector2(ta, 0), Vector2(tb, 0), Vector2(tc, sl), Vector2(tc, sl))
		var sf: float = se + end * 0.03
		bx(B, "htrim", M.call(se, e - 0.12, ta), M.call(sf, e + th, tb))
		bx(B, "hmetal", M.call(sf, e - 0.22, ta), M.call(sf + end * 0.14, e - 0.06, tb))
	# ridge cap and hip caps (short raised strips along the hip lines)
	if rb > ra:
		bx(B, rk, M.call(ra, top + th - 0.05, tc - 0.14), M.call(rb, top + th + 0.08, tc + 0.14))
	for end in [-1.0, 1.0]:
		var se: float = sa if end < 0 else sb
		var sr: float = ra if end < 0 else rb
		for tt in [ta, tb]:
			var a: Vector3 = M.call(se, e + th + 0.04, tt)
			var b: Vector3 = M.call(sr, top + th + 0.04, tc)
			var dir := (b - a).normalized()
			var side := dir.cross(Vector3.UP).normalized() * 0.1
			var up := side.cross(dir).normalized()
			if up.y < 0:
				up = -up
			q(B, rk, a - side, a + side, b + side, b - side, up, Vector2(0, 0), Vector2(0.2, 0), Vector2(0.2, a.distance_to(b)), Vector2(0, a.distance_to(b)))
	# downspouts at the four corners
	for sd in [s0 + 0.15, s1 - 0.15]:
		for side in [-1.0, 1.0]:
			var tw: float = tc + side * hs
			var tf: float = tc + side * (hs + ov + 0.03)
			bx(B, "hmetal", M.call(sd - 0.05, base + 0.25, tw + side * 0.02), M.call(sd + 0.05, e - 0.15, tw + side * 0.12))
			bx(B, "hmetal", M.call(sd - 0.05, e - 0.25, tw + side * 0.02), M.call(sd + 0.05, e - 0.15, tf + side * 0.1))
			bx(B, "hmetal", M.call(sd - 0.05, base + 0.05, tw + side * 0.02), M.call(sd + 0.05, base + 0.25, tw + side * 0.35))
	if chimney:
		_chimney(B, M, lerpf(ra, rb, 0.25 if rng.randf() < 0.5 else 0.75), tc + rng.randf_range(-hs * 0.3, hs * 0.3), y1 - 0.5, top + 1.0)

static func _flat_roof(B: MeshBuilder, x0: float, x1: float, z0: float, z1: float, y1: float) -> void:
	B.top("roof", x0 - 0.3, x1 + 0.3, y1 + 0.25, z0 - 0.3, z1 + 0.3)
	bx(B, "htrim", Vector3(x0 - 0.3, y1, z0 - 0.3), Vector3(x1 + 0.3, y1 + 0.25, z1 + 0.3))
	for p in [[x0 - 0.3, x1 + 0.3, z0 - 0.3, z0 - 0.1], [x0 - 0.3, x1 + 0.3, z1 + 0.1, z1 + 0.3], [x0 - 0.3, x0 - 0.1, z0 - 0.1, z1 + 0.1], [x1 + 0.1, x1 + 0.3, z0 - 0.1, z1 + 0.1]]:
		bx(B, "htrim", Vector3(p[0], y1 + 0.25, p[2]), Vector3(p[1], y1 + 0.8, p[3]))
		bx(B, "hmetal", Vector3(p[0], y1 + 0.8, p[2]), Vector3(p[1], y1 + 0.86, p[3]))
	# rooftop: hatch, vent pipes, a solar-water tank
	var cx := (x0 + x1) / 2
	var cz := (z0 + z1) / 2
	bx(B, "hmetal", Vector3(cx - 0.5, y1 + 0.25, cz - 0.5), Vector3(cx + 0.5, y1 + 0.6, cz + 0.5))
	for v in [Vector2(x0 + 1.2, z0 + 1.0), Vector2(x1 - 1.5, z1 - 1.2)]:
		bx(B, "hmetal", Vector3(v.x - 0.06, y1 + 0.25, v.y - 0.06), Vector3(v.x + 0.06, y1 + 1.1, v.y + 0.06))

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
	var storeys := 1 if rng.randf() < 0.3 else 2
	var flat := kind == "plaster" and rng.randf() < 0.3
	var porch := not flat and storeys == 2 and rng.randf() < 0.4
	return {
		"wall": "hw_" + kind,
		"paint": cols[rng.randi() % cols.size()],
		"roof": "slate" if town == "ski" or rng.randf() < 0.35 else ("slate2" if rng.randf() < 0.4 else "tiles"),
		"storeys": storeys,
		"storey_h": rng.randf_range(2.7, 3.0),
		"plinth": rng.randf_range(0.35, 0.8),
		"flat": flat,
		"hip": not flat and rng.randf() < 0.3,
		"wing": not flat and rng.randf() < 0.4,
		"wing_proj": rng.randf_range(2.0, 3.5),
		"wing_left": rng.randf() < 0.5,
		"porch": porch,
		"porch_w": rng.randf_range(3.6, 6.0),
		"balcony": not porch and storeys == 2 and rng.randf() < 0.4,
		"belt": storeys == 2 and (kind == "plaster" or kind == "brick") and rng.randf() < 0.6,
		"ac": rng.randi() % 3,
		"casing": kind == "siding" or kind == "blue",
		"shutters": kind != "brick" and rng.randf() < 0.45,
		"shutter_col": shutters[rng.randi() % shutters.size()],
		"door_col": doors[rng.randi() % doors.size()],
		"ridge_x": rng.randf() < 0.65,
		"pitch": deg_to_rad(rng.randf_range(28, 42)),
		"ww": rng.randf_range(1.0, 1.35),
		"wh": rng.randf_range(1.3, 1.55),
	}

# ------------------------------------------------------------------------------------------ warehouse
## Wall of a facade with rectangular holes [u0, u1, ya, yb] (sorted by u, not overlapping in u).
static func _holed(B: MeshBuilder, k: String, col: Color, P: Callable, N: Vector3, L: float, ya: float, yb: float, holes: Array) -> void:
	var wq := func(u0: float, u1: float, a: float, b: float) -> void:
		if u1 - u0 > 0.001 and b - a > 0.001:
			q(B, k, P.call(u0, a, 0), P.call(u1, a, 0), P.call(u1, b, 0), P.call(u0, b, 0), N, Vector2(u0, a), Vector2(u1, a), Vector2(u1, b), Vector2(u0, b), col)
	var prev := 0.0
	for h in holes:
		wq.call(prev, h[0], ya, yb)
		wq.call(h[0], h[1], ya, h[2])
		wq.call(h[0], h[1], h[3], yb)
		prev = h[1]
	wq.call(prev, L, ya, yb)

## Recessed hole: reveals in material k, a back panel in material back.
static func _recess(B: MeshBuilder, k: String, col: Color, back: String, bcol: Color, P: Callable, U: Vector3, N: Vector3, ua: float, ub: float, ya: float, yb: float, dd: float) -> void:
	q(B, k, P.call(ua, ya, 0), P.call(ub, ya, 0), P.call(ub, ya, -dd), P.call(ua, ya, -dd), Vector3.UP, Vector2(ua, 0), Vector2(ub, 0), Vector2(ub, dd), Vector2(ua, dd), col)
	q(B, k, P.call(ua, yb, 0), P.call(ub, yb, 0), P.call(ub, yb, -dd), P.call(ua, yb, -dd), Vector3.DOWN, Vector2(ua, 0), Vector2(ub, 0), Vector2(ub, dd), Vector2(ua, dd), col)
	q(B, k, P.call(ua, ya, 0), P.call(ua, yb, 0), P.call(ua, yb, -dd), P.call(ua, ya, -dd), U, Vector2(ya, 0), Vector2(yb, 0), Vector2(yb, dd), Vector2(ya, dd), col)
	q(B, k, P.call(ub, ya, 0), P.call(ub, yb, 0), P.call(ub, yb, -dd), P.call(ub, ya, -dd), -U, Vector2(ya, 0), Vector2(yb, 0), Vector2(yb, dd), Vector2(ya, dd), col)
	q(B, back, P.call(ua, ya, -dd), P.call(ub, ya, -dd), P.call(ub, yb, -dd), P.call(ua, yb, -dd), N, Vector2(ua, ya), Vector2(ub, ya), Vector2(ub, yb), Vector2(ua, yb), bcol)

## Corrugated-metal warehouse: concrete base band, roller doors with docks on the front, ribbon windows
## on the other sides, low gable roof with gutters and downspouts, roof vents.
static func warehouse(B: MeshBuilder, x0: float, x1: float, z0: float, z1: float, h: float, front_z: float, rng: RandomNumberGenerator) -> void:
	var base := City.CURB
	var band := base + 1.1
	var y1 := base + h
	var paint: Color = [Color(0.75, 0.2, 0.15), Color(0.55, 0.6, 0.62), Color(0.85, 0.85, 0.82), Color(0.3, 0.42, 0.5), Color(0.45, 0.5, 0.4), Color(0.8, 0.65, 0.35)][rng.randi() % 6]
	var dcol: Color = [Color(0.85, 0.85, 0.8), Color(0.7, 0.5, 0.15), Color(0.3, 0.35, 0.4)][rng.randi() % 3]
	var sides := [
		[Vector3(x0, 0, z1), Vector3.RIGHT, Vector3.BACK, x1 - x0],
		[Vector3(x1, 0, z0), Vector3.LEFT, Vector3.FORWARD, x1 - x0],
		[Vector3(x1, 0, z1), Vector3.FORWARD, Vector3.RIGHT, z1 - z0],
		[Vector3(x0, 0, z0), Vector3.BACK, Vector3.LEFT, z1 - z0]]
	for s in sides:
		var O: Vector3 = s[0]
		var U: Vector3 = s[1]
		var N: Vector3 = s[2]
		var L: float = s[3]
		var P := func(u: float, y: float, d: float) -> Vector3: return O + U * u + Vector3.UP * y + N * d
		var front: bool = N.z != 0.0 and signf(N.z) == signf(front_z - (z0 + z1) / 2)
		var holes: Array = []
		if front:
			var nd := maxi(1, int(L / 11.0))
			for i in nd:
				var uc := L * (i + 0.5) / nd
				holes.append([uc - 2.2, uc + 2.2, base, base + 4.6])
		elif L > 8.0:
			var nw := maxi(1, int((L - 4.0) / 5.0))
			for i in nw:
				var uc := 2.0 + (L - 4.0) * (i + 0.5) / nw
				holes.append([uc - 1.9, uc + 1.9, y1 - 2.6, y1 - 1.5])
		# concrete band below, corrugated metal above (holes cut through both)
		var lo: Array = []
		var hi: Array = []
		for hh in holes:
			if hh[2] < band:
				lo.append([hh[0], hh[1], hh[2], band])
				hi.append([hh[0], hh[1], band, hh[3]])
			else:
				hi.append(hh)
		_holed(B, "found", Color.WHITE, P, N, L, base, band, lo)
		_holed(B, "hw_metal", paint, P, N, L, band, y1, hi)
		bx(B, "htrim", P.call(0, band - 0.05, 0), P.call(L, band + 0.05, 0.06))
		for hh in holes:
			var ua: float = hh[0]
			var ub: float = hh[1]
			var ya: float = hh[2]
			var yb: float = hh[3]
			if front:
				_recess(B, "hmetal", Color.WHITE, "roller", dcol, P, U, N, ua, ub, ya, yb, 0.3)
				bx(B, "hmetal", P.call(ua - 0.15, ya, 0), P.call(ua, yb + 0.15, 0.12))
				bx(B, "hmetal", P.call(ub, ya, 0), P.call(ub + 0.15, yb + 0.15, 0.12))
				bx(B, "hmetal", P.call(ua - 0.15, yb, 0), P.call(ub + 0.15, yb + 0.5, 0.25))   # roller box
				# yellow-black bumpers and a lamp over the door
				bx(B, "hdoor", P.call(ua - 0.5, base, 0), P.call(ua - 0.25, base + 1.0, 0.3), Color(0.9, 0.7, 0.05))
				bx(B, "hdoor", P.call(ub + 0.25, base, 0), P.call(ub + 0.5, base + 1.0, 0.3), Color(0.9, 0.7, 0.05))
				bx(B, "hmetal", P.call((ua + ub) / 2 - 0.25, yb + 0.9, 0), P.call((ua + ub) / 2 + 0.25, yb + 1.05, 0.5))
			else:
				_recess(B, "hmetal", Color.WHITE, "hglass", Color(rng.randf() * 0.7, 0.0, 0.0), P, U, N, ua, ub, ya, yb, 0.12)
				var m := ua + 0.95
				while m < ub - 0.5:
					bx(B, "hmetal", P.call(m - 0.04, ya, -0.12), P.call(m + 0.04, yb, -0.06))
					m += 0.95
				bx(B, "hmetal", P.call(ua - 0.05, ya - 0.08, 0), P.call(ub + 0.05, ya, 0.1))
		# personnel door with a small canopy next to the first roller door
		if front and holes.size() > 0:
			var du: float = holes[0][0] - 2.2
			if du > 1.0:
				_recess(B, "found", Color.WHITE, "hdoor", Color(0.25, 0.3, 0.35), P, U, N, du - 0.5, du + 0.5, base, base + 2.2, 0.1)
				bx(B, "hmetal", P.call(du - 0.8, base + 2.5, 0), P.call(du + 0.8, base + 2.6, 0.9))
	var st := {"ridge_x": x1 - x0 > z1 - z0, "pitch": deg_to_rad(9.0), "roof": "hroof", "wall": "hw_metal", "paint": paint}
	_gable_roof(B, st, x0, x1, z0, z1, y1, base, rng, false)
	# roof ventilators along the ridge
	var cx := (x0 + x1) / 2
	var cz := (z0 + z1) / 2
	var rx: bool = st.ridge_x
	var top := y1 + (minf(x1 - x0, z1 - z0) / 2) * tan(st.pitch) + 0.2
	var ln := (x1 - x0) if rx else (z1 - z0)
	var nv := int(ln / 9.0)
	for i in nv:
		var s := -ln / 2 + ln * (i + 0.5) / nv
		var p := Vector3(cx + s, top, cz) if rx else Vector3(cx, top, cz + s)
		bx(B, "hmetal", p - Vector3(0.45, 0.1, 0.45), p + Vector3(0.45, 0.8, 0.45))
		bx(B, "hmetal", p - Vector3(0.6, -0.8, 0.6), p + Vector3(0.6, 0.95, 0.6))
