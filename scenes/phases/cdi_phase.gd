extends Node3D
## Ecran du CDI : salle d'attente (LOBBY), annonce de la manche (INTRO) et
## recherches sur les PC (RESEARCH).
##
## La salle (res://scenes/world/cdi_room.tscn) contient 8 postes. Chaque joueur recoit
## un poste selon son rang d'arrivee (Net.player_slot). Les avatars sont deja poses sur
## les postes dans la scene : on les affiche, on les colore, ou on les cache.

## Duree du travelling de la vue d'ensemble vers le poste du joueur, en secondes.
@export var camera_move_time: float = 1.8
@onready var _room: Node3D = %Room
@onready var _camera: Camera3D = %Camera
@onready var _lobby_ui: Control = %LobbyUI
@onready var _intro: Control = %IntroCard
@onready var _desktop: Desktop = %Desktop
@onready var _round_label: Label = %RoundLabel
@onready var _role_label: Label = %RoleLabel
@onready var _theme_label: Label = %ThemeLabel
@onready var _subject_label: Label = %SubjectLabel


func _ready() -> void:
	Net.players_changed.connect(_refresh_avatars)
	Game.phase_changed.connect(_apply_phase)
	Game.brief_changed.connect(_fill_intro)
	# Le navigateur cache demarre des la salle d'attente : il sera pret pour la recherche.
	if DisplayServer.get_name() != "headless" and not Args.has("bot"):
		HiddenBrowser.start()
	_place_camera(_overview_transform())
	_apply_phase(Game.phase)


func _apply_phase(phase: Game.Phase) -> void:
	_lobby_ui.visible = phase == Game.Phase.LOBBY
	_intro.visible = phase == Game.Phase.INTRO
	var researching := phase == Game.Phase.RESEARCH
	_desktop.visible = researching
	# Le bureau couvre tout l'ecran : inutile de dessiner la salle derriere.
	_room.visible = not researching
	match phase:
		Game.Phase.LOBBY:
			_place_camera(_lobby_transform())
		Game.Phase.INTRO:
			_fill_intro()
			_move_camera(_seat_camera_transform())
		Game.Phase.RESEARCH:
			_place_camera(_seat_camera_transform())
			_desktop.start_session()
	_refresh_avatars()


func _fill_intro() -> void:
	_round_label.text = tr("ROUND %d / %d") % [Game.round_index + 1, Game.rounds_total]
	# Le moins de texte possible : le theme en gros, le sujet en dessous.
	if Game.is_larper:
		_role_label.text = tr("YOU ARE THE LARPER")
		_theme_label.text = tr("Sabotage the others")
		_subject_label.text = ""
	else:
		_role_label.text = Game.theme
		_theme_label.text = tr("Your topic")
		_subject_label.text = Game.subject
	_subject_label.visible = not _subject_label.text.is_empty()


# --- Avatars -------------------------------------------------------------------

func _refresh_avatars() -> void:
	var by_slot := {}
	for id in Net.player_ids():
		by_slot[Net.player_slot(id)] = id
	var first_person := Game.phase != Game.Phase.LOBBY
	for slot in Net.MAX_PLAYERS:
		var avatar := _room.get_node_or_null("Stations/Station%d/Avatar" % slot) as Avatar
		if avatar == null:
			continue
		avatar.visible = by_slot.has(slot)
		if not by_slot.has(slot):
			continue
		var id: int = by_slot[slot]
		avatar.player_color = Net.player_color(id)
		avatar.display_name = Net.player_name(id)
		avatar.set_hat(StringName(Net.player_hat(id)))
		avatar.emoji = Net.player_emoji(id)
		avatar.set_typing(Game.phase == Game.Phase.RESEARCH)
		avatar.set_body_visible(not (first_person and id == Net.local_id()))


# --- Camera --------------------------------------------------------------------

func _overview_transform() -> Transform3D:
	var overview := _room.get_node_or_null("OverviewCamera") as Node3D
	return overview.global_transform if overview != null else _camera.global_transform


## Vue de la salle d'attente : la salle cadree a gauche, la fenetre du lobby etant a droite
## de l'ecran (noeud LobbyCamera de la salle, reglable dans l'editeur).
func _lobby_transform() -> Transform3D:
	var lobby := _room.get_node_or_null("LobbyCamera") as Node3D
	return lobby.global_transform if lobby != null else _overview_transform()


func _seat_camera_transform() -> Transform3D:
	var point := _room.get_node_or_null("Stations/Station%d/CameraPoint" % Net.player_slot(Net.local_id())) as Node3D
	return point.global_transform if point != null else _overview_transform()


func _place_camera(target: Transform3D) -> void:
	_camera.global_transform = target


func _move_camera(target: Transform3D) -> void:
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_camera, "global_transform", target, camera_move_time)
