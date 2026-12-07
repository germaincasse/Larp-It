@tool
extends HBoxContainer
## Une ligne des reglages de partie : libelle, curseur et valeur en secondes.
## Les durees de GameRules sont posees telles quelles dans game_settings_window.tscn
## (`rule` rempli) ; les recharges des hacks sont ajoutees par la fenetre, une par hack.
## @tool : libelle et valeur se voient dans l'editeur, la fenetre y ressemble deja au jeu.
## Pas de class_name : la fenetre la precharge (classes globales pas a jour en headless).

signal seconds_changed(seconds: float)

## Propriete de GameRules reglee par cette ligne (voir Game.TIMER_RULES), "" pour une
## recharge de hack (branchee par la fenetre).
@export var rule: String = ""
## Libelle (cle de traduction, traduit par le Label).
@export var text: String = "Talk":
	set(value):
		text = value
		if is_node_ready():
			_label.text = value
## Valeur montree dans l'editeur ; en jeu, la fenetre la remplace par set_seconds().
@export var seconds: float = 90.0:
	set(value):
		seconds = value
		if is_node_ready():
			set_seconds(value, _slider.min_value)
## Valeur haute du curseur. Une valeur deja enregistree au-dela reste atteignable.
@export var max_seconds: float = 600.0

@onready var _label: Label = %Label
@onready var _slider: HSlider = %Slider
@onready var _value: Label = %Value


func _ready() -> void:
	_label.text = text
	set_seconds(seconds, _slider.min_value)
	if Engine.is_editor_hint():
		return
	_slider.value_changed.connect(func(value: float) -> void:
		_show(value)
		seconds_changed.emit(value))


## Place le curseur sans emettre seconds_changed (remplissage de la fenetre).
func set_seconds(value: float, minimum: float) -> void:
	_slider.min_value = minimum
	_slider.max_value = maxf(max_seconds, value)
	_slider.set_value_no_signal(value)
	_show(_slider.value)


func _show(value: float) -> void:
	_value.text = "%s s" % ("%.1f" % value).trim_suffix(".0")
