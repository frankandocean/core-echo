class_name Upgrades
extends RefCounted

## In-run upgrade cards. Each level-up offers three of these; picking the same
## card again stacks its effect, which is how a run turns into a build.

const POOL := [
	{"id": "power", "name": "熔核加压", "desc": "所有伤害 +30%", "rarity": 0},
	{"id": "speed", "name": "迅捷棱镜", "desc": "攻击间隔 -18%", "rarity": 0},
	{"id": "range", "name": "广域棱镜", "desc": "横扫半径 +0.7 m", "rarity": 0},
	{"id": "armor", "name": "熔核外壳", "desc": "生命上限 +25 并回复 25", "rarity": 0},
	{"id": "crit", "name": "暴击校准", "desc": "暴击率 +8%", "rarity": 1},
	{"id": "critdmg", "name": "过载弹头", "desc": "暴击倍率 +0.6", "rarity": 1},
	{"id": "overflow", "name": "溢出共振", "desc": "溢出跳数 +1", "rarity": 1},
	{"id": "regen", "name": "能量虹吸", "desc": "回能 +30%，击杀回能 +2", "rarity": 2},
	{"id": "execute", "name": "处决协议", "desc": "对 30% 血以下敌人伤害 +60%", "rarity": 2},
	{"id": "dash", "name": "相位引擎", "desc": "冲刺冷却 -30%，冲刺回能 +8", "rarity": 1},
	{"id": "chain", "name": "链式共振", "desc": "溢出传导比例 +15%", "rarity": 1},
	{"id": "sweep", "name": "清场协议", "desc": "清屏伤害 +50%，冷却 -2 秒", "rarity": 2},
]


static func card_of(id: String) -> Dictionary:
	for c in POOL:
		if c["id"] == id:
			return c
	return {}


## Draw `count` distinct cards. Higher rarity is rarer.
## `force_legend` guarantees one legendary slot (used on every 5th level).
static func draw(rng: RandomNumberGenerator, count: int, force_legend := false) -> Array:
	var picked: Array = []
	var used := {}
	if force_legend:
		var legends: Array = []
		for c in POOL:
			if c["rarity"] == 2:
				legends.append(c)
		if not legends.is_empty():
			var first: Dictionary = legends[rng.randi_range(0, legends.size() - 1)]
			used[first["id"]] = true
			picked.append(first)
	var guard := 0
	while picked.size() < count and guard < 200:
		guard += 1
		var roll := rng.randf()
		var want := 0
		if roll > 0.82:
			want = 2
		elif roll > 0.55:
			want = 1
		var bucket: Array = []
		for c in POOL:
			if c["rarity"] == want and not used.has(c["id"]):
				bucket.append(c)
		if bucket.is_empty():
			for c in POOL:
				if not used.has(c["id"]):
					bucket.append(c)
		if bucket.is_empty():
			break
		var pick: Dictionary = bucket[rng.randi_range(0, bucket.size() - 1)]
		used[pick["id"]] = true
		picked.append(pick)
	return picked
