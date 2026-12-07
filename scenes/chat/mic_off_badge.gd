class_name MicOffBadge
extends PanelContainer
## Pastille "micro coupe" du joueur local (Voice.is_mic_off) : touche, icone micro barre, un mot.
## Visible seulement en partie, micro coupe (touche toggle_mute ou Parametres) : retour du test
## du 2026-12-06, des joueurs parlaient sans savoir que leur micro etait coupe, ou l'inverse.
## Version compacte (barre des taches du bureau) : sans touche ni mot, sans fond (dans la scene).

## Affiche la touche qui rallume le micro (toggle_mute).
@export var show_key: bool = true
## Affiche le mot "Muted" a cote de l'icone.
@export var show_word: bool = true

@onready var _key: Control = $HBox/Key
@onready var _key_label: Label = $HBox/Key/Label
@onready var _word: Control = $HBox/Word


func _ready() -> void:
	_key.visible = show_key
	_word.visible = show_word
	Voice.mute_changed.connect(_refresh)
	Net.session_started.connect(_refresh)
	Net.session_ended.connect(func(_reason: String) -> void: _refresh())
	Profile.bindings_changed.connect(_refresh_key)
	_refresh_key()
	_refresh()


func _refresh() -> void:
	visible = Net.is_active() and Voice.is_mic_off()


func _refresh_key() -> void:
	_key_label.text = TextChat.key_label(Voice.TOGGLE_MUTE_ACTION)
