class_name ServerRoom
extends Node3D
## Salle des serveurs en desordre, ouverte sur la salle des PC : des routeurs Wi-Fi y sont caches
## partout (noeud Routers, Game.WIFI_ROUTERS en tout), certains sous ou derriere des cartons et des
## ecrans a deplacer (Loose, "Grab_..." : voir CdiRoom). Un joueur qui a perdu le Wi-Fi
## (scenes/hacks/wifi_drop) doit y trouver le code a sa couleur. Chez lui seul, une balise de sa
## couleur, qui bipe, marque l'entree ; une fois dedans, plus aucune aide.

## Secondes entre deux bips de la balise, et leur volume : on l'entend de son bureau.
@export var beep_time: float = 1.2
@export var beep_volume_db: float = -6.0
## Amplitude (m) et vitesse (1/s) du flottement de la balise.
@export var beacon_bob: float = 0.05
@export var beacon_bob_speed: float = 3.0
## Demi-largeur de la piece (m) : au-dela, vers +X, on est dans la salle des PC.
@export var half_size: float = 5.0

var routers: Array[WifiRouter] = []
var _time := 0.0
var _beep := 0.0

## Ou se tenir dans l'allee (bots).
@onready var spot: Marker3D = $Spot
## Balise de l'entree (cdi_phase.gd vise sa position pour la fleche hors champ).
@onready var beacon: Node3D = $Beacon
@onready var _beacon_rest: Vector3 = beacon.position


func _ready() -> void:
	for router: WifiRouter in $Routers.get_children():
		router.index = routers.size()
		routers.append(router)
	for mesh: MeshInstance3D in $Models.find_children("*", "MeshInstance3D", true, false):
		mesh.create_trimesh_collision()


## Vrai si le joueur local a perdu le Wi-Fi et doit venir chercher son code.
static func is_needed() -> bool:
	return not Game.wifi_connected and Game.phase == Game.Phase.RESEARCH


func is_inside(point: Vector3) -> bool:
	return to_local(point).x < half_size


## Allume ou eteint la balise (cdi_phase.gd, d'apres la place du joueur local).
func show_beacon(on: bool) -> void:
	if on and not beacon.visible:
		var color := Net.player_color(Net.local_id())
		for sprite: Sprite3D in beacon.get_children():
			sprite.modulate = color
	beacon.visible = on


func _process(delta: float) -> void:
	if not is_needed():
		return
	_time += delta
	beacon.position = _beacon_rest + Vector3.UP * sin(_time * beacon_bob_speed) * beacon_bob
	_beep -= delta
	if _beep <= 0.0:
		_beep = beep_time
		Sfx.play_at("countdown_tick", beacon.global_position, beep_volume_db, 1.5)
