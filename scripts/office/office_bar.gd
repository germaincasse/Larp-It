class_name OfficeBar
extends PanelContainer
## Barre du haut "Office OS" : LARP_OS, nom de l'appli du moment, etat (pastille + texte),
## detail gris, horloge, et a droite ce qu'on y ajoute (bouton Quitter, badge Steam...).

var app_label: Label
var right: HBoxContainer  ## avant l'horloge : boutons et badges propres a l'ecran
var _status_dot: Panel
var _status: Label
var _detail: Label
var _clock: Label
var _chip: Label


func _init(app := "") -> void:
	theme = Office.theme()
	set_anchors_preset(Control.PRESET_TOP_WIDE)
	custom_minimum_size.y = 54
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := Office.box(Office.PANEL, 0, Office.BORDER, 0, Vector2(21, 0))
	style.border_width_bottom = 2
	add_theme_stylebox_override("panel", style)
	var row := Office.hbox(21)
	add_child(row)

	_chip = Office.label("LARP_OS", 19, 600, Office.GREEN)
	_chip.add_theme_stylebox_override("normal", Office.box(Office.STRIP, 7, Color.TRANSPARENT, 0, Vector2(12, 2)))
	_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_chip)
	app_label = Office.label(app, 20, 600)
	app_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # tr() chez l appelant
	app_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(app_label)

	var status := Office.hbox(9)
	_status_dot = Office.dot(Office.GREEN, 12)
	status.add_child(_status_dot)
	_status = Office.label("", 20, 600, Office.GREEN_TEXT)
	_status.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	status.add_child(_status)
	status.visible = false
	row.add_child(status)
	_detail = Office.label("", 20, 400, Office.MUTED)
	_detail.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_detail.visible = false
	row.add_child(_detail)

	row.add_child(Office.spacer())
	right = Office.hbox(15)
	row.add_child(right)
	_clock = Office.label("", 20, 400)
	_clock.add_theme_font_override("font", Office.font(400, true))
	row.add_child(_clock)


func _process(_delta: float) -> void:
	var now := Time.get_time_dict_from_system()
	_clock.text = "%02d:%02d" % [now.hour, now.minute]


## Etat a cote du nom d'appli ("Online" en vert, "REC" en rouge) ; vide = masque.
func set_status(text: String, color := Office.GREEN_TEXT, dot := Office.GREEN) -> void:
	_status.get_parent().visible = text != ""
	_status.text = text
	_status.add_theme_color_override("font_color", color)
	_status_dot.add_theme_stylebox_override("panel", Office.box(dot, 12))


func set_detail(text: String) -> void:
	_detail.visible = text != ""
	_detail.text = text


## Puce LARP_OS verte (menu Echap ouvert) au lieu de noire.
func set_chip_active(active: bool) -> void:
	_chip.add_theme_color_override("font_color", Office.GREEN_INK if active else Office.GREEN)
	_chip.add_theme_stylebox_override("normal", Office.box(Office.GREEN if active else Office.STRIP, 7, Color.TRANSPARENT, 0, Vector2(12, 2)))


## Bouton blanc a texte rouge de la barre (Leave).
func add_leave_button(text: String, on_pressed: Callable) -> Button:
	var button := Office.button(text)
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_color_override("font_color", Office.RED_TEXT)
	button.add_theme_color_override("font_hover_color", Office.RED_TEXT)
	button.add_theme_color_override("font_pressed_color", Office.RED_TEXT)
	for state in ["normal", "hover", "pressed"]:
		var style: StyleBoxFlat = Office.theme().get_stylebox(state, &"Button").duplicate()  # pas encore dans l'arbre
		style.content_margin_top = 4
		style.content_margin_bottom = 4
		style.content_margin_left = 15
		style.content_margin_right = 15
		style.corner_radius_top_left = 9
		style.corner_radius_top_right = 9
		style.corner_radius_bottom_left = 9
		style.corner_radius_bottom_right = 9
		button.add_theme_stylebox_override(state, style)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(on_pressed)
	right.add_child(button)
	return button
