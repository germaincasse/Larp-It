extends Node
## Mode sombre (autoload DarkMode, reglage "Dark mode" de Profile). Le kit Office change sa palette
## (Office.set_dark) ; ici on repeint ce qui a deja une couleur : les deux themes, et les noeuds
## dont la couleur vient d'une scene ou d'avant le changement. Les valeurs claires et sombres sont
## toutes differentes : repeindre deux fois ne change rien. Tant que le mode sombre n'a jamais
## servi, rien n'est branche.
##
## Un noeud du groupe "keep_colors" garde ses couleurs, et ses enfants aussi (diapositives, hacks).

const Kit := preload("res://scripts/office/office.gd")
const OS_THEME := preload("res://assets/ui/os_theme.tres")

## Neutres ecrits en dur dans les scenes, os_theme.tres et quelques boites, en plus de Kit.PALETTE.
const TEXTS := {"6B4500": "F5BF5C", "DB212B": "FF7C85", "1A5FD0": "7FB0FF", "2E75EB": "9CC2FF", "0F4AA8": "6A9FF5"}
const FILLS := {"EEF0F3": "30353F", "E2E5EA": "3A404C", "E3E6EA": "3B414D", "F7F8FA": "2A2E37", "E9EBEF": "181A20",
	"F0F1F3": "2C303A", "FAFAFB": "22262E", "A7E8BD": "2F6B49", "FFF4B8": "3B3520"}
## Noms de Kit.PALETTE qui servent de couleur de texte ou d'icone. Le blanc n'en est pas : un texte
## blanc est pose sur une couleur vive ou sur un bandeau sombre, et le reste.
const TEXT_NAMES := ["INK", "MUTED", "GREY", "SUBTLE", "GREEN_TEXT", "RED_TEXT", "AMBER_TEXT"]

var _dark := false
## Couleur a remplacer -> couleur du mode en cours, en hexadecimal sans l'alpha.
var _texts := {}
var _fills := {}
## Classe de Control -> noms de couleurs et de boites que son theme connait.
var _theme_items := {}


func _ready() -> void:
	Profile.changed.connect(_apply)
	_apply()


func _apply() -> void:
	if Profile.dark_mode == _dark:
		return
	_dark = Profile.dark_mode
	Kit.set_dark(_dark)
	_texts = _table(TEXTS, TEXT_NAMES)
	_fills = _table(FILLS, Kit.PALETTE.keys())  # en clair INK = STRIP : une boite a l'encre devient STRIP, le dernier
	_paint_theme(OS_THEME)
	_paint_theme(Kit.theme())
	if not get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.connect(_on_node_added)
	_paint_tree(get_tree().root)
	Net.players_changed.emit()  # les noms colores sont assombris ou eclaircis selon le fond


func _table(extra: Dictionary, names: Array) -> Dictionary:
	var pairs: Array = names.map(func(key: String) -> Array: return Kit.PALETTE[key])
	for light: String in extra:
		pairs.append([light, extra[light]])
	var table := {}
	for pair: Array in pairs:
		table[(pair[int(not _dark)] as String).to_lower()] = Color(pair[int(_dark)])
	return table


func _on_node_added(node: Node) -> void:
	if not node is Control:
		return
	var parent := node
	while parent != null:
		if parent.is_in_group(&"keep_colors"):
			return
		parent = parent.get_parent()
	_paint(node as Control)


func _paint_tree(node: Node) -> void:
	if node.is_in_group(&"keep_colors"):
		return
	if node is Control:
		_paint(node as Control)
	for child in node.get_children(true):
		_paint_tree(child)


func _paint(control: Control) -> void:
	var type := control.get_class()
	if not _theme_items.has(type):
		_theme_items[type] = _items_of(type)
	for item: StringName in _theme_items[type][0]:
		if control.has_theme_color_override(item):
			control.add_theme_color_override(item, _text(control.get_theme_color(item)))
	for item: StringName in _theme_items[type][1]:
		if control.has_theme_stylebox_override(item):
			_paint_box(control.get_theme_stylebox(item))
	control.modulate = _text(control.modulate)
	control.self_modulate = _text(control.self_modulate)
	if control is ColorRect:
		(control as ColorRect).color = _fill((control as ColorRect).color)
	var glass := control.material as ShaderMaterial
	if glass != null:
		for uniform in [&"tint", &"rim_color"]:
			var color: Variant = glass.get_shader_parameter(uniform)
			if color is Color:
				glass.set_shader_parameter(uniform, _fill(color))
	control.queue_redraw()  # dessins qui lisent la palette (_draw)


func _paint_theme(theme: Theme) -> void:
	for type in theme.get_color_type_list():
		for item in theme.get_color_list(type):
			theme.set_color(item, type, _text(theme.get_color(item, type)))
	for type in theme.get_stylebox_type_list():
		for item in theme.get_stylebox_list(type):
			_paint_box(theme.get_stylebox(item, type))


## Les noms du theme de Godot pour cette classe et ses parentes.
func _items_of(type: String) -> Array:
	var defaults := ThemeDB.get_default_theme()
	var colors := {}
	var boxes := {}
	while type != "Control" and type != "":
		for item in defaults.get_color_list(type):
			colors[StringName(item)] = true
		for item in defaults.get_stylebox_list(type):
			boxes[StringName(item)] = true
		type = ClassDB.get_parent_class(type)
	return [colors.keys(), boxes.keys()]


func _paint_box(box: StyleBox) -> void:
	var flat := box as StyleBoxFlat
	if flat == null:
		return
	var bg := _fill(flat.bg_color)
	if bg != flat.bg_color:
		flat.bg_color = bg
	var line := _fill(flat.border_color)
	if line != flat.border_color:
		flat.border_color = line


func _text(color: Color) -> Color:
	var found: Variant = _texts.get(color.to_html(false))
	return color if found == null else Color(found, color.a)


## Un voile (moins de la moitie d'opacite) eclaircit ou assombrit ce qu'il couvre : seul celui a
## l'encre s'inverse avec le mode, un voile blanc est pose sur une surface deja sombre.
func _fill(color: Color) -> Color:
	if color.a < 0.5:
		var ink := Color(Kit.PALETTE["INK"][int(not _dark)])
		return Color(Kit.INK, color.a) if color.a > 0.0 and color.to_html(false) == ink.to_html(false) else color
	var found: Variant = _fills.get(color.to_html(false))
	return color if found == null else Color(found, color.a)
