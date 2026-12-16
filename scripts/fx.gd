class_name FX
extends RefCounted

## Visual feedback helpers.
##
## The generated FX art in `assets/fx/` is painted on black, so everything is
## composited additively and black pixels simply disappear. Each entry point
## falls back to the original primitive when the texture is missing, so the game
## still runs on a bare checkout.

const DIR := "res://assets/fx/"
const TIER_WARM := 500.0
const TIER_HOT := 5000.0

static var _textures := {}
static var _grain_rect: TextureRect = null


static func scene_root() -> Node:
	var loop := Engine.get_main_loop()
	if loop is SceneTree and loop.current_scene:
		return loop.current_scene
	return null


static func texture(file: String) -> Texture2D:
	if _textures.has(file):
		return _textures[file]
	var tex: Texture2D = null
	var path := DIR + file
	if ResourceLoader.exists(path):
		tex = load(path)
	_textures[file] = tex
	return tex


static func _additive(tex: Texture2D) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = tex
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	return mat


## Quad sprite whose long side spans `metres` at scale 1.
static func _sprite(tex: Texture2D, metres: float) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = metres / float(tex.get_width())
	s.shaded = false
	s.material_override = _additive(tex)
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.render_priority = 2
	return s


static func format_number(v: float) -> String:
	if v >= 1000000.0:
		return "%.2fM" % (v / 1000000.0)
	if v >= 10000.0:
		return "%dk" % roundi(v / 1000.0)
	return str(roundi(v))


static func tier_color(v: float, crit: bool) -> Color:
	if crit or v >= TIER_HOT:
		return Color(1.0, 0.96, 0.85)
	if v >= TIER_WARM:
		return Color(1.0, 0.55, 0.12)
	return Color(0.92, 0.92, 0.92)


static func tier_size(v: float, crit: bool) -> int:
	if crit or v >= TIER_HOT:
		return 96
	if v >= TIER_WARM:
		return 72
	return 48


## Floating damage number. Color/size encode the damage tier (L1 -> L3).
static func number(pos: Vector3, amount: float, crit: bool) -> void:
	var root := scene_root()
	if root == null:
		return
	var l := Label3D.new()
	l.text = format_number(amount)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = tier_size(amount, crit)
	l.outline_size = 12
	l.pixel_size = 0.008
	l.modulate = tier_color(amount, crit)
	l.outline_modulate = Color(0.05, 0.02, 0.0, 0.9)
	root.add_child(l)
	l.global_position = pos + Vector3(randf_range(-0.35, 0.35), 0.0, randf_range(-0.35, 0.35))
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "global_position", l.global_position + Vector3(0, 1.7, 0), 0.55) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.18)
	tw.chain().tween_callback(l.queue_free)


## Quick spark burst used for every hit (L1).
static func spark(pos: Vector3) -> void:
	var root := scene_root()
	if root == null:
		return
	var tex := texture("fx_spark.png")
	if tex == null:
		_spark_fallback(root, pos)
		return
	var s := _sprite(tex, 1.0)
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	root.add_child(s)
	s.global_position = pos
	s.scale = Vector3.ONE * 0.38
	var tw := s.create_tween()
	tw.set_parallel(true)
	tw.tween_property(s, "scale", Vector3.ONE * 1.15, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(s, "modulate:a", 0.0, 0.15)
	tw.chain().tween_callback(s.queue_free)


static func _spark_fallback(root: Node, pos: Vector3) -> void:
	var m := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.22
	sphere.height = 0.44
	m.mesh = sphere
	m.material_override = _additive(null)
	m.material_override.albedo_color = Color(1.0, 0.55, 0.15)
	root.add_child(m)
	m.global_position = pos
	var tw := m.create_tween()
	tw.set_parallel(true)
	tw.tween_property(m, "scale", Vector3.ONE * 2.2, 0.18)
	tw.tween_property(m.material_override, "albedo_color:a", 0.0, 0.18)
	tw.chain().tween_callback(m.queue_free)


## Expanding shockwave ring, the L3 "screen clear" visual. Two rings: the inner
## one snaps out fast, the outer one trails behind, which reads as an impact
## rather than a single expanding circle.
static func ring(pos: Vector3, radius: float = 12.0, duration: float = 0.45) -> void:
	var root := scene_root()
	if root == null:
		return
	var tex := texture("fx_ring.png")
	if tex == null:
		_ring_fallback(root, pos, radius, duration)
		return
	for i in 2:
		var s := _sprite(tex, radius * 1.55)
		s.rotation_degrees.x = -90.0
		s.modulate = Color(1.0, 1.0, 1.0, 0.45 if i == 0 else 0.28)
		root.add_child(s)
		s.global_position = pos + Vector3(0.0, 0.10 + 0.03 * float(i), 0.0)
		s.scale = Vector3.ONE * 0.05
		var d := duration if i == 0 else duration * 1.35
		var grown := 1.0 if i == 0 else 0.78
		var tw := s.create_tween()
		tw.set_parallel(true)
		tw.tween_property(s, "scale", Vector3.ONE * grown, d) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(s, "modulate:a", 0.0, d * 0.7).set_delay(d * 0.3)
		tw.chain().tween_callback(s.queue_free)


static func _ring_fallback(root: Node, pos: Vector3, radius: float, duration: float) -> void:
	var m := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.82
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 8
	m.mesh = torus
	var mat := _additive(null)
	mat.albedo_color = Color(1.0, 0.5, 0.12)
	m.material_override = mat
	root.add_child(m)
	m.global_position = pos + Vector3(0, 0.08, 0)
	m.scale = Vector3(0.2, 1.0, 0.2)
	var tw := m.create_tween()
	tw.set_parallel(true)
	tw.tween_property(m, "scale", Vector3(radius, 1.0, radius), duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, duration)
	tw.chain().tween_callback(m.queue_free)


## Short-lived beam used to visualize overflow damage jumping to a new target.
## Laid flat so it reads as an energy streak on the arena floor.
static func link(from: Vector3, to: Vector3) -> void:
	var root := scene_root()
	if root == null:
		return
	var dist := from.distance_to(to)
	if dist <= 0.01:
		return
	var tex := texture("fx_beam.png")
	if tex == null:
		_link_fallback(root, from, to, dist)
		return
	var s := _sprite(tex, 1.0)
	var dir := (to - from) / dist
	var up := Vector3.UP
	if absf(dir.dot(up)) > 0.97:
		up = Vector3.FORWARD
	var side := up.cross(dir).normalized()
	var normal := dir.cross(side).normalized()
	s.basis = Basis(dir, side, normal)
	s.scale = Vector3(dist, 1.6, 1.0)
	root.add_child(s)
	s.global_position = (from + to) * 0.5
	var tw := s.create_tween()
	tw.tween_property(s, "modulate:a", 0.0, 0.18)
	tw.tween_callback(s.queue_free)


static func _link_fallback(root: Node, from: Vector3, to: Vector3, dist: float) -> void:
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.08, 0.08, dist)
	m.mesh = box
	var mat := _additive(null)
	mat.albedo_color = Color(1.0, 0.7, 0.3)
	m.material_override = mat
	root.add_child(m)
	m.global_position = (from + to) * 0.5
	m.look_at(to, Vector3.UP)
	var tw := m.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.16)
	tw.tween_callback(m.queue_free)


## Enemy death burst: a 4x4 flipbook of shattering shards.
static func shards(pos: Vector3, big := false) -> void:
	var root := scene_root()
	if root == null:
		return
	var tex := texture("fx_shard_4x4.png")
	if tex == null:
		return
	var cell := float(tex.get_width()) / 4.0
	var s := Sprite3D.new()
	s.texture = tex
	s.hframes = 4
	s.vframes = 4
	s.frame = 0
	s.pixel_size = (3.2 if big else 2.0) / cell
	s.shaded = false
	s.material_override = _additive(tex)
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.render_priority = 2
	root.add_child(s)
	s.global_position = pos
	var tw := s.create_tween()
	tw.set_parallel(true)
	tw.tween_method(func(v: float) -> void:
		if is_instance_valid(s):
			s.frame = clampi(int(v), 0, 15)
	, 0.0, 15.0, 0.36)
	tw.tween_property(s, "modulate:a", 0.0, 0.3).set_delay(0.08)
	tw.chain().tween_callback(s.queue_free)


## Scorch crack left on the floor where something died.
static func decal(pos: Vector3) -> void:
	var root := scene_root()
	if root == null:
		return
	var tex := texture("decal_crack.png")
	if tex == null:
		return
	var s := _sprite(tex, 2.8)
	s.rotation_degrees.x = -90.0
	s.modulate = Color(1.0, 1.0, 1.0, 0.85)
	root.add_child(s)
	s.global_position = pos + Vector3(0.0, 0.03, 0.0)
	s.rotation.y = randf() * TAU
	s.scale = Vector3.ONE * randf_range(0.75, 1.15)
	var tw := s.create_tween()
	tw.set_parallel(true)
	tw.tween_property(s, "modulate:a", 0.0, 2.4).set_delay(0.5)
	tw.tween_property(s, "scale", s.scale * 1.12, 2.9)
	tw.chain().tween_callback(s.queue_free)


## Afterimage left behind while dashing.
static func ghost(pos: Vector3) -> void:
	var root := scene_root()
	if root == null:
		return
	var tex := texture("fx_dash_ghost.png")
	if tex == null:
		return
	var s := _sprite(tex, 2.2)
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.modulate = Color(1.0, 1.0, 1.0, 0.55)
	root.add_child(s)
	s.global_position = pos
	s.scale = Vector3.ONE * 0.9
	var tw := s.create_tween()
	tw.set_parallel(true)
	tw.tween_property(s, "scale", Vector3.ONE * 1.15, 0.22)
	tw.tween_property(s, "modulate:a", 0.0, 0.22)
	tw.chain().tween_callback(s.queue_free)


## Full-screen grain flash, used to sell the heavy hits (L3/L4).
static func grain(strength: float) -> void:
	var root := scene_root()
	if root == null:
		return
	var tex := texture("post_grain.png")
	if tex == null:
		return
	if _grain_rect == null or not is_instance_valid(_grain_rect):
		var layer := CanvasLayer.new()
		layer.layer = 15
		root.add_child(layer)
		var rect := TextureRect.new()
		rect.texture = tex
		rect.stretch_mode = TextureRect.STRETCH_TILE
		rect.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		rect.material = mat
		rect.modulate = Color(1.0, 1.0, 1.0, 0.0)
		layer.add_child(rect)
		_grain_rect = rect
	var tw := _grain_rect.create_tween()
	tw.tween_property(_grain_rect, "modulate:a", strength, 0.04)
	tw.tween_property(_grain_rect, "modulate:a", 0.0, 0.26)
