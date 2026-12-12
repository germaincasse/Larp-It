extends Node
## Titres animes du trailer, sur fond transparent, d'apres la liste ecrite par edit.py (--titles=FICHIER).
## Filme deux fois par film.sh : shot=color (couleurs premultipliees sur noir) et shot=matte (alpha en
## blanc sur noir) ; edit.py recolle les deux sur le montage.
## Mots entre *asterisques* : sur plaque rouge. Styles : slam, term, tag, credit, flash, black, splat.

const ARCHIVO := preload("res://assets/fonts/ArchivoBlack-Regular.ttf")
const INTER := preload("res://assets/fonts/Inter-Variable.ttf")
const TERMINAL := preload("res://assets/fonts/VT323-Regular.ttf")
const SPLAT := preload("res://assets/icons/throw/splat.svg")
const POP := 0.14  ## duree d'apparition d'un mot, en secondes
const SIZE := Vector2(1920, 1080)

var _canvas := SubViewport.new()
var _titles: Array = []
var _time := -1.0


func _ready() -> void:
	_titles = JSON.parse_string(FileAccess.get_file_as_string(Args.get_str("titles")))
	_canvas.size = SIZE
	_canvas.transparent_bg = true
	_canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_canvas)
	var view := TextureRect.new()
	view.texture = _canvas.get_texture()
	var shader := Shader.new()
	shader.code = "shader_type canvas_item; void fragment() { vec4 c = texture(TEXTURE, UV); COLOR = vec4(%s, 1.0); }" \
		% ("vec3(c.a)" if Args.get_str("shot") == "matte" else "c.rgb")
	view.material = ShaderMaterial.new()
	(view.material as ShaderMaterial).shader = shader
	add_child(view)
	var last := 0.0
	for title: Dictionary in _titles:
		title["node"] = _build(title)
		last = maxf(last, title["end"])
	for i in 6:
		await get_tree().process_frame
	_time = 0.0
	print("ACTION %d" % Engine.get_process_frames())
	await get_tree().create_timer(last + 0.5).timeout
	get_tree().quit()


func _build(title: Dictionary) -> Control:
	var root: Control
	match title["style"]:
		"credit":
			var line := Label.new()
			line.text = title["text"]
			line.add_theme_font_override("font", INTER)
			line.add_theme_font_size_override("font_size", int(title["size"]))
			line.add_theme_color_override("font_color", Color.WHITE)
			line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			line.size.x = SIZE.x
			line.position.y = title["y"]
			root = line
		"flash", "black":
			var rect := ColorRect.new()
			rect.color = Color.WHITE if title["style"] == "flash" else Color.BLACK
			root = rect
		"splat":
			var image := TextureRect.new()
			image.texture = SPLAT
			image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			image.modulate = Color(0.86, 0.07, 0.05)
			root = image
		_:
			root = _words(title)
	if root is ColorRect or root is TextureRect:
		root.size = SIZE
		root.pivot_offset = SIZE / 2.0
	root.hide()
	_canvas.add_child(root)
	return root


func _words(title: Dictionary) -> Control:
	var terminal: bool = title["style"] == "term"
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.size = Vector2(SIZE.x, 200)
	row.position.y = float(title.get("y", 800)) - 100.0
	var size_px: int = title.get("size", 112)
	row.add_theme_constant_override("separation", int(size_px * 0.24))
	var plate: bool = terminal or title["style"] == "tag"
	var parts: PackedStringArray = [title["text"]] if plate else (title["text"] as String).split(" ")
	var boxed := false
	for part in parts:
		var starts := part.begins_with("*")
		boxed = boxed or starts or plate
		var label := Label.new()
		label.text = part.replace("*", "")
		label.add_theme_font_override("font", TERMINAL if terminal else ARCHIVO)
		label.add_theme_font_size_override("font_size", size_px)
		label.add_theme_color_override("font_color", Color("#1FCB5A") if terminal else Color.WHITE)
		var box := PanelContainer.new()
		box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0, 0, 0, 0)
		if boxed:
			style.bg_color = Color("#0B0F0C") if terminal else Color(str(title.get("color", "#E5333F")))
			style.set_corner_radius_all(14)
			style.shadow_color = Color(0, 0, 0, 0.45)
			style.shadow_size = 14
			style.content_margin_left = size_px * 0.26
			style.content_margin_right = size_px * 0.26
			if terminal:
				style.set_border_width_all(4)
				style.border_color = Color("#1FCB5A")
		else:
			label.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.06))
			label.add_theme_constant_override("outline_size", int(size_px * 0.2))
			label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
			label.add_theme_constant_override("shadow_offset_y", 8)
			label.add_theme_constant_override("shadow_outline_size", int(size_px * 0.24))
		box.add_theme_stylebox_override("panel", style)
		box.add_child(label)
		row.add_child(box)
		if part.ends_with("*"):
			boxed = false
	return row


func _process(_delta: float) -> void:
	if _time < 0.0:
		return
	for title: Dictionary in _titles:
		_pose(title, _time - float(title["at"]), float(title["end"]) - _time)
	_time += 1.0 / 60.0


## Pose un titre a `t` s de son debut, `left` s avant sa fin.
func _pose(title: Dictionary, t: float, left: float) -> void:
	var node: Control = title["node"]
	node.visible = t >= 0.0 and left > 0.0
	if not node.visible:
		return
	var duration: float = float(title["end"]) - float(title["at"])
	match title["style"]:
		"flash":
			node.modulate.a = pow(1.0 - t / duration, 2.0) * float(title.get("alpha", 1.0))
		"black":
			node.modulate.a = clampf(t / float(title.get("fade", 0.0001)), 0.0, 1.0)
		"splat":
			node.scale = Vector2.ONE * lerpf(2.6, 1.9, _out(t / 0.1))
			node.position.y = maxf(t - 0.35, 0.0) * 60.0
		"credit":
			node.modulate.a = clampf(t / 0.3, 0.0, 1.0)
		"term":
			var box := node.get_child(0) as Control
			var label := box.get_child(0) as Label
			var shown := int(t * 34.0)
			label.text = str(title["text"]).left(shown) + ("_" if fmod(t, 0.36) < 0.24 else " ")
			box.custom_minimum_size.x = float(title.get("width", 900))
			node.modulate.a = clampf(left / 0.08, 0.0, 1.0)
		_:
			for i in node.get_child_count():
				var word := node.get_child(i) as Control
				var w := t - i * float(title.get("step", 0.1))
				word.pivot_offset = word.size / 2.0
				word.modulate.a = clampf(w / 0.05, 0.0, 1.0)
				word.scale = Vector2.ONE * lerpf(1.75, 1.0, _out(w / POP)) * (1.0 + 0.015 * clampf(w, 0.0, 1.2))
				word.rotation = float(title.get("tilt", -0.02)) if title["style"] == "tag" else 0.0
			node.modulate.a = clampf(left / 0.07, 0.0, 1.0)


func _out(x: float) -> float:
	return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), 4.0)
