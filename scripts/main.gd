extends Node3D

## Core Echo - minimal combat prototype.
## Goal of this scene: validate the "juice" loop (numbers -> hitstop -> overflow chain
## -> screen clear) with zero external art assets.

const SPAWN_INTERVAL := 3.0
const MAX_ENEMIES := 48
const HIT_RADIUS := 3.6
const OVERFLOW_RADIUS := 8.0
const OVERFLOW_COST := 10.0
const OVERFLOW_TARGETS := 9
const COMBO_WINDOW := 1.6
const CLEAN_COMBO := 15
const BASE_DAMAGE := 24.0
const BASE_HP := 100.0
const BASE_ENERGY := 60.0

# Concept art used as modal backdrops (skipped automatically when absent).
const ART_CARDS := "res://assets/art/bg_corridor.png"
const ART_ALTAR := "res://assets/art/bg_market.png"
const ART_DEATH := "res://assets/art/bg_overload.png"

var player: Player
var camera: Camera3D
var cam_offset := Vector3(0.0, 12.5, 9.0)
var enemies: Array[Enemy] = []

var progress := Progress.new()
var rng := RandomNumberGenerator.new()

# run state
var level := 1
var xp := 0
var xp_next := 6
var pending_cards := 0
var choosing := false
var running := true
var owned: Array[String] = []

# stats (in-run cards + meta upgrades are layered on top of the base values)
var damage_mult := 1.0
var crit_chance := 0.25
var crit_cards := 0.0
var crit_mult := 3.0
var attack_cd := 0.26
var attack_range := 3.6
var overflow_hops := 3
var overflow_ratio := 0.5
var clean_mult := 1.0
var clean_cd_max := 8.0
var dash_cd_mult := 1.0
var dash_energy := 0.0
var energy_regen := 10.0
var kill_energy := 4.0
var execute_threshold := 0.0
var max_hp := BASE_HP
var hp := BASE_HP

var kills := 0
var combo := 0
var best_combo := 0
var combo_left := 0.0
var best_damage := 0.0
var energy := 60.0
var max_energy := 60.0
var clean_cd := 0.0
var spawn_left := 0.0
var spawn_ticks := 0
var trauma := 0.0
var damage_cd := 0.0
var hud: Label
var build_hud: Label
var notice: Label
var notice_tween: Tween
var range_ring: MeshInstance3D
var hp_fill: ColorRect
var xp_fill: ColorRect
var flash: ColorRect
var shot_mode := false
var headless_test := false
var auto_pick := false

# diagnostics used by the headless self test
var overflow_hits := 0
var sweeps := 0
var hitstop_cd := 0.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	shot_mode = args.has("--shot") or args.has("--cards") or args.has("--meta") or args.has("--death") or args.has("--gallery") or args.has("--fx")
	headless_test = args.has("--selftest")
	auto_pick = headless_test or args.has("--shot")
	rng.randomize()
	if args.has("--testmeta"):
		_run_meta_test()
		return
	# Menus must keep running while the tree is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_meta(true)
	_setup_environment()
	_setup_ground()

	player = Player.new()
	player.world = self
	add_child(player)
	player.position = Vector3(0.0, 1.0, 0.0)
	_setup_range_ring()

	_setup_camera()
	_setup_hud()
	_spawn_wave(10)

	if shot_mode:
		_run_shot()
	elif headless_test:
		_run_selftest()


func _apply_meta(fill := false) -> void:
	# Meta upgrades are re-applied when the altar is used mid-run, so this must
	# never touch hp / max_hp (that would silently undo "熔核外壳" and free-heal).
	crit_chance = minf(0.9, 0.25 + progress.crit_bonus() + crit_cards)
	max_energy = BASE_ENERGY + progress.energy_bonus()
	if fill:
		max_hp = BASE_HP
		hp = max_hp
		energy = max_energy
	else:
		energy = minf(energy, max_energy)


# ---------------------------------------------------------------- world setup

func _setup_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.035, 0.02, 0.015)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.14, 0.07)
	env.ambient_light_energy = 0.55
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.026, 0.018)
	env.fog_density = 0.0035
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.08
	# Only genuinely hot things (FX, molten cores) may bloom; the PBR art must not.
	env.glow_hdr_threshold = 1.15
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	add_child(we)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-48.0, 38.0, 0.0)
	light.light_color = Color(1.0, 0.72, 0.45)
	light.light_energy = 1.7
	light.shadow_enabled = true
	add_child(light)


func _setup_ground() -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(300.0, 300.0)
	ground.mesh = plane
	# Procedural grid: gives the arena scale and makes movement readable.
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_back;

uniform vec4 base_color : source_color = vec4(0.022, 0.017, 0.015, 1.0);
uniform vec4 line_color : source_color = vec4(0.18, 0.085, 0.05, 1.0);
uniform float cell = 4.0;

void fragment() {
	vec2 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xz;
	vec2 uv = wp / cell;
	vec2 d = abs(fract(uv - 0.5) - 0.5) / max(fwidth(uv), vec2(1e-5));
	float line = 1.0 - clamp(min(d.x, d.y), 0.0, 1.0);
	float dist = length(wp - CAMERA_POSITION_WORLD.xz);
	float fade = clamp(1.0 - dist / 45.0, 0.0, 1.0);
	ALBEDO = mix(base_color.rgb, line_color.rgb, line * fade);
	EMISSION = mix(base_color.rgb, line_color.rgb * 2.0, line * fade);
}
"""
	var smat := ShaderMaterial.new()
	smat.shader = sh
	ground.material_override = smat
	add_child(ground)

	# A few pillars so the top-down camera has depth cues.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 18:
		var pillar := MeshInstance3D.new()
		var box := BoxMesh.new()
		var h := rng.randf_range(0.8, 4.5)
		box.size = Vector3(rng.randf_range(0.6, 1.6), h, rng.randf_range(0.6, 1.6))
		pillar.mesh = box
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Color(0.09, 0.075, 0.07)
		pmat.roughness = 0.9
		pillar.material_override = pmat
		add_child(pillar)
		var a := rng.randf() * TAU
		var r := rng.randf_range(7.0, 30.0)
		pillar.position = Vector3(cos(a) * r, h * 0.5, sin(a) * r)
		pillar.rotation.y = rng.randf() * TAU


func _setup_camera() -> void:
	camera = Camera3D.new()
	camera.fov = 60.0
	camera.position = player.position + cam_offset
	camera.rotation_degrees = Vector3(-54.2, 0.0, 0.0)
	add_child(camera)
	camera.make_current()


## Thin ring under the player showing the live sweep radius, so a "广域棱镜"
## pickup is visible on screen instead of only in the stats.
func _setup_range_ring() -> void:
	range_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.985
	torus.outer_radius = 1.0
	torus.rings = 64
	torus.ring_segments = 6
	range_ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.55, 0.2, 0.22)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	range_ring.material_override = mat
	range_ring.position = Vector3(0.0, -0.9, 0.0)
	player.add_child(range_ring)
	range_ring.scale = Vector3(attack_range, 1.0, attack_range)


func _setup_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	hud = Label.new()
	hud.position = Vector2(24.0, 14.0)
	hud.add_theme_font_size_override("font_size", 19)
	hud.add_theme_color_override("font_color", Color(1.0, 0.78, 0.45))
	hud.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	hud.add_theme_constant_override("outline_size", 6)
	layer.add_child(hud)

	build_hud = Label.new()
	build_hud.position = Vector2(24.0, 118.0)
	build_hud.add_theme_font_size_override("font_size", 16)
	build_hud.add_theme_color_override("font_color", Color(0.95, 0.72, 0.4))
	build_hud.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	build_hud.add_theme_constant_override("outline_size", 5)
	layer.add_child(build_hud)

	hp_fill = _make_bar(layer, Vector2(24.0, 92.0), Vector2(260.0, 14.0), Color(0.95, 0.28, 0.12))
	xp_fill = _make_bar(layer, Vector2(430.0, 692.0), Vector2(420.0, 8.0), Color(1.0, 0.72, 0.3))

	var hint := Label.new()
	hint.text = "WASD 移动 · Shift 冲刺（带无敌帧） · 空格 / 左键 攻击 · TAB 熔核祭坛（永久升级）"
	hint.add_theme_font_size_override("font_size", 15)
	hint.add_theme_color_override("font_color", Color(0.7, 0.65, 0.6))
	hint.position = Vector2(24.0, 660.0)
	layer.add_child(hint)

	flash = ColorRect.new()
	flash.color = Color(0.9, 0.1, 0.05, 0.0)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(flash)

	notice = Label.new()
	notice.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	notice.offset_top = 92.0
	notice.offset_bottom = 132.0
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.add_theme_font_size_override("font_size", 26)
	notice.add_theme_color_override("font_color", Color(1.0, 0.86, 0.5))
	notice.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	notice.add_theme_constant_override("outline_size", 7)
	notice.modulate.a = 0.0
	layer.add_child(notice)


## Big centered callout ("elite incoming"), fades out on its own.
func _notice(text: String) -> void:
	if notice == null:
		return
	notice.text = text
	notice.modulate.a = 1.0
	if notice_tween != null and notice_tween.is_valid():
		notice_tween.kill()
	notice_tween = create_tween()
	notice_tween.tween_interval(1.1)
	notice_tween.tween_property(notice, "modulate:a", 0.0, 0.5)


func _make_bar(layer: CanvasLayer, pos: Vector2, size: Vector2, color: Color) -> ColorRect:
	var bg := ColorRect.new()
	bg.position = pos
	bg.size = size
	bg.color = Color(0.0, 0.0, 0.0, 0.55)
	layer.add_child(bg)
	var fill := ColorRect.new()
	fill.position = Vector2.ZERO
	fill.size = size
	fill.color = color
	bg.add_child(fill)
	return fill


# ------------------------------------------------------------------- combat

func hit_scan(origin: Vector3, radius: float) -> void:
	var targets: Array[Enemy] = []
	for e in enemies:
		if e.alive and e.global_position.distance_to(origin) <= radius:
			targets.append(e)
	for e in targets:
		var crit := randf() < crit_chance
		var dmg := BASE_DAMAGE * player.power * damage_mult * progress.damage_mult()
		if crit:
			dmg *= crit_mult
		if execute_threshold > 0.0 and e.hp <= e.max_hp * execute_threshold:
			dmg *= 1.6
		e.push(e.global_position - origin, 6.5 if crit else 3.5)
		deal_damage(e, dmg, crit, 0)


func deal_damage(e: Enemy, dmg: float, crit: bool, hop: int) -> void:
	if not e.alive:
		return
	var remaining := e.hp
	e.take_hit(dmg, crit)
	FX.number(e.global_position + Vector3(0.0, 1.0, 0.0), dmg, crit)
	FX.spark(e.global_position + Vector3(0.0, 0.6, 0.0))
	best_damage = maxf(best_damage, dmg)
	trauma = minf(1.0, trauma + (0.12 if crit else 0.05))
	if crit:
		_do_hitstop(0.03)
	if remaining <= dmg:
		_do_hitstop(0.045)
		_overflow(e.global_position, dmg - remaining, hop + 1)


## Break window: killing blow spills the excess damage into nearby enemies.
func _overflow(from: Vector3, amount: float, hop: int) -> void:
	if hop > overflow_hops:
		return

	var targets: Array[Enemy] = []
	for e in enemies:
		if e.alive and e.global_position.distance_to(from) <= OVERFLOW_RADIUS:
			targets.append(e)
	if targets.is_empty() or energy < OVERFLOW_COST:
		return
	energy -= OVERFLOW_COST

	targets.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		return a.global_position.distance_to(from) < b.global_position.distance_to(from)
	)

	overflow_hits += 1
	var jump := amount * overflow_ratio * pow(0.7, hop - 1)
	for e in targets.slice(0, OVERFLOW_TARGETS):
		FX.link(from + Vector3(0.0, 0.7, 0.0), e.global_position + Vector3(0.0, 0.7, 0.0))
		e.push(e.global_position - from, 4.0)
		deal_damage(e, jump, false, hop)


func on_enemy_died(e: Enemy) -> void:
	kills += 1
	combo += 1
	combo_left = COMBO_WINDOW
	best_combo = maxi(best_combo, combo)
	player.power = minf(6.0, 1.0 + kills * 0.05)
	energy = minf(max_energy, energy + kill_energy)
	trauma = minf(1.0, trauma + 0.18)
	FX.spark(e.global_position + Vector3(0.0, 0.4, 0.0))
	FX.shards(e.global_position + Vector3(0.0, 0.7, 0.0), e.elite)
	FX.decal(e.global_position)
	add_xp(e.xp_value)
	if e.elite:
		# Elites pay out immediately: they are the "mini boss" beat of a run.
		FX.ring(e.global_position, 6.5, 0.45)
		FX.grain(0.09)
		_do_hitstop(0.07, true)
		trauma = 1.0
		energy = max_energy
		hp = minf(max_hp, hp + 12.0)
		_notice("精英击杀 · 能量回满")
	if combo >= CLEAN_COMBO and clean_cd <= 0.0:
		_clean_sweep()


func _clean_sweep() -> void:
	clean_cd = clean_cd_max
	sweeps += 1
	FX.ring(player.global_position, 14.0, 0.5)
	FX.grain(0.16)
	_do_hitstop(0.09, true)
	trauma = 1.0
	var victims: Array[Enemy] = []
	for e in enemies:
		if e.alive and e.global_position.distance_to(player.global_position) <= 9.0:
			victims.append(e)
	for e in victims:
		deal_damage(e, 180.0 * player.power * clean_mult, true, 0)


func _do_hitstop(sec: float, force := false) -> void:
	if headless_test:
		return
	if hitstop_cd > 0.0 and not force:
		return
	hitstop_cd = 0.16
	Engine.time_scale = 0.05
	await get_tree().create_timer(sec, true, false, true).timeout
	Engine.time_scale = 1.0


# ----------------------------------------------------------------- spawning

func _spawn_wave(count: int) -> void:
	spawn_ticks += 1
	for i in count:
		if enemies.size() >= MAX_ENEMIES:
			return
		var a := randf() * TAU
		var r := randf_range(9.0, 14.0)
		var e := Enemy.new()
		e.world = self
		add_child(e)
		# Enemies get tankier as the run levels up, so the growth stays visible.
		e.max_hp = 40.0 * (1.0 + 0.15 * float(level - 1))
		e.hp = e.max_hp
		e.global_position = Vector3(cos(a) * r, 0.5, sin(a) * r)
		enemies.append(e)
	# Every fourth wave brings one elite: a visible spike in threat and XP.
	if spawn_ticks % 4 == 0:
		_spawn_elite()


func _spawn_elite() -> void:
	if enemies.size() >= MAX_ENEMIES:
		return
	var a := randf() * TAU
	var r := randf_range(13.0, 16.0)
	var e := Enemy.new()
	e.world = self
	add_child(e)
	e.make_elite()
	e.max_hp = 40.0 * (1.0 + 0.15 * float(level - 1)) * 3.2
	e.hp = e.max_hp
	e.global_position = Vector3(cos(a) * r, 0.5, sin(a) * r)
	enemies.append(e)
	_notice("精英 · 熔核守卫 出现")
	trauma = minf(1.0, trauma + 0.2)


# -------------------------------------------------------------------- frame

func _process(delta: float) -> void:
	if get_tree().paused:
		return
	clean_cd = maxf(0.0, clean_cd - delta)
	damage_cd = maxf(0.0, damage_cd - delta)
	hitstop_cd = maxf(0.0, hitstop_cd - delta)
	energy = minf(max_energy, energy + energy_regen * delta)

	if combo_left > 0.0:
		combo_left -= delta
		if combo_left <= 0.0:
			combo = 0

	spawn_left -= delta
	if spawn_left <= 0.0:
		spawn_left = SPAWN_INTERVAL
		_spawn_wave(8)

	_update_camera(delta)
	_update_hud()
	_cleanup_dead()


func _update_camera(delta: float) -> void:
	if camera == null or player == null:
		return
	trauma = maxf(0.0, trauma - delta * 1.6)
	var shake := trauma * trauma * 0.7
	var target := player.global_position + cam_offset
	camera.position = target + Vector3(
		randf_range(-shake, shake),
		randf_range(-shake, shake),
		randf_range(-shake, shake)
	)


func _update_hud() -> void:
	if hud == null:
		return
	hud.text = "Lv %d  经验 %d/%d   HP %d/%d   击杀 %d   连击 %d（最高 %d）   最大一击 %s   碎片 %d" % [
		level, xp, xp_next, roundi(maxf(hp, 0.0)), roundi(max_hp),
		kills, combo, best_combo, FX.format_number(best_damage), progress.shards
	]
	build_hud.text = _build_summary()
	if hp_fill != null:
		hp_fill.size = Vector2(260.0 * clampf(hp / max_hp, 0.0, 1.0), 14.0)
	if xp_fill != null:
		xp_fill.size = Vector2(420.0 * clampf(float(xp) / float(xp_next), 0.0, 1.0), 8.0)
	if range_ring != null:
		range_ring.scale = Vector3(attack_range, 1.0, attack_range)


func _build_summary() -> String:
	if owned.is_empty():
		return "构筑：（空）  能量 %d/%d" % [roundi(energy), roundi(max_energy)]
	var counts := {}
	for id in owned:
		counts[id] = int(counts.get(id, 0)) + 1
	var parts: Array[String] = []
	for id in counts.keys():
		var card := Upgrades.card_of(id)
		if card.is_empty():
			continue
		parts.append("%s x%d" % [card["name"], counts[id]])
	return "构筑：%s   能量 %d/%d" % [" · ".join(parts), roundi(energy), roundi(max_energy)]


func _cleanup_dead() -> void:
	var kept: Array[Enemy] = []
	for e in enemies:
		if is_instance_valid(e) and e.alive:
			kept.append(e)
	enemies = kept


func _find_elite() -> Enemy:
	for e in enemies:
		if is_instance_valid(e) and e.elite:
			return e
	return null


# ----------------------------------------------------------- growth systems

func add_xp(amount: int) -> void:
	if not running:
		return
	xp += amount
	while xp >= xp_next:
		xp -= xp_next
		level += 1
		xp_next = 6 + (level - 1) * 4
		pending_cards += 1
	if pending_cards > 0 and not choosing:
		_open_cards()


func _open_cards() -> void:
	if choosing or not running:
		return
	choosing = true
	var cards := Upgrades.draw(rng, 3, level % 5 == 0)
	if auto_pick:
		_on_card_picked(rng.randi_range(0, 2), cards)
		return
	var ui := ChoiceUI.new()
	add_child(ui)
	ui.setup(cards, ART_CARDS)
	ui.picked.connect(func(index: int) -> void: _on_card_picked(index, cards))
	get_tree().paused = true


func _close_cards() -> void:
	for c in get_children():
		if c is ChoiceUI:
			c.queue_free()
	choosing = false
	if get_tree().paused:
		get_tree().paused = false


func _on_card_picked(index: int, cards: Array) -> void:
	if index >= 0 and index < cards.size():
		_apply_card(cards[index]["id"])
	choosing = false
	pending_cards = maxi(0, pending_cards - 1)
	get_tree().paused = false
	if pending_cards > 0:
		call_deferred("_open_cards")


func _apply_card(id: String) -> void:
	owned.append(id)
	match id:
		"power":
			damage_mult *= 1.3
		"speed":
			attack_cd = maxf(0.08, attack_cd * 0.82)
		"range":
			attack_range += 0.7
		"armor":
			max_hp += 25.0
			hp = minf(max_hp, hp + 25.0)
		"crit":
			crit_cards += 0.08
			_apply_meta()
		"critdmg":
			crit_mult += 0.6
		"overflow":
			overflow_hops += 1
		"regen":
			energy_regen *= 1.3
			kill_energy += 2.0
		"execute":
			execute_threshold = 0.3
		"dash":
			dash_cd_mult = maxf(0.4, dash_cd_mult * 0.7)
			dash_energy += 8.0
		"chain":
			overflow_ratio = minf(0.95, overflow_ratio + 0.15)
		"sweep":
			clean_mult *= 1.5
			clean_cd_max = maxf(3.0, clean_cd_max - 2.0)


func damage_player(amount: float, from: Vector3) -> void:
	if not running or damage_cd > 0.0 or player.invuln > 0.0:
		return
	damage_cd = 0.3
	hp -= amount
	trauma = minf(1.0, trauma + 0.25)
	FX.number(player.global_position + Vector3(0.0, 1.6, 0.0), amount, false)
	if from != player.global_position:
		player.global_position += (player.global_position - from).normalized() * 0.25
	if flash != null:
		flash.color = Color(0.9, 0.1, 0.05, 0.28)
		var tw := create_tween()
		tw.tween_property(flash, "color:a", 0.0, 0.35)
	if hp <= 0.0:
		_on_death()


func _on_death() -> void:
	if not running:
		return
	running = false
	hp = 0.0
	var gained := kills * 2 + best_combo * 3 + int(best_damage / 250.0)
	progress.shards += gained
	if not shot_mode:
		progress.save_now()
	get_tree().paused = true

	var body := "击杀 %d   最高连击 %d   最大一击 %s   最终等级 %d\n获得熔核碎片 +%d（累计 %d）" % [
		kills, best_combo, FX.format_number(best_damage), level, gained, progress.shards
	]
	var ui := MenuUI.new()
	add_child(ui)
	ui.setup("熔核熄灭", body, [{"id": "restart", "label": "重新开始"}], "按 1 或点击按钮重开", false, ART_DEATH)
	ui.chosen.connect(func(id: String) -> void:
		if id == "restart":
			_restart()
	)


func _restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _open_meta() -> void:
	var lines: Array[String] = ["当前碎片：%d" % progress.shards, ""]
	var options: Array = []
	for u in Progress.META_UPGRADES:
		var cost := progress.cost(u["id"])
		lines.append("%s  Lv%d — %s（%d 碎片）" % [
			u["name"], progress.level_of(u["id"]), u["desc"], cost
		])
		options.append({
			"id": u["id"],
			"label": "%s（%d 碎片）" % [u["name"], cost],
			"enabled": progress.can_buy(u["id"]),
		})
	var ui := MenuUI.new()
	add_child(ui)
	ui.setup("熔核祭坛 · 永久升级", "\n".join(lines), options, "数字键购买 · ESC / TAB 关闭", true, ART_ALTAR)
	ui.chosen.connect(_on_meta_buy)
	ui.closed.connect(func() -> void: get_tree().paused = false)
	get_tree().paused = true


func _on_meta_buy(id: String) -> void:
	progress.buy(id)
	_apply_meta()
	get_tree().paused = false
	call_deferred("_open_meta")


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := (event as InputEventKey).keycode
	if key == KEY_TAB and running and not choosing and not get_tree().paused:
		_open_meta()
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------- screenshot mode

## Headless check for the meta save/load + purchase path.
func _run_meta_test() -> void:
	var save_path := ProjectSettings.globalize_path(Progress.SAVE_PATH)
	if FileAccess.file_exists(Progress.SAVE_PATH):
		DirAccess.remove_absolute(save_path)
	var p := Progress.new()
	p.shards = 100
	var bought := p.buy("energy")
	var state_ok := p.level_of("energy") == 1 and p.shards == 75
	var reloaded := Progress.new()
	var reload_ok := reloaded.level_of("energy") == 1 and reloaded.shards == 75
	var cost_ok := p.cost("energy") == 50
	p.shards = 0
	var broke_ok := not p.can_buy("energy")
	print("METATEST buy=%s state=%s reload=%s cost=%s broke=%s" % [bought, state_ok, reload_ok, cost_ok, broke_ok])
	var ok := bought and state_ok and reload_ok and cost_ok and broke_ok
	print("METATEST %s" % ("PASS" if ok else "FAIL"))
	if FileAccess.file_exists(Progress.SAVE_PATH):
		DirAccess.remove_absolute(save_path)
	get_tree().quit(0 if ok else 1)


## Headless logic check: verifies kills, overflow chain and the screen-clear trigger.
func _run_selftest() -> void:
	await get_tree().create_timer(0.6).timeout
	for e in enemies:
		if is_instance_valid(e):
			e.global_position = e.global_position.normalized() * 3.0
	_spawn_elite()
	var elite_probe := _find_elite()
	var elite_ok := elite_probe != null and elite_probe.xp_value == 5 \
		and elite_probe.max_hp > 100.0 and elite_probe.contact_damage > 4.0
	var elapsed := 0.0
	while elapsed < 8.0 and kills < 25:
		hit_scan(player.global_position, 14.0)
		await get_tree().create_timer(0.15).timeout
		elapsed += 0.15
	# Dash immunity must actually block contact damage.
	player._start_dash(Vector3.RIGHT)
	damage_cd = 0.0
	var hp_before := hp
	damage_player(30.0, player.global_position + Vector3(3.0, 0.0, 0.0))
	var dash_ok := player.invuln > 0.0 and is_equal_approx(hp, hp_before)
	# Card pool integrity: 12 cards, and a level-5 draw always contains a legendary.
	var deck := Upgrades.draw(rng, 3, true)
	var has_legend := false
	for c in deck:
		if int(c["rarity"]) == 2:
			has_legend = true
	var deck_ok := Upgrades.POOL.size() == 12 and has_legend
	# Pause freeze check: a PAUSABLE enemy must not move while the tree is paused
	# (main.gd itself runs in PROCESS_MODE_ALWAYS for the menus).
	var probe := Enemy.new()
	probe.world = self
	add_child(probe)
	probe.global_position = Vector3(20.0, 0.5, 0.0)
	enemies.append(probe)
	var probe_before := probe.global_position
	get_tree().paused = true
	await get_tree().create_timer(0.2, true, false, true).timeout
	get_tree().paused = false
	var pause_ok := probe_before.distance_to(probe.global_position) < 0.01
	print("SELFTEST kills=%d best_combo=%d best_damage=%s power=%.2f level=%d owned=%d overflow=%d sweeps=%d dash=%s elite=%s deck=%s pause=%s" % [
		kills, best_combo, FX.format_number(best_damage), player.power, level, owned.size(),
		overflow_hits, sweeps, dash_ok, elite_ok, deck_ok, pause_ok
	])
	var ok := kills > 0 and best_combo >= 2 and level > 1 and owned.size() > 0 \
		and overflow_hits > 0 and sweeps > 0 and dash_ok and elite_ok and deck_ok and pause_ok
	print("SELFTEST %s" % ("PASS" if ok else "FAIL"))
	Engine.time_scale = 1.0
	get_tree().quit(0 if ok else 1)

func _run_shot() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := "combat"
	if args.has("--cards"):
		mode = "cards"
	elif args.has("--meta"):
		mode = "meta"
	elif args.has("--death"):
		mode = "death"
	elif args.has("--gallery"):
		mode = "gallery"
	elif args.has("--fx"):
		mode = "fx"
	print("SHOT: begin mode=", mode)
	await get_tree().create_timer(0.4, true, false, true).timeout
	if mode == "fx":
		_stage_fx()
		await get_tree().create_timer(0.12, true, false, true).timeout
		await _capture_shot()
		Engine.time_scale = 1.0
		get_tree().quit()
		return
	if mode == "gallery":
		_stage_gallery()
		await get_tree().create_timer(0.4, true, false, true).timeout
		await _capture_shot()
		Engine.time_scale = 1.0
		get_tree().quit()
		return
	# Stage a readable frame: a small arc of enemies in front of the player.
	var idx := 0
	for e in enemies:
		if is_instance_valid(e):
			if idx < 6:
				var a := deg_to_rad(-55.0 + idx * 22.0)
				var r := randf_range(2.4, 3.6)
				e.global_position = Vector3(sin(a) * r, 0.5, -cos(a) * r)
			else:
				var far := randf() * TAU
				var fr := randf_range(12.0, 16.0)
				e.global_position = Vector3(cos(far) * fr, 0.5, sin(far) * fr)
			idx += 1
	await get_tree().create_timer(0.3, true, false, true).timeout
	player.power = 1.0
	# Keep one elite in frame so the screenshot also covers the new enemy tier.
	_spawn_elite()
	var elite_view := _find_elite()
	if elite_view != null:
		elite_view.global_position = Vector3(8.6, 0.5, -2.2)
	hit_scan(Vector3(0.0, 0.5, -2.0), 3.6)
	await get_tree().create_timer(0.09, true, false, true).timeout
	# Staged frames should show the art, not the white hit flash.
	for e in enemies:
		if is_instance_valid(e) and e.has_method("clear_flash"):
			e.clear_flash()

	if mode == "death":
		_close_cards()
		pending_cards = 0
		choosing = false
		kills = 21
		best_combo = 21
		best_damage = 1200.0
		level = 4
		hp = 0.0
		_update_hud()
		_on_death()
		await get_tree().create_timer(0.35, true, false, true).timeout
	elif mode == "cards":
		level = 4
		xp = 2
		xp_next = 18
		kills = 21
		best_combo = 21
		best_damage = 1200.0
		hp = 74.0
		owned = ["power", "crit"]
		pending_cards = 0
		choosing = false
		_update_hud()
		_open_cards()
		await get_tree().create_timer(0.35, true, false, true).timeout
	elif mode == "meta":
		_close_cards()
		kills = 0
		level = 4
		xp = 2
		xp_next = 18
		progress.shards = 128
		progress.levels["power"] = 2
		progress.levels["crit"] = 1
		hud.text = "Lv 4  经验 2/18   HP 74/100   击杀 21   连击 12（最高 21）   最大一击 1.2k   碎片 128"
		_open_meta()
		await get_tree().create_timer(0.35, true, false, true).timeout

	await _capture_shot()
	Engine.time_scale = 1.0
	get_tree().quit()


## Dev-only line-up of every imported model, so the art can be checked in one frame.
## Grunt and elite are spawned through the real Enemy path so orientation, scale,
## grounding and the material overlay are all exercised exactly as in game.
func _stage_gallery() -> void:
	for e in enemies:
		if is_instance_valid(e):
			e.queue_free()
	enemies.clear()
	player.visible = false
	player.global_position = Vector3(0.0, 0.5, 6.0)
	var grunt := Enemy.new()
	grunt.world = self
	add_child(grunt)
	grunt.speed = 0.0
	grunt.global_position = Vector3(-2.4, 0.0, 0.2)
	var elite := Enemy.new()
	elite.world = self
	add_child(elite)
	elite.make_elite()
	elite.speed = 0.0
	elite.global_position = Vector3(0.6, 0.0, -0.6)
	var blade: Node3D = Models.build("blade")
	if blade == null:
		print("GALLERY: missing blade")
	else:
		Models.warm_up(blade, Color(1.15, 1.05, 0.98))
		blade.position = Vector3(2.9, 1.3, 0.0)
		blade.rotation = Vector3(deg_to_rad(-24.0), PI * 0.5, deg_to_rad(14.0))
		add_child(blade)
	# A tighter camera makes the models judgeable at a glance.
	var cam := Camera3D.new()
	cam.fov = 45.0
	add_child(cam)
	cam.position = Vector3(0.4, 2.6, 5.2)
	cam.look_at(Vector3(0.2, 1.1, -0.4))
	cam.make_current()


## Dev-only frame showing every FX texture in one shot.
func _stage_fx() -> void:
	for e in enemies:
		if is_instance_valid(e):
			e.queue_free()
	enemies.clear()
	player.global_position = Vector3(0.0, 0.5, 2.2)
	FX.decal(Vector3(-2.6, 0.03, -0.4))
	FX.decal(Vector3(2.4, 0.03, -1.8))
	FX.shards(Vector3(-1.8, 0.9, -1.6), false)
	FX.shards(Vector3(2.0, 0.9, -0.6), true)
	FX.spark(Vector3(0.4, 1.3, -2.6))
	FX.link(Vector3(-1.8, 0.7, -1.6), Vector3(2.0, 0.7, -0.6))
	FX.ghost(Vector3(-1.2, 0.9, 1.4))
	FX.ring(Vector3(-3.6, 0.0, -3.0), 5.0, 0.5)
	FX.grain(0.10)
	FX.number(Vector3(-1.6, 1.4, -1.4), 24.0, false)
	FX.number(Vector3(0.9, 1.5, -1.9), 900.0, false)
	FX.number(Vector3(2.2, 1.6, -0.8), 12800.0, true)


func _capture_shot() -> void:
	await RenderingServer.frame_post_draw
	print("SHOT: drawing done")
	# Written into an ignored folder: screenshots must not be imported as textures.
	var dir := ProjectSettings.globalize_path("res://docs/screens")
	DirAccess.make_dir_recursive_absolute(dir)
	var img := get_viewport().get_texture().get_image()
	var path := dir.path_join("shot.png")
	var err := img.save_png(path)
	print("SHOT_SAVED ", path, " err=", err)
