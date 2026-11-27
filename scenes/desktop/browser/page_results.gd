class_name PageResults
extends VBoxContainer
## Page de resultats du moteur de recherche. Les lignes de resultats sont deja
## dans la scene (noeud Rows, 30 lignes) : on les remplit et on cache celles en trop.
## En bas, deux fleches pour changer de page.

signal link_clicked(url: String)
signal search_requested(query: String)
## Le joueur demande une autre page de resultats (0 = premiere page).
signal page_requested(page: int)

var _page := 0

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


func set_branding(logo_bbcode: String) -> void:
	_logo.text = logo_bbcode


## `notice` : message du moteur (panne, resultats de secours). `page` : 0 pour la premiere.
## `has_more` : il existe une page suivante.
func show_results(query: String, results: Array[Dictionary], notice: String = "", page: int = 0, has_more: bool = false) -> void:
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
