class_name MenuUI
extends CanvasLayer

## Generic modal panel: title, body text, numbered options (1..9 / click), footer hint.

signal chosen(id: String)
signal closed()

var options: Array = []
var _can_escape := true


func setup(title_text: String, body_text: String, opts: Array, footer: String = "", allow_escape := true, bg_path := "") -> void:
	options = opts
	_can_escape = allow_escape
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 25

	_add_background(bg_path)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.01, 0.01, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	center.add_child(column)

	var title := Label.new()
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(1.0, 0.84, 0.55))
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	title.add_theme_constant_override("outline_size", 7)
	column.add_child(title)

	var body := Label.new()
	body.text = body_text
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_theme_font_size_override("font_size", 19)
	body.add_theme_color_override("font_color", Color(0.92, 0.88, 0.82))
	column.add_child(body)

	for i in options.size():
		var opt: Dictionary = options[i]
		var b := Button.new()
		var enabled := bool(opt.get("enabled", true))
		b.custom_minimum_size = Vector2(520.0, 46.0)
		b.text = "%d · %s" % [i + 1, opt["label"]]
		b.disabled = not enabled
		b.add_theme_font_size_override("font_size", 19)
		b.add_theme_color_override("font_color", Color(1.0, 0.8, 0.42))
		b.add_theme_color_override("font_disabled_color", Color(0.5, 0.45, 0.42))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.12, 0.07, 0.05, 0.96)
		sb.border_color = Color(0.5, 0.26, 0.12)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(5)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("pressed", sb)
		b.add_theme_stylebox_override("disabled", sb)
		var id: String = opt["id"]
		b.pressed.connect(func() -> void: _choose(id))
		column.add_child(b)

	if footer != "":
		var foot := Label.new()
		foot.text = footer
		foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		foot.add_theme_font_size_override("font_size", 15)
		foot.add_theme_color_override("font_color", Color(0.7, 0.66, 0.62))
		column.add_child(foot)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := (event as InputEventKey).keycode
	if key == KEY_ESCAPE:
		if not _can_escape:
			return
		closed.emit()
		queue_free()
		get_viewport().set_input_as_handled()
		return
	var index := -1
	match key:
		KEY_1, KEY_KP_1: index = 0
		KEY_2, KEY_KP_2: index = 1
		KEY_3, KEY_KP_3: index = 2
		KEY_4, KEY_KP_4: index = 3
	if index < 0 or index >= options.size():
		return
	if not bool(options[index].get("enabled", true)):
		return
	_choose(options[index]["id"])
	get_viewport().set_input_as_handled()


func _choose(id: String) -> void:
	chosen.emit(id)
	queue_free()


## Concept art behind the modal; silently skipped when the file is missing.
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
