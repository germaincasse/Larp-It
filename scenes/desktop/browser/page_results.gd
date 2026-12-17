class_name PageResults
extends VBoxContainer
## Page de resultats du moteur de recherche. Les lignes de resultats sont deja
## dans la scene (noeud Rows, 30 lignes) : on les remplit et on cache celles en trop.
## En bas, deux fleches pour changer de page.
## Recherche d'images (show_images) : une grille de vignettes a la place des lignes. Un clic
## sur une vignette la met dans la diapositive en cours (application Pointless).

signal link_clicked(url: String)
signal search_requested(query: String)
## Le joueur demande une autre page de resultats (0 = premiere page).
signal page_requested(page: int)
## Une image des resultats d'images est choisie : `url` en grand, `thumb` sa vignette (peut etre vide).
signal image_clicked(url: String, thumb: String)

const THUMB_SIZE := Vector2(168, 120)

## Telecharge les vignettes (le WebClient du navigateur).
var web: WebClient

var _page := 0
## Change a chaque affichage : une vignette qui arrive apres ne va pas dans la nouvelle page.
var _images_token := 0
var _grid := GridContainer.new()

@onready var _logo: RichTextLabel = %Logo
@onready var _query: LineEdit = %Query
@onready var _search_button: Button = %SearchButton
@onready var _summary: Label = %Summary
@onready var _rows: VBoxContainer = %Rows
@onready var _pager: Control = %Pager
@onready var _previous: Button = %PreviousButton
@onready var _next: Button = %NextButton
@onready var _page_label: Label = %PageLabel


func _ready() -> void:
	_query.text_submitted.connect(func(text: String) -> void: search_requested.emit(text))
	_search_button.pressed.connect(func() -> void: search_requested.emit(_query.text))
	_previous.pressed.connect(func() -> void: page_requested.emit(_page - 1))
	_next.pressed.connect(func() -> void: page_requested.emit(_page + 1))
	for row: SearchResultRow in _rows.get_children():
		row.clicked.connect(func(url: String) -> void: link_clicked.emit(url))
	_grid.columns = 4
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	_grid.visible = false
	_rows.add_sibling(_grid)


func set_branding(logo_bbcode: String) -> void:
	_logo.text = logo_bbcode


## `notice` : message du moteur (panne, resultats de secours). `page` : 0 pour la premiere.
## `has_more` : il existe une page suivante.
func show_results(query: String, results: Array[Dictionary], notice: String = "", page: int = 0, has_more: bool = false) -> void:
	_clear_images()
	_query.text = query
	_page = page
	var rows := _rows.get_children()
	for i in rows.size():
		var row := rows[i] as SearchResultRow
		if i < results.size():
			row.set_result(results[i])
		else:
			row.visible = false
	_summary.text = notice if not notice.is_empty() else ("No results" if results.is_empty() else "")
	_summary.visible = not _summary.text.is_empty()
	_page_label.text = str(page + 1)
	_previous.disabled = page <= 0
	_next.disabled = not has_more
	_pager.visible = page > 0 or has_more


func get_rows() -> Array[Control]:
	var rows: Array[Control] = []
	for row: Control in _rows.get_children():
		if row.visible:
			rows.append(row)
	return rows


## Grille des resultats d'une recherche d'images : [{ "url", "thumb", "title" }].
func show_images(query: String, images: Array) -> void:
	show_results(query, [], "No results" if images.is_empty() else "Click an image to put it on your slide")
	_pager.visible = false
	_images_token += 1
	_grid.visible = true
	for image: Dictionary in images:
		var button := Button.new()
		button.custom_minimum_size = THUMB_SIZE
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.tooltip_text = str(image.get("title", ""))
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		Office.keep_icon_colors(button)  # le theme assombrit les icones des boutons
		button.pressed.connect(func() -> void: image_clicked.emit(str(image["url"]), str(image.get("thumb", ""))))
		_grid.add_child(button)
		var thumb := str(image.get("thumb", ""))
		_load_thumb(button, thumb if not thumb.is_empty() else str(image["url"]), _images_token)


func _load_thumb(button: Button, url: String, token: int) -> void:
	if web == null:
		return
	var reply := await web.fetch(url, 8.0, 4_000_000)
	if token != _images_token or not is_instance_valid(button):
		return
	var image := PageBlock.decode(reply["body"]) if reply["ok"] else null
	if image == null:
		button.queue_free()  # vignette illisible : pas de case vide dans la grille
	else:
		button.icon = ImageTexture.create_from_image(image)


func _clear_images() -> void:
	_images_token += 1
	_grid.visible = false
	for child in _grid.get_children():
		child.queue_free()
