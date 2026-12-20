class_name PageHome
extends VBoxContainer
## Page d'accueil du moteur de recherche (Glouglou pour les experts, Wikipedia pour le larpeur).

signal search_requested(query: String)
## Bouton "Search images" : la meme recherche, en images (a mettre dans ses diapositives).
signal images_requested(query: String)

@onready var _logo: RichTextLabel = %Logo
@onready var _tagline: Label = %Tagline
@onready var _query: LineEdit = %Query
@onready var _search_button: Button = %SearchButton
@onready var _images_button: Button = %ImagesButton
@onready var _notice: Label = %Notice


func _ready() -> void:
	_query.text_submitted.connect(func(text: String) -> void: search_requested.emit(text))
	_search_button.pressed.connect(func() -> void: search_requested.emit(_query.text))
	_images_button.pressed.connect(func() -> void: images_requested.emit(_query.text))
	_refresh_images_button()
	Game.config_changed.connect(_refresh_images_button)  # l'hote coche Slides dans le salon, ou cette page existe deja


## Les images ne servent qu'aux diapositives.
func _refresh_images_button() -> void:
	_images_button.visible = Game.slides_on()


func set_branding(logo_bbcode: String, tagline: String, search_label: String, notice: String) -> void:
	_logo.text = "[center]%s[/center]" % logo_bbcode
	_tagline.text = tagline
	_tagline.visible = not tagline.is_empty()
	_search_button.text = search_label
	_notice.text = notice
	_notice.visible = not notice.is_empty()


## Ce qui est tape dans le champ de recherche.
func get_query() -> String:
	return _query.text


## (navigateur en mode miroir) affiche ce que l'autre joueur est en train de taper.
func set_query(text: String) -> void:
	_query.text = text


func focus_query() -> void:
	_query.clear()
	if _query.is_visible_in_tree():
		_query.grab_focus()
