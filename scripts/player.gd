class_name Player
extends CharacterBody3D

var world: Node3D
var speed := 6.0
var cooldown := 0.0
var power := 1.0
var body: MeshInstance3D
var weapon: Node3D

# dash: short burst of speed with invulnerability, the main "get out of a crowd" tool
const DASH_SPEED := 3.2
const DASH_TIME := 0.16
const DASH_CD := 1.2
var dash_cd := 0.0
var dash_left := 0.0
var dash_dir := Vector3.ZERO
var ghost_left := 0.0
var invuln := 0.0

func _ready() -> void:
	add_to_group("player")
	# Pauses (level-up cards, altar, death screen) must freeze the player too:
	# main.gd runs in PROCESS_MODE_ALWAYS, so inheritance alone would keep us moving.
	process_mode = Node.PROCESS_MODE_PAUSABLE
	# The player never gets physically blocked by enemies; only damage zones matter.
	collision_layer = 1
	collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.5
	shape.height = 1.9
	col.shape = shape
	add_child(col)

	# Placeholder body: no player art was generated, so a dark figure (torso +
	# head) with a molten core keeps the silhouette readable next to the models.
	body = MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.34
	cap.height = 1.2
	body.mesh = cap
	body.material_override = _mat(Color(0.16, 0.13, 0.12), Color(1.0, 0.35, 0.08), 0.12)
	body.position = Vector3(0.0, 0.12, 0.0)
	add_child(body)

	var head := MeshInstance3D.new()
	var skull := SphereMesh.new()
	skull.radius = 0.24
	skull.height = 0.44
	head.mesh = skull
	head.material_override = _mat(Color(0.12, 0.1, 0.09), Color(1.0, 0.3, 0.06), 0.1)
	head.position = Vector3(0.0, 0.92, 0.0)
	add_child(head)

	# Molten core: the one strongly emissive part, so the silhouette still reads.
	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.17
	sphere.height = 0.34
	core.mesh = sphere
	core.material_override = _mat(Color(0.2, 0.06, 0.02), Color(1.0, 0.42, 0.1), 3.2)
	core.position = Vector3(0.0, 0.34, -0.3)
	add_child(core)

	# Ground marker: keeps the player readable against the dark floor.
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.82
	torus.outer_radius = 1.0
	ring.mesh = torus
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(1.0, 0.55, 0.15)
	rm.emission_enabled = true
	rm.emission = Color(1.0, 0.5, 0.12)
	rm.emission_energy_multiplier = 4.0
	ring.material_override = rm
	ring.position = Vector3(0.0, -0.93, 0.0)
	ring.scale = Vector3(1.15, 1.0, 1.15)
	add_child(ring)

	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.5, 0.18)
	glow.light_energy = 1.0
	glow.omni_range = 7.0
	glow.position = Vector3(0.0, 0.4, 0.0)
	add_child(glow)

	# Weapon pivot: the blade points along -Z (the direction the player faces).
	weapon = Node3D.new()
	weapon.position = Vector3(0.55, 0.25, -0.1)
	weapon.rotation.x = deg_to_rad(-18.0)
	weapon.rotation.z = deg_to_rad(-12.0)
	add_child(weapon)

	var blade: Node3D = Models.build("blade")
	if blade != null:
		Models.warm_up(blade, Color(1.15, 1.05, 0.98))
		# The asset's long axis is +X; swing it forward so it reads as a blade.
		blade.rotation.y = PI * 0.5
		weapon.add_child(blade)
	else:
		var box_mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.14, 1.3, 0.14)
		box_mesh.mesh = box
		box_mesh.material_override = _mat(Color(0.07, 0.07, 0.08), Color(1.0, 0.5, 0.1), 7.0)
		box_mesh.rotation.x = deg_to_rad(90.0)
		weapon.add_child(box_mesh)


func _mat(albedo: Color, emission: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.metallic = 0.7
	m.roughness = 0.45
	m.emission_enabled = true
	m.emission = emission
	m.emission_energy_multiplier = energy
	return m


func _physics_process(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)
	dash_cd = maxf(0.0, dash_cd - delta)
	invuln = maxf(0.0, invuln - delta)

	var dir := Vector3(
		Input.get_axis("ui_left", "ui_right"),
		0.0,
		Input.get_axis("ui_up", "ui_down")
	)
	if Input.is_key_pressed(KEY_A):
		dir.x = -1.0
	if Input.is_key_pressed(KEY_D):
		dir.x = 1.0
	if Input.is_key_pressed(KEY_W):
		dir.z = -1.0
	if Input.is_key_pressed(KEY_S):
		dir.z = 1.0
	dir = dir.normalized()

	if dash_left > 0.0:
		dash_left -= delta
		velocity.x = dash_dir.x * speed * DASH_SPEED
		velocity.z = dash_dir.z * speed * DASH_SPEED
		velocity.y = 0.0
		move_and_slide()
		ghost_left -= delta
		if ghost_left <= 0.0:
			ghost_left = 0.045
			FX.ghost(global_position + Vector3(0.0, 0.9, 0.0))
		return

	if Input.is_key_pressed(KEY_SHIFT) and dash_cd <= 0.0 and dir.length() > 0.01:
		_start_dash(dir)

	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	velocity.y = 0.0
	move_and_slide()

	if dir.length() > 0.01:
		rotation.y = atan2(-dir.x, -dir.z)

	if (Input.is_key_pressed(KEY_SPACE) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)) and cooldown <= 0.0:
		attack()


func _start_dash(dir: Vector3) -> void:
	var mult := 1.0
	if world != null and "dash_cd_mult" in world:
		mult = float(world.dash_cd_mult)
	dash_cd = DASH_CD * mult
	dash_left = DASH_TIME
	dash_dir = dir
	# invulnerable for the burst plus a short grace window after it
	invuln = DASH_TIME + 0.12
	rotation.y = atan2(-dir.x, -dir.z)
	FX.ring(global_position + Vector3(0.0, -0.85, 0.0), 2.6, 0.22)
	if world != null and "dash_energy" in world and float(world.dash_energy) > 0.0:
		world.energy = minf(world.max_energy, float(world.energy) + float(world.dash_energy))


func attack() -> void:
	if world == null:
		return
	cooldown = world.attack_cd
	var tw := create_tween()
	tw.tween_property(weapon, "rotation:x", deg_to_rad(-70.0), 0.06)
	tw.tween_property(weapon, "rotation:x", 0.0, 0.10)
	world.hit_scan(global_position, world.attack_range)
