@tool
extends Control
## Lignes du bloc-notes, dessinees derriere le texte (show_behind_parent) au pas exact du
## TextEdit parent et avec son defilement. Une texture repetee ne suffit pas : une police de
## secours plus haute (japonais, coreen, chinois) agrandit les rangees du TextEdit, et les
## lignes d'une texture se decaleraient du texte.

@export var line_color: Color = Color(0.45, 0.62, 0.85, 0.55)
@export var line_width: float = 2.0
## Ecart entre la ligne de base du texte et le trait, en pixels : l'ecriture pose dessus.
@export var below_baseline: float = 3.0

var _edit: TextEdit


func _ready() -> void:
	_edit = get_parent() as TextEdit
	if _edit != null:
		# Le TextEdit se redessine a chaque defilement, frappe ou changement de taille.
		_edit.draw.connect(queue_redraw)


func _draw() -> void:
	if _edit == null:
		return
	var row := float(_edit.get_line_height())
	if row < 2.0:
		return
	var style := _edit.get_theme_stylebox(&"normal")
	# Les lignes sont dans le repere du TextEdit, pas dans le notre (on peut etre decale).
	var top := style.get_margin(SIDE_TOP) - position.y
	var bottom := _edit.size.y - style.get_margin(SIDE_BOTTOM) - position.y
	var font := _edit.get_theme_font(&"font")
	var font_size := _edit.get_theme_font_size(&"font_size")
	# Le texte est centre en hauteur dans sa rangee : sa ligne de base s'en deduit.
	var baseline := row / 2.0 + (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
	var scrolled := _edit.scroll_vertical - floorf(_edit.scroll_vertical)
	var y := top + baseline + below_baseline - scrolled * row
	while y < bottom:
		if y > top:
			draw_line(Vector2(0.0, y), Vector2(size.x, y), line_color, line_width)
		y += row
