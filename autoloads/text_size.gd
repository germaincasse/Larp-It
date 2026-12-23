extends Node
## Taille des textes (autoload TextSize, reglage "Text size" de Profile). Multiplie les tailles
## posees sur chaque Control et celles des deux themes. Tant qu'on reste a 100 %, rien n'est branche.
## Le groupe "keep_colors" (diapositives, hacks) garde ses tailles : voir DarkMode.

const Kit := preload("res://scripts/office/office.gd")
const OS_THEME := preload("res://assets/ui/os_theme.tres")
const ITEMS: Array[StringName] = [&"font_size", &"normal_font_size", &"bold_font_size", &"italics_font_size",
	&"bold_italics_font_size", &"mono_font_size"]
## Taille d'origine d'un Control : nom -> [taille d'origine, taille posee ici].
const META := &"text_size_base"

var _scale := 1.0
## Theme -> { [nom, type] ou "default" -> taille d'origine }.
var _theme_sizes := {}


func _ready() -> void:
	Profile.changed.connect(_apply)
	_apply()


func _apply() -> void:
	if is_equal_approx(Profile.text_size, _scale):
		return
	_scale = Profile.text_size
	for theme: Theme in [OS_THEME, Kit.theme()]:
		_scale_theme(theme)
	if not get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.connect(_on_node_added)
	_scale_tree(get_tree().root)


func _on_node_added(node: Node) -> void:
	if not node is Control:
		return
	var parent := node
	while parent != null:
		if parent.is_in_group(&"keep_colors"):
			return
		parent = parent.get_parent()
	scale_control(node as Control)


func _scale_tree(node: Node) -> void:
	if node.is_in_group(&"keep_colors"):
		return
	if node is Control:
		scale_control(node as Control)
	for child in node.get_children(true):
		_scale_tree(child)


func scale_control(control: Control) -> void:
	var bases: Dictionary = control.get_meta(META, {})
	for item in ITEMS:
		if not control.has_theme_font_size_override(item):
			continue
		var current := control.get_theme_font_size(item)
		# Taille reposee par le jeu depuis : c'est elle, la nouvelle taille d'origine.
		var base: int = bases[item][0] if bases.has(item) and bases[item][1] == current else current
		var scaled := roundi(base * _scale)
		bases[item] = [base, scaled]
		if scaled != current:
			control.add_theme_font_size_override(item, scaled)
	if not bases.is_empty():
		control.set_meta(META, bases)


func _scale_theme(theme: Theme) -> void:
	if not _theme_sizes.has(theme):
		var sizes := {"default": theme.default_font_size}
		for type in theme.get_font_size_type_list():
			for item in theme.get_font_size_list(type):
				sizes[[item, type]] = theme.get_font_size(item, type)
		_theme_sizes[theme] = sizes
	for key: Variant in _theme_sizes[theme]:
		var size := roundi(int(_theme_sizes[theme][key]) * _scale)
		if key is Array:
			theme.set_font_size(key[0], key[1], size)
		elif int(_theme_sizes[theme][key]) > 0:
			theme.default_font_size = size
