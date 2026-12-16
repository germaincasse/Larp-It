class_name WifiRouter
extends Node3D
## Un des routeurs caches dans la salle des serveurs (ServerRoom). Son ecran affiche toujours le
## temps avant le prochain melange (Game.wifi_shuffle_left). Un appui sur son bouton (cdi_phase.gd)
## montre quelques secondes, chez soi seulement, le code du Wi-Fi d'un joueur, dans la couleur de
## ce joueur. Au melange, chaque routeur passe a un autre joueur et l'ecran se cache.

@export var idle_color := Color(0.25, 1.0, 0.45)
## Secondes pendant lesquelles le code reste affiche apres un appui.
@export var reveal_time: float = 6.0
## Enfoncement du bouton, en metres (repere du modele).
@export var button_travel: float = 0.016

## Rang dans Game.wifi_routers, donne par ServerRoom.
var index := -1
var _owner_id := 0
var _reveal_left := 0.0
var _shown_seconds := -1
var _press: Tween

@onready var _model: Node3D = $Model
@onready var _code: Label3D = $Code
@onready var _timer: Label3D = $Timer
@onready var _light: OmniLight3D = $Light
@onready var _leds: MeshInstance3D = $Model/WifiRouter/Leds
@onready var _button: Node3D = $Model/WifiRouter/Button
@onready var _button_rest: Vector3 = _button.position


func _ready() -> void:
	# Le materiau des voyants change de couleur : chaque routeur a le sien.
	_leds.material_override = _leds.material_override.duplicate()
	Game.wifi_changed.connect(_refresh)
	Net.players_changed.connect(_refresh)
	_refresh()


func _process(delta: float) -> void:
	var seconds := ceili(Game.wifi_shuffle_left())
	if seconds != _shown_seconds:  # une vingtaine de routeurs : le texte ne se refait qu'une fois par seconde
		_shown_seconds = seconds
		_timer.text = "%d:%02d" % [seconds / 60, seconds % 60]
	if _reveal_left > 0.0:
		_reveal_left -= delta
		if _reveal_left <= 0.0:
			_refresh()


## Joueur a qui appartient le code de ce routeur (0 : aucun, ou parti).
func get_owner_id() -> int:
	var id: int = Game.wifi_routers[index] if index >= 0 and index < Game.wifi_routers.size() else 0
	return id if Net.players.has(id) else 0


## Le joueur local appuie sur le bouton : le code s'affiche.
func press() -> void:
	_owner_id = get_owner_id()
	_reveal_left = reveal_time
	_refresh()
	Sfx.play_at("ui_click", global_position)
	if _press != null:
		_press.kill()
	_press = create_tween()
	_press.tween_property(_button, "position", _button_rest + Vector3.BACK * button_travel, 0.05)
	_press.tween_property(_button, "position", _button_rest, 0.15)


func is_revealed() -> bool:
	return _reveal_left > 0.0 and _owner_id != 0


func set_aimed(aimed: bool) -> void:
	GrabOutline.set_aimed(_model, aimed)


func _refresh() -> void:
	var id := get_owner_id()
	if id != _owner_id:  # melange : il faut appuyer de nouveau
		_owner_id = id
		_reveal_left = 0.0
	var color := Net.player_color(id) if is_revealed() else idle_color
	var code := str(Game.wifi_codes.get(id, "")).left(Game.WIFI_PASSWORD_LENGTH)
	_code.text = "%s %s" % [code.left(3), code.substr(3)] if is_revealed() else "- - -"
	_code.modulate = color
	_light.light_color = color
	_light.visible = is_revealed()
	var material := _leds.material_override as StandardMaterial3D
	material.albedo_color = color
	material.emission = color
