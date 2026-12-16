class_name ChoiceUI
extends CanvasLayer

## Level-up screen: three cards, pick with 1/2/3 or the mouse.

signal picked(index: int)

const RARITY_COLORS := [
	Color(0.86, 0.86, 0.86),
	Color(1.0, 0.82, 0.36),
	Color(1.0, 0.46, 0.2),
]
const RARITY_NAMES := ["普通", "稀有", "传说"]

var cards: Array = []


func setup(card_list: Array, bg_path := "") -> void:
	cards = card_list
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20

	_add_background(bg_path)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.01, 0.01, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 20)
	center.add_child(column)

	var title := Label.new()
	title.text = "升级！三选一   （按 1 / 2 / 3 或点击卡牌）"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.6))
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	title.add_theme_constant_override("outline_size", 6)
	column.add_child(title)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	column.add_child(row)

	for i in cards.size():
		row.add_child(_make_card(i, cards[i]))


func _make_card(index: int, card: Dictionary) -> Control:
	var rarity := int(card["rarity"])
	var color: Color = RARITY_COLORS[clampi(rarity, 0, 2)]

	var holder := Control.new()
	holder.custom_minimum_size = Vector2(330.0, 210.0)

	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.1, 0.06, 0.05, 0.96)
	normal.border_color = color.darkened(0.45)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(8)
	normal.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", normal)
	holder.add_child(panel)

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.22, 0.11, 0.06, 0.98)
	hover.border_color = color
	hover.set_border_width_all(3)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(vb)

	var badge := Label.new()
	badge.text = "[ %d ]" % (index + 1)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", 16)
	badge.add_theme_color_override("font_color", Color(0.7, 0.66, 0.6))
	vb.add_child(badge)

	var name_label := Label.new()
	name_label.text = card["name"]
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", 28)
	name_label.add_theme_color_override("font_color", color)
	name_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	name_label.add_theme_constant_override("outline_size", 5)
	vb.add_child(name_label)

	var desc := Label.new()
	desc.text = card["desc"]
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(280.0, 0.0)
	desc.add_theme_font_size_override("font_size", 18)
	desc.add_theme_color_override("font_color", Color(0.93, 0.9, 0.86))
	vb.add_child(desc)

	var tag := Label.new()
	tag.text = RARITY_NAMES[clampi(rarity, 0, 2)]
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.add_theme_font_size_override("font_size", 14)
	tag.add_theme_color_override("font_color", color.darkened(0.15))
	vb.add_child(tag)

	var hit := Button.new()
	hit.flat = true
	hit.focus_mode = Control.FOCUS_NONE
	hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hit.mouse_entered.connect(func() -> void: panel.add_theme_stylebox_override("panel", hover))
	hit.mouse_exited.connect(func() -> void: panel.add_theme_stylebox_override("panel", normal))
	hit.pressed.connect(func() -> void: _pick(index))
	holder.add_child(hit)
	return holder


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match (event as InputEventKey).keycode:
		KEY_1, KEY_KP_1:
			_pick(0)
		KEY_2, KEY_KP_2:
			_pick(1)
		KEY_3, KEY_KP_3:
			_pick(2)
		_:
			return
	get_viewport().set_input_as_handled()


func _pick(index: int) -> void:
	if index < 0 or index >= cards.size():
		return
	picked.emit(index)
	queue_free()


## Concept art behind the cards; silently skipped when the file is missing.
func _add_background(path: String) -> void:
	if path == "" or not ResourceLoader.exists(path):
		return
	var tex: Texture2D = load(path)
	if tex == null:
		return
	var bg := TextureRect.new()
	bg.texture = tex
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.modulate = Color(1.0, 0.96, 0.92, 0.6)
	add_child(bg)
	# Scrim: the concept art is busy, text has to win. Also hides the 3D HUD below.
	var scrim := ColorRect.new()
	scrim.color = Color(0.03, 0.02, 0.02, 0.55)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)
