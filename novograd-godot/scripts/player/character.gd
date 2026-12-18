class_name Character
extends RefCounted
## People from tools/blender/make_humans.py: one rig, body types as blend shapes (M1..M6, F1..F5),
## two hair styles, clothing materials named Skin/Jacket/Shirt/Pants/Shoes/Hair.

const BODIES := ["M1", "M2", "M3", "M4", "M5", "M6", "F1", "F2", "F3", "F4", "F5"]
const SCENE := preload("res://assets/characters/people.glb")

## Returns the model root; colours: {material name: Color}.
static func create(colors: Dictionary, body := "M1", long_hair := false) -> Node3D:
	var root: Node3D = SCENE.instantiate()
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.name.begins_with("HairLong"):
			m.visible = long_hair
		elif m.name.begins_with("HairShort"):
			m.visible = not long_hair
		for i in m.mesh.get_blend_shape_count():
			m.set_blend_shape_value(i, 1.0 if m.mesh.get_blend_shape_name(i) == body else 0.0)
		for s in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(s)
			if mat and colors.has(mat.resource_name):
				var c: BaseMaterial3D = mat.duplicate()
				c.albedo_color = colors[mat.resource_name]
				m.set_surface_override_material(s, c)
	return root

static func anim_player(root: Node) -> AnimationPlayer:
	return root.find_child("AnimationPlayer", true, false) as AnimationPlayer
