class_name Models
extends RefCounted

## Loads the generated 3D assets (GLB) and normalises them for the game:
## orientation is fixed up, the model is scaled to a target size, centred on the
## origin and (for characters) dropped so its feet sit at y = 0.
##
## Assets are optional: when a file is missing or fails to import, `build()`
## returns null and the caller falls back to its placeholder mesh.

const BLADE := "res://assets/models/blade.glb"
const GRUNT := "res://assets/models/grunt.glb"
const ELITE := "res://assets/models/elite.glb"

## rot: rotation (euler radians) that turns the raw export upright.
## width / height: the dimension that gets normalised (0 = unused).
## ground: true keeps the model's bottom edge on y = 0.
const SPECS := {
	"blade": {"path": BLADE, "rot": Vector3.ZERO, "width": 1.35, "height": 0.0, "ground": false},
	"grunt": {"path": GRUNT, "rot": Vector3.ZERO, "width": 1.25, "height": 0.0, "ground": true},
	"elite": {"path": ELITE, "rot": Vector3.ZERO, "width": 0.0, "height": 2.4, "ground": true},
}

static var _cache := {}


class Bounds:
	var box := AABB()
	var empty := true

	func add(other: AABB) -> void:
		if empty:
			box = other
			empty = false
		else:
			box = box.merge(other)


static func has(kind: String) -> bool:
	if not SPECS.has(kind):
		return false
	return ResourceLoader.exists(SPECS[kind]["path"])


static func build(kind: String) -> Node3D:
	if not has(kind):
		return null
	var spec: Dictionary = SPECS[kind]
	var path: String = spec["path"]
	if not _cache.has(path):
		_cache[path] = load(path)
	var packed: PackedScene = _cache[path]
	if packed == null:
		return null
	var inst: Node3D = packed.instantiate()
	# Generated scenes occasionally ship a stray camera; it must not join our world.
	for cam in inst.find_children("*", "Camera3D", true, false):
		cam.queue_free()

	var rot: Vector3 = spec["rot"]
	var basis := Basis.from_euler(rot)
	var raw := _bounds(inst, Transform3D(basis, Vector3.ZERO))
	if raw.empty or raw.box.size == Vector3.ZERO:
		inst.queue_free()
		return null

	var box: AABB = raw.box
	var scale := 1.0
	if float(spec["height"]) > 0.0:
		scale = float(spec["height"]) / maxf(0.001, box.size.y)
	else:
		scale = float(spec["width"]) / maxf(0.001, maxf(box.size.x, box.size.z))

	var center := box.get_center()
	var offset := Vector3(-center.x, -box.position.y if bool(spec["ground"]) else -center.y, -center.z) * scale
	inst.transform = Transform3D(basis.scaled(Vector3.ONE * scale), offset)

	var pivot := Node3D.new()
	pivot.name = "Art"
	pivot.add_child(inst)
	return pivot


## Every mesh instance under `root`, in tree order.
static func mesh_instances(root: Node3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for node in root.find_children("*", "MeshInstance3D", true, false):
		out.append(node as MeshInstance3D)
	return out


## The generated PBR materials are fully metallic, and a metallic surface with no
## reflection probe renders almost black under this scene's key light. Flattening
## them to a mostly-diffuse response keeps the art readable at the game's zoom.
static func warm_up(root: Node3D, tint := Color(1.08, 1.02, 0.96)) -> void:
	for mi in mesh_instances(root):
		var mesh := mi.mesh
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var mat := mi.get_active_material(i)
			if mat is BaseMaterial3D:
				var dup: BaseMaterial3D = mat.duplicate()
				dup.albedo_color = dup.albedo_color * tint
				dup.metallic = minf(dup.metallic, 0.12)
				dup.roughness = clampf(dup.roughness, 0.6, 1.0)
				mi.set_surface_override_material(i, dup)


static func _bounds(node: Node3D, xform: Transform3D) -> Bounds:
	var acc := Bounds.new()
	_walk(node, xform, acc)
	return acc


static func _walk(node: Node3D, xform: Transform3D, acc: Bounds) -> void:
	var here := xform * node.transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			acc.add(here * mi.get_aabb())
	for child in node.get_children():
		if child is Node3D:
			_walk(child as Node3D, here, acc)
