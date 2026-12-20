class_name OfficeBand
extends PanelContainer
## Bandeau d'infos flottant en haut au centre (MODE / ROUNDS / ... / case sombre du chrono).
## Chaque case : legende en petites capitales, valeur en gras, sans filet entre elles.

const DARK_CAPTION := Color("9AA3B0")
## Haut du bandeau quand il n'y a pas de barre LARP_OS au-dessus (en jeu, depuis le playtest 2026-12).
const TOP_WITHOUT_BAR := 20.0

var _row: HBoxContainer


func _init() -> void:
	theme = Office.theme()
	add_theme_stylebox_override("panel", Office.floating())
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	offset_top = 78  # sous la barre LARP_OS (OfficeBar) ; TOP_WITHOUT_BAR sans elle
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row = Office.hbox(0)
	add_child(_row)


## Case claire ; renvoie le texte de la valeur.
func add_cell(caption: String, value := "") -> Label:
	var cell := _cell(caption, Office.MUTED)
	var text := Office.label(value, 24, 700)
	cell.get_child(0).add_child(text)
	return text


## Case cliquable : un bouton borde (vert au survol) sous la legende et la valeur, avec un
## chevron vert. Renvoie le bouton ; OfficeBand.button_value(bouton) donne le texte de la
## valeur, OfficeBand.set_editable(bouton, ...) l'active (sinon : case simple, sans chevron).
func add_button_cell(caption: String, value := "") -> Button:
	var inset := StyleBoxEmpty.new()
	inset.set_content_margin_all(8)  # le cadre du bouton ne touche pas les bords du bandeau
	var cell := Office.panel(inset)
	var button := Office.button("", "Strip")
	var normal := Office.box(Office.WHITE, 10, Office.BORDER, 2)
	var hover := Office.box(Office.GREEN_SOFT, 10, Office.GREEN, 2)
	for state: String in ["normal", "focus"]:
		button.add_theme_stylebox_override(state, normal)
	for state: String in ["hover", "pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, hover)
	button.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	cell.add_child(button)
	var pad := Office.margin(19, 7)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := Office.vbox(0)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER  # alignee sur les autres cases
	column.add_child(Office.caption(caption))
	var line := Office.hbox(8)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var text := Office.label(value, 24, 700)
	line.add_child(text)
	var chevron := TextureRect.new()
	chevron.texture = preload("res://assets/icons/lucide/chevron-down.svg")
	chevron.modulate = Office.GREEN_TEXT
	chevron.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	chevron.custom_minimum_size = Vector2(22, 22)
	chevron.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chevron.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(chevron)
	column.add_child(line)
	pad.add_child(column)
	cell.add_child(pad)
	button.set_meta("value", text)
	button.set_meta("chevron", chevron)
	_row.add_child(cell)
	return button


## Case cliquable reglable (hote) ou simple affichage (les autres joueurs).
static func set_editable(button: Button, on: bool) -> void:
	button.disabled = not on
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if on else Control.CURSOR_ARROW
	(button.get_meta("chevron") as Control).visible = on


static func button_value(button: Button) -> Label:
	return button.get_meta("value")


## Case sombre a valeur verte (chrono, compte des prets) ; toujours la derniere.
func add_dark_cell(caption: String, value := "") -> Label:
	var cell := _cell(caption, DARK_CAPTION)
	var style := Office.box(Office.STRIP, 0, Color.TRANSPARENT, 0, Vector2(27, 15))
	style.corner_radius_top_right = 16
	style.corner_radius_bottom_right = 16
	if _row.get_child_count() == 1:
		style.corner_radius_top_left = 16
		style.corner_radius_bottom_left = 16
	cell.add_theme_stylebox_override("panel", style)
	var text := Office.label(value, 30, 600, Office.GREEN)
	text.add_theme_font_override("font", Office.font(600, true))
	cell.get_child(0).add_child(text)
	return text


## Valeur du chrono en rouge quand il reste peu de temps.
static func warn(value: Label, hurry: bool) -> void:
	Office.tint(value, Color("FF5A63") if hurry else Office.GREEN)


## Chrono arrete (main levee pendant un expose) : la legende devient "Paused" et la valeur,
## ambre, clignote doucement (retour du playtest 2026-12 : on ne voyait pas le chrono bloque).
## Apres warn, qui remet la couleur normale.
static func pause(value: Label, paused: bool) -> void:
	var caption := value.get_parent().get_child(0) as Label
	if not caption.has_meta(&"caption"):
		caption.set_meta(&"caption", caption.text)
	var shown := "Paused" if paused else str(caption.get_meta(&"caption"))
	if caption.text != shown:
		caption.text = shown
	value.modulate.a = 0.65 + 0.35 * cos(Time.get_ticks_msec() * 0.006) if paused else 1.0
	if paused:
		Office.tint(value, Office.AMBER)


func clear() -> void:
	for child in _row.get_children():
		_row.remove_child(child)
		child.queue_free()


func _cell(caption: String, caption_color: Color) -> PanelContainer:
	var cell := Office.panel(Office.box(Color.TRANSPARENT, 0, Color.TRANSPARENT, 0, Vector2(27, 15)))
	var column := Office.vbox(0)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(Office.caption(caption, caption_color))
	cell.add_child(column)
	_row.add_child(cell)
	return cell
