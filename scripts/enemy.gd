class_name Enemy
extends CharacterBody3D

## Chases the player and dies in a couple of hits. Uses the generated GLB art
## when it is available and falls back to a glowing box otherwise.

var world: Node3D
var hp := 40.0
var max_hp := 40.0
var speed := 2.6
var alive := true
var visual: Node3D
var overlay: StandardMaterial3D
var flash := 0.0
var bob := 0.0
var attack_left := 0.0
var knock := Vector3.ZERO
var art_is_model := false

# elites: tankier, hit harder, worth more XP
var elite := false
var xp_value := 1
var contact_damage := 4.0
var visual_scale := 1.0
var col: CollisionShape3D


func _ready() -> void:
	add_to_group("enemy")
	# Freeze with the rest of the world while menus pause the tree.
	process_mode = Node.PROCESS_MODE_PAUSABLE
	# Enemies bump into each other, never into the player.
	collision_layer = 2
	collision_mask = 2

	var shape_node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.9, 0.9, 0.9)
	shape_node.shape = shape
	col = shape_node
	add_child(shape_node)

	visual = Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	_build_art()
	bob = randf() * TAU


## (Re)builds the visible body for the current elite state.
func _build_art() -> void:
	for child in visual.get_children():
		child.queue_free()
	# One overlay per enemy so simultaneous hit flashes stay independent.
	overlay = StandardMaterial3D.new()
	overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	overlay.albedo_color = Color(1.0, 0.93, 0.82, 0.0)

	var art: Node3D = Models.build("elite" if elite else "grunt")
	art_is_model = art != null
	if art == null:
		art = _placeholder_box(elite)
		visual_scale = 1.7 if elite else 1.0
	else:
		visual_scale = 1.0
		Models.warm_up(art)
		# Models are built standing on y = 0; the enemy body sits half a metre up.
		art.position.y = -0.5
	visual.add_child(art)
	visual.scale = Vector3.ONE * visual_scale
	for mi in Models.mesh_instances(art):
		if _overlay_supported():
			mi.material_overlay = overlay

	# A small warm light keeps the molten parts of the model readable at this zoom.
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.45, 0.15)
	lamp.light_energy = 0.9 if elite else 0.5
	lamp.omni_range = 4.5 if elite else 3.2
	lamp.position = Vector3(0.0, 1.1 if elite else 0.55, 0.0)
	visual.add_child(lamp)


## The dummy renderer used by --headless has no material storage, so overlays
## there only produce engine warnings. Nothing is rendered in headless anyway.
func _overlay_supported() -> bool:
	return DisplayServer.get_name() != "headless"


func _placeholder_box(is_elite: bool) -> MeshInstance3D:
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.85, 0.85, 0.85)
	box.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.42, 0.08, 0.04) if is_elite else Color(0.22, 0.07, 0.05)
	mat.metallic = 0.3
	mat.roughness = 0.8
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.3, 0.06)
	mat.emission_energy_multiplier = 0.75 if is_elite else 0.9
	box.material_override = mat
	return box


func _physics_process(delta: float) -> void:
	if not alive:
		return

	flash = maxf(0.0, flash - delta * 6.0)
	overlay.albedo_color.a = minf(1.0, flash) * 0.45
	knock = knock.move_toward(Vector3.ZERO, 26.0 * delta)

	var target: Node3D = null
	if world != null and "player" in world:
		target = world.player
	if target != null:
		var to_target := target.global_position - global_position
		to_target.y = 0.0
		if to_target.length() > 0.9:
			velocity = to_target.normalized() * speed + knock
			move_and_slide()
			rotation.y = atan2(-velocity.x, -velocity.z)
		else:
			velocity = knock
			move_and_slide()
			attack_left -= delta
			if attack_left <= 0.0:
				attack_left = 1.2
				if world != null and world.has_method("damage_player"):
					world.damage_player(contact_damage, global_position)

	bob += delta * 8.0
	visual.position.y = sin(bob) * 0.05


## Shove the enemy away from the hit. Crits push harder, which makes the
## difference between "tapped" and "smashed" readable without numbers.
func push(dir: Vector3, strength: float) -> void:
	if not alive:
		return
	var d := Vector3(dir.x, 0.0, dir.z)
	if d.length() < 0.001:
		return
	knock += d.normalized() * strength


## Promote this instance to an elite: bigger, brighter, tankier, worth 5 XP.
func make_elite() -> void:
	elite = true
	xp_value = 5
	contact_damage = 9.0
	speed = 2.0
	_build_art()
	if col != null and col.shape is BoxShape3D:
		(col.shape as BoxShape3D).size = Vector3(1.5, 1.5, 2.2) if art_is_model else Vector3(1.5, 1.5, 1.5)
	# Ground ring marks elites even when the screen is full of orange.
	var marker := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.86
	torus.outer_radius = 1.0
	torus.rings = 40
	torus.ring_segments = 6
	marker.mesh = torus
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.albedo_color = Color(1.0, 0.35, 0.1, 0.55)
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mm.cull_mode = BaseMaterial3D.CULL_DISABLED
	marker.material_override = mm
	marker.position = Vector3(0.0, -0.42, 0.0)
	marker.scale = Vector3(1.5, 1.0, 1.5)
	add_child(marker)


## Screenshot helper: drop the hit flash so staged frames show the raw art.
func clear_flash() -> void:
	flash = 0.0
	overlay.albedo_color.a = 0.0


func take_hit(amount: float, crit: bool) -> void:
	if not alive:
		return
	hp -= amount
	flash = 1.0
	var scale_kick := 1.15 if crit else 1.06
	var tw := create_tween()
	tw.tween_property(visual, "scale", Vector3.ONE * visual_scale * scale_kick, 0.05)
	tw.tween_property(visual, "scale", Vector3.ONE * visual_scale, 0.12)
	if hp <= 0.0:
		alive = false
		velocity = Vector3.ZERO
		if world != null and world.has_method("on_enemy_died"):
			world.on_enemy_died(self)
		var tw2 := create_tween()
		tw2.set_parallel(true)
		tw2.tween_property(visual, "scale", Vector3(0.05, 2.2, 0.05), 0.22)
		tw2.tween_property(overlay, "albedo_color:a", 1.0, 0.22)
		tw2.chain().tween_callback(queue_free)
