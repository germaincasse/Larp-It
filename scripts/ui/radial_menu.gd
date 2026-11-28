class_name RadialMenu
extends Control
## Menu radial en verre (maintenir une touche pendant un expose) : les choix sont poses en
## cercle autour du centre de l'ecran ; la souris, bougee dans une direction, met en avant
## le choix de ce cote ; lacher la touche le valide. Rien ne bouge la camera tant qu'il est
## ouvert : la scene lui passe les mouvements de la souris (feed).

## Distance des icones au centre, taille du disque et des icones, en pixels.
const RING := 150.0
const DISC := 420.0
const ICON := 64.0
## Mouvement de souris a partir duquel une direction est choisie, et au-dela duquel il ne compte plus.
const DEADZONE := 26.0
const REACH := 120.0

## { "icon": Texture2D, "name": String, "index": int } pour chaque choix, dans l'ordre du cercle.
var _entries: Array = []
var _aim := Vector2.ZERO
var _hover := -1
var _disc: PanelContainer
var _highlight: Panel
var _label: Label
var _icons: Array[TextureRect] = []
var _tween: Tween
var _slide: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	_disc = PanelContainer.new()
	_disc.add_theme_stylebox_override("panel", StyleBoxFlat.new())  # un fond a remplacer par le verre
	_disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_disc.custom_minimum_size = Vector2(DISC, DISC)
	_disc.size = Vector2(DISC, DISC)
	_disc.pivot_offset = Vector2(DISC, DISC) / 2.0
	add_child(_disc)
	Glass.apply(_disc, {"tint": Color(0.05, 0.05, 0.09, 0.42), "blur": 4.5, "radius": DISC / 2.0, "rim": 0.6})
	_highlight = Panel.new()
	var ring := StyleBoxFlat.new()
	ring.bg_color = Color(1, 1, 1, 0.2)
	ring.set_corner_radius_all(int(ICON * 1.55 / 2.0))
	ring.set_border_width_all(1)
	ring.border_color = Color(1, 1, 1, 0.55)
	_highlight.add_theme_stylebox_override("panel", ring)
	_highlight.size = Vector2(ICON, ICON) * 1.55
	_highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_highlight)
	_label = Label.new()
	_label.theme_type_variation = &"HudLabel"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.size = Vector2(DISC * 0.5, 60)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	resized.connect(_layout)
	_layout()


func is_open() -> bool:
	return visible


func open(entries: Array, current: int) -> void:
	_entries = entries
	for icon in _icons:
		icon.queue_free()
	_icons.clear()
	for entry: Dictionary in entries:
		var icon := TextureRect.new()
		icon.texture = entry["icon"]
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size = Vector2(ICON, ICON)
		icon.pivot_offset = icon.size / 2.0
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(icon)
		_icons.append(icon)
	_aim = Vector2.ZERO
	_hover = maxi(entries.map(func(e: Dictionary) -> int: return e["index"]).find(current), 0)
	_layout()
	_hilite(false)
	visible = true
	# Le disque se materialise (echelle et opacite ensemble), sans rebond.
	if _tween != null:
		_tween.kill()
	modulate.a = 0.0
	_disc.scale = Vector2.ONE * 0.86
	_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "modulate:a", 1.0, 0.16)
	_tween.tween_property(_disc, "scale", Vector2.ONE, 0.22)


## Ferme le menu et renvoie l'index choisi (celui de l'entree), ou -1.
func close() -> int:
	if not visible:
		return -1
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 0.0, 0.1)
	_tween.tween_callback(hide)
	return int(_entries[_hover]["index"]) if _hover >= 0 and _hover < _entries.size() else -1


## Mouvement de la souris pendant que le menu est ouvert.
func feed(relative: Vector2) -> void:
	_aim = (_aim + relative).limit_length(REACH)
	if _aim.length() < DEADZONE or _entries.is_empty():
		return
	var step := TAU / _entries.size()
	var choice := posmod(roundi((_aim.angle() + PI / 2.0) / step), _entries.size())
	if choice != _hover:
		_hover = choice
		_hilite(true)
		Sfx.play("ui_hover", -8.0)


func _slot_center(i: int) -> Vector2:
	var angle := -PI / 2.0 + i * TAU / maxi(_entries.size(), 1)
	return size / 2.0 + Vector2(cos(angle), sin(angle)) * RING


func _layout() -> void:
	if _disc == null:
		return
	_disc.position = size / 2.0 - _disc.size / 2.0
	_label.position = size / 2.0 - _label.size / 2.0
	for i in _icons.size():
		_icons[i].position = _slot_center(i) - _icons[i].size / 2.0
	_hilite(false)


## Met le choix survole en avant : pastille de verre qui glisse dessous, icone grossie, nom au centre.
func _hilite(animated: bool) -> void:
	if _hover < 0 or _hover >= _entries.size():
		_highlight.visible = false
		_label.text = ""
		return
	_highlight.visible = true
	var target := _slot_center(_hover) - _highlight.size / 2.0
	if _slide != null:
		_slide.kill()
	if animated:
		_slide = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_slide.tween_property(_highlight, "position", target, 0.12)
	else:
		_highlight.position = target
	for i in _icons.size():
		_icons[i].scale = Vector2.ONE * (1.18 if i == _hover else 0.92)
		_icons[i].modulate.a = 1.0 if i == _hover else 0.7
	_label.text = str(_entries[_hover]["name"])
