class_name Progress
extends RefCounted

## Cross-run progression: shards (currency) and permanent upgrades.
## Saved as JSON next to the project so a prototype run survives a restart.

const SAVE_PATH := "res://save.json"

const META_UPGRADES := [
	{"id": "power", "name": "熔核基座", "desc": "起始伤害 +6%", "base_cost": 30},
	{"id": "energy", "name": "能量回路", "desc": "能量上限 +8", "base_cost": 25},
	{"id": "crit", "name": "校准仪", "desc": "暴击率 +3%", "base_cost": 40},
]

var shards := 0
var levels := {}


func _init() -> void:
	for u in META_UPGRADES:
		levels[u["id"]] = 0
	load_save()


func load_save() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var data: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(data) != TYPE_DICTIONARY:
		push_warning("Progress: corrupt save ignored")
		return
	shards = maxi(0, int(data.get("shards", 0)))
	var stored: Variant = data.get("levels", {})
	if typeof(stored) != TYPE_DICTIONARY:
		return
	for k in levels.keys():
		levels[k] = clampi(int(stored.get(k, 0)), 0, 99)


## Write through a temp file and rename, so a crash mid-write cannot leave a
## half-written save that would silently reset the player's progress.
func save_now() -> void:
	var tmp_path := SAVE_PATH + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		push_warning("Progress: cannot write %s" % tmp_path)
		return
	f.store_string(JSON.stringify({"shards": shards, "levels": levels}, "\t"))
	f.close()
	var abs_tmp := ProjectSettings.globalize_path(tmp_path)
	var abs_dst := ProjectSettings.globalize_path(SAVE_PATH)
	var err := DirAccess.rename_absolute(abs_tmp, abs_dst)
	if err != OK:
		DirAccess.remove_absolute(abs_dst)
		err = DirAccess.rename_absolute(abs_tmp, abs_dst)
	if err != OK:
		push_warning("Progress: atomic rename failed (%d)" % err)


func level_of(id: String) -> int:
	return int(levels.get(id, 0))


func cost(id: String) -> int:
	for u in META_UPGRADES:
		if u["id"] == id:
			return int(u["base_cost"]) * (1 + level_of(id))
	return 0


func can_buy(id: String) -> bool:
	var c := cost(id)
	return c > 0 and shards >= c


func buy(id: String) -> bool:
	if not can_buy(id):
		return false
	shards -= cost(id)
	levels[id] = level_of(id) + 1
	save_now()
	return true


func damage_mult() -> float:
	return 1.0 + level_of("power") * 0.06


func energy_bonus() -> float:
	return level_of("energy") * 8.0


func crit_bonus() -> float:
	return level_of("crit") * 0.03
