class_name OfficeDock
extends PanelContainer
## Dock du bas : aide-memoire des touches ([ZQSD] Walk around, [T] Chat...). Une entree peut
## passer en rouge (micro coupe). Lettres des touches : TalkHud.key_label / move_keys_label.

var _row: HBoxContainer


func _init() -> void:
	theme = Office.theme()
	var style := Office.box(Office.PANEL, 18, Office.BORDER, 2, Vector2(9, 9))
	add_theme_stylebox_override("panel", style)
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_bottom = -18
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row = Office.hbox(6)
	add_child(_row)


## Ajoute une entree ; renvoie son panneau (pour set_alert).
func add_hint(keys: String, text: String) -> PanelContainer:
	var item := Office.panel(Office.box(Color.TRANSPARENT, 12, Color.TRANSPARENT, 0, Vector2(9, 0)))
	item.custom_minimum_size.y = 54
	var line := Office.hbox(12)
	line.add_child(Office.key(keys))
	var label := Office.label(text, 20, 600)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(label)
	item.add_child(line)
	item.set_meta("label", label)
	_row.add_child(item)
	return item


## Entree en rouge sur fond rose (Mic muted) ou normale.
static func set_alert(item: PanelContainer, alert: bool, text := "") -> void:
	item.add_theme_stylebox_override("panel", Office.box(Office.RED_SOFT if alert else Color.TRANSPARENT, 12, Color.TRANSPARENT, 0, Vector2(9, 0)))
	var label: Label = item.get_meta("label")
	label.add_theme_color_override("font_color", Office.RED_TEXT if alert else Office.INK)
	if text != "":
		label.text = text


func clear() -> void:
	for child in _row.get_children():
		child.queue_free()
