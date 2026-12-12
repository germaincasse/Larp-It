class_name OfficeWindow
extends PanelContainer
## Fenetre "Office OS" : barre de titre blanche (pastille d'appli, titre, bouton fermer en option),
## corps gris clair, pied blanc en option.
##   var window := OfficeWindow.new("Settings", Office.SLATE, true, preload(".../settings.svg"))
##   window.body.add_child(...)

signal close_requested

var body: VBoxContainer  ## contenu ; marges a poser par l'appelant (Office.margin)
var title_bar: HBoxContainer  ## titre a gauche ; on peut y ajouter des choses a droite
var title_label: Label
var icon: Control
var _close: Button
var _footer: HBoxContainer


func _init(title := "", icon_color := Office.GREEN, closable := false, glyph: Texture2D = null) -> void:
	theme = Office.theme()
	add_theme_stylebox_override("panel", Office.floating())
	var column := Office.vbox(0)
	add_child(column)

	var bar_style := Office.box(Office.WHITE, 0, Office.RULE, 0, Vector2(21, 0))
	bar_style.corner_radius_top_left = 16
	bar_style.corner_radius_top_right = 16
	bar_style.border_width_bottom = 2
	var bar := Office.panel(bar_style)
	bar.custom_minimum_size.y = 60
	column.add_child(bar)
	title_bar = Office.hbox(15)
	bar.add_child(title_bar)
	icon = Office.app_icon(icon_color, 27, glyph)
	title_bar.add_child(icon)
	title_label = Office.label(title, 21, 600)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_bar.add_child(title_label)
	if closable:
		_close = Office.button("×", "Flat")
		_close.custom_minimum_size = Vector2(45, 45)
		_close.add_theme_font_size_override("font_size", 30)
		_close.add_theme_color_override("font_color", Office.MUTED)
		_close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_close.pressed.connect(close_requested.emit)
		title_bar.add_child(_close)

	body = Office.vbox(0)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body)


## Pied blanc separe par un filet (texte d'aide a gauche, boutons a droite). Cree au premier appel.
func footer() -> HBoxContainer:
	if _footer == null:
		var style := Office.box(Office.WHITE, 0, Office.RULE, 0, Vector2(24, 15))
		style.corner_radius_bottom_left = 16
		style.corner_radius_bottom_right = 16
		style.border_width_top = 2
		var foot := Office.panel(style)
		get_child(0).add_child(foot)
		_footer = Office.hbox(18)
		foot.add_child(_footer)
	return _footer
