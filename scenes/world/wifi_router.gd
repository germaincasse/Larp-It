class_name WifiRouter
extends Node3D
## Routeur Wi-Fi accroche au mur de la salle des PC. Son ecran affiche le code du Wi-Fi
## (Game.wifi_password, tenu par l'hote). Un joueur qui a perdu le Wi-Fi (scenes/hacks/wifi_drop)
## vient le lire : chez lui seul, le routeur clignote, bipe, prend un contour et porte une balise
## visible a travers les murs. cdi_phase.gd ajoute une fleche au bord de l'ecran s'il est hors champ.

@export var online_color := Color(0.25, 1.0, 0.45)
@export var alert_color := Color(1.0, 0.55, 0.12)
## Secondes d'un clignotement des voyants (et d'un bip) pour le joueur qui cherche le code.
@export var blink_time: float = 1.2
## Volume des bips, en dB : on l'entend de son bureau, pour savoir ou aller.
@export var beep_volume_db: float = -6.0
## Amplitude (m) et vitesse (1/s) du flottement de la balise.
@export var beacon_bob: float = 0.05
@export var beacon_bob_speed: float = 3.0

var _blink := 0.0
var _time := 0.0
var _alert := false

@onready var body: StaticBody3D = $Body
## Ou se tenir pour lire l'ecran (bots).
@onready var spot: Marker3D = $Spot
## Balise au-dessus du routeur (cdi_phase.gd vise sa position pour la fleche hors champ).
@onready var beacon: Node3D = $Beacon
@onready var _model: Node3D = $Model
@onready var _screen: Label3D = $Screen
@onready var _light: OmniLight3D = $Light
@onready var _leds: MeshInstance3D = $Model/WifiRouter/Leds
@onready var _beacon_rest: Vector3 = beacon.position


func _ready() -> void:
	# Le materiau des voyants change de couleur : chaque routeur a le sien.
	_leds.material_override = _leds.material_override.duplicate()
	Game.wifi_changed.connect(_refresh)
	Game.phase_changed.connect(func(_phase: Game.Phase) -> void: _refresh())
	_refresh()


## Vrai si le joueur local a perdu le Wi-Fi et doit venir lire le code.
static func is_needed() -> bool:
	return not Game.wifi_connected and Game.phase == Game.Phase.RESEARCH


func _process(delta: float) -> void:
	if not _alert:
		return
	_time += delta
	beacon.position = _beacon_rest + Vector3.UP * sin(_time * beacon_bob_speed) * beacon_bob
	var before := _blink
	_blink = fmod(_blink + delta, blink_time)
	var lit := _blink < blink_time * 0.5
	_leds.visible = lit
	_light.visible = lit
	if _blink < before:
		Sfx.play_at("countdown_tick", global_position, beep_volume_db, 1.5)


func _refresh() -> void:
	_alert = is_needed()
	var color := alert_color if _alert else online_color
	var code := Game.wifi_password
	_screen.text = "%s %s" % [code.left(3), code.substr(3)] if not code.is_empty() else "- - -"
	_screen.modulate = color
	_light.light_color = color
	var material := _leds.material_override as StandardMaterial3D
	material.albedo_color = color
	material.emission = color
	_leds.visible = true
	_light.visible = true
	beacon.visible = _alert
	GrabOutline.set_aimed(_model, _alert)
