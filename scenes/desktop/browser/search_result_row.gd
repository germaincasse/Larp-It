class_name SearchResultRow
extends VBoxContainer
## Une ligne de la page de resultats : titre cliquable, adresse, extrait.

signal clicked(url: String)

var url := ""

@onready var _title: LinkButton = %Title
@onready var _url: Label = %Url
@onready var _snippet: Label = %Snippet


func _ready() -> void:
	_title.pressed.connect(func() -> void: clicked.emit(url))


func set_result(result: Dictionary) -> void:
	url = str(result.get("url", ""))
	_title.text = str(result.get("title", "")).left(90)
	# `display` : adresse telle que le moteur l'affiche (Google cache la vraie adresse).
	_url.text = str(result.get("display", url)).left(100)
	_snippet.text = str(result.get("snippet", "")).left(150)
	_snippet.visible = not _snippet.text.is_empty()
	visible = true
