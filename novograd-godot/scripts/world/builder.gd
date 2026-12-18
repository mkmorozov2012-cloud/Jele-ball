class_name MeshBuilder
extends RefCounted
## Collects quads per material key and turns them into one ArrayMesh surface per key.
## UVs are in metres; COLOR carries per-building data for the facade shader.

var _st := {}

func _surface(k: String) -> SurfaceTool:
	if not _st.has(k):
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st[k] = s
	return _st[k]

## a,b,c,d counter-clockwise seen from the side the normal points to.
func quad(k: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, col := Color.WHITE) -> void:
	var s := _surface(k)
	for v in [[a, ua], [c, uc], [b, ub], [a, ua], [d, ud], [c, uc]]: # Godot front faces are clockwise
		s.set_normal(n)
		s.set_uv(v[1])
		s.set_color(col)
		s.add_vertex(v[0])

## Four walls of an axis-aligned box; u runs along the perimeter, v is the height (metres).
func walls(k: String, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, col := Color.WHITE) -> void:
	var w := x1 - x0
	var d := z1 - z0
	var u := 0.0
	quad(k, Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.BACK, Vector2(u, y0), Vector2(u + w, y0), Vector2(u + w, y1), Vector2(u, y1), col)
	u += w
	quad(k, Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3.RIGHT, Vector2(u, y0), Vector2(u + d, y0), Vector2(u + d, y1), Vector2(u, y1), col)
	u += d
	quad(k, Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3.FORWARD, Vector2(u, y0), Vector2(u + w, y0), Vector2(u + w, y1), Vector2(u, y1), col)
	u += w
	quad(k, Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0), Vector3.LEFT, Vector2(u, y0), Vector2(u + d, y0), Vector2(u + d, y1), Vector2(u, y1), col)

## Upward-facing rectangle (UV = world x/z in metres).
func top(k: String, x0: float, x1: float, y: float, z0: float, z1: float, col := Color.WHITE) -> void:
	quad(k, Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(x1, y, z0), Vector3(x0, y, z0), Vector3.UP, Vector2(x0, z1), Vector2(x1, z1), Vector2(x1, z0), Vector2(x0, z0), col)

func box(k: String, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, col := Color.WHITE) -> void:
	walls(k, x0, x1, y0, y1, z0, z1, col)
	top(k, x0, x1, y1, z0, z1, col)

## One MeshInstance3D per material key under `parent`.
func commit(parent: Node3D, mats: Dictionary, shadows := true) -> void:
	for k in _st:
		var s: SurfaceTool = _st[k]
		s.generate_tangents()
		var mi := MeshInstance3D.new()
		mi.mesh = s.commit()
		mi.material_override = mats[k]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
	_st.clear()
