extends Node3D
## Ecran du CDI (un open space de bureau) : salle d'attente (LOBBY), annonce de la manche
## (INTRO) et recherches sur les PC (RESEARCH).
##
## La salle (res://scenes/world/cdi_room.tscn) contient 8 postes. Chaque joueur recoit
## un poste selon son rang d'arrivee (Net.player_slot). Les avatars sont deja poses sur
## les postes dans la scene : on les affiche, on les colore, ou on les cache.
##
## On s'y promene a la premiere personne (noeud Walker, comme dans la salle de conference) :
##   - au LOBBY, la camera reste fixe (noeud LobbyCamera) : on ne marche pas ;
##   - en RESEARCH, chacun demarre assis devant son bureau (plein ecran). "Se lever" dans le
##     menu Demarrer le fait marcher dans la salle ; C pres de son poste le rassoit.
## Les ecrans des laptops ne montrent jamais le contenu d'un autre joueur : en RESEARCH,
## ceux des autres affichent un filtre de confidentialite sombre, et le sien une capture
## de son propre bureau prise sur sa machine (rien ne passe par le reseau).
## Derriere la porte du mur avant, une aile de bureaux generee (OfficeWing) : vide au LOBBY,
## semee d'objets (Items) en RESEARCH, a ramasser avec E. La graine vient de Game.wing_seed.
## La position de chacun part par Game.send_move ; les avatars des autres suivent.

## Duree du travelling de la vue d'ensemble vers le poste du joueur, en secondes.
@export var camera_move_time: float = 1.8
## Radians de rotation par pixel de souris (multiplie par le reglage du joueur).
@export var mouse_sensitivity: float = 0.0025
## Angle maximal vers le haut et vers le bas, en degres.
@export var pitch_limit: float = 75.0
## Distance a son poste (au fauteuil) en dessous de laquelle on peut s'y rasseoir, en metres.
@export var sit_distance: float = 1.4
## Recul du point ou l'on apparait debout, derriere le fauteuil de son poste, en metres.
@export var stand_offset: float = 0.75
## Vivacite avec laquelle les avatars des autres rattrapent leur position recue.
@export var remote_smoothing: float = 14.0
## Distance parcourue entre deux bruits de pas du joueur, en metres.
@export var step_length: float = 1.5
## Volume des bruits de pas, en dB.
@export var step_volume_db: float = -16.0
## Couleur des ecrans des autres joueurs pendant la recherche (filtre de confidentialite).
@export var privacy_color: Color = Color(0.03, 0.03, 0.05)

const MOVE_SEND_INTERVAL := 0.08

## Le joueur local marche (corps Walker actif) au lieu d'etre assis a son poste.
var _walking := false
var _pitch := 0.0
var _step_distance := 0.0
var _move_timer := 0.0
var _last_sent_move: Array = []
var _camera_tween: Tween
## id du joueur -> derniere position recue { "position", "yaw", "pitch", "seated" }.
var _remote: Dictionary = {}
## Avatar -> sa place d'origine dans la scene (Transform3D local), assis a son poste.
var _home: Dictionary = {}
## Avatar -> vrai tant qu'il se promene hors de son poste.
var _roaming: Dictionary = {}
## Numero de poste -> materiau d'origine de l'ecran de son laptop.
var _screen_materials: Dictionary = {}
var _privacy_material: StandardMaterial3D
var _wing: OfficeWing
var _wing_key := ""
var _toast_tween: Tween

@onready var _room: Node3D = %Room
@onready var _camera: Camera3D = %Camera
@onready var _walker: Walker = %Walker
@onready var _lobby_ui: Control = %LobbyUI
@onready var _intro: Control = %IntroCard
@onready var _desktop: Desktop = %Desktop
@onready var _walk_hud: Control = %WalkHud
@onready var _sit_pill: Control = %SitPill
@onready var _pick_pill: Control = %PickPill
@onready var _inventory_bar: Control = %InventoryBar
@onready var _inventory_items: Container = %Items
@onready var _found_toast: Label = %FoundToast
@onready var _round_label: Label = %RoundLabel
@onready var _role_label: Label = %RoleLabel
@onready var _theme_label: Label = %ThemeLabel
@onready var _subject_label: Label = %SubjectLabel


func _ready() -> void:
	Net.players_changed.connect(_refresh_avatars)
	Game.phase_changed.connect(_apply_phase)
	Game.brief_changed.connect(_fill_intro)
	Game.player_moved.connect(_on_player_moved)
	_desktop.stand_up_requested.connect(_stand_up)
	Game.wing_item_taken.connect(_on_wing_item_taken)
	Game.inventory_changed.connect(_refresh_inventory)
	_wing = OfficeWing.new()
	_wing.name = "Wing"
	_room.add_child(_wing)
	(%MoveKeysLabel as Label).text = TalkHud.move_keys_label()
	for slot in Net.MAX_PLAYERS:
		var avatar := _station_avatar(slot)
		if avatar != null:
			_home[avatar] = avatar.transform
		var screen := _station_screen(slot)
		if screen != null:
			_screen_materials[slot] = screen.material_override
	_privacy_material = StandardMaterial3D.new()
	_privacy_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_privacy_material.albedo_color = privacy_color
	# Le navigateur cache demarre des la salle d'attente : il sera pret pour la recherche.
	if DisplayServer.get_name() != "headless" and not Args.has("bot"):
		HiddenBrowser.start()
	_place_camera(_overview_transform())
	_apply_phase(Game.phase)


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _apply_phase(phase: Game.Phase) -> void:
	_lobby_ui.visible = phase == Game.Phase.LOBBY
	_intro.visible = phase == Game.Phase.INTRO
	# Chaque phase commence avec tout le monde a son poste.
	_remote.clear()
	_last_sent_move = []
	for avatar: Avatar in _home:
		_send_home(avatar)
	_set_walking(false)
	_refresh_screens()
	_build_wing()
	_refresh_inventory()
	match phase:
		Game.Phase.LOBBY:
			# Salle d'attente : vue fixe de la salle, la fenetre du lobby a droite.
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


# --- Marcher, s'asseoir ----------------------------------------------------------

## Passe le joueur local debout (corps actif, a cote de son poste) ou assis a son poste.
func _set_walking(walking: bool) -> void:
	_walking = walking
	var researching := Game.phase == Game.Phase.RESEARCH
	# Assis en recherche, le bureau couvre tout l'ecran : inutile de dessiner la salle.
	_desktop.visible = researching and not walking
	_room.visible = walking or not researching
	_walk_hud.visible = walking
	if not walking:
		_walker.set_active(false)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	var station := _station(Net.player_slot(Net.local_id()))
	var station_basis := station.global_basis if station != null else Basis()
	var feet := (station.global_position if station != null else Vector3.ZERO) + station_basis.z * stand_offset
	_pitch = -0.15
	_walker.set_active(true, feet, station_basis.get_euler().y)
	_place_camera(_walking_camera())


## "Se lever" du menu Demarrer : l'ecran de son laptop garde une image de son bureau.
func _stand_up() -> void:
	if _walking or Game.phase != Game.Phase.RESEARCH:
		return
	await RenderingServer.frame_post_draw  # le menu Demarrer vient de se fermer
	var shot := _desktop.capture_screen()
	if shot != null:
		shot.resize(640, maxi(640 * shot.get_height() / shot.get_width(), 1), Image.INTERPOLATE_BILINEAR)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_texture = ImageTexture.create_from_image(shot)
		var screen := _station_screen(Net.player_slot(Net.local_id()))
		if screen != null:
			screen.material_override = material
	_set_walking(true)
	Input.mouse_mode = _grab_mode()
	_refresh_avatars()


func _can_sit() -> bool:
	if not _walking or Game.phase != Game.Phase.RESEARCH:
		return false
	var station := _station(Net.player_slot(Net.local_id()))
	return station != null and _walker.global_position.distance_to(station.global_position) <= sit_distance


func _sit_down() -> void:
	_set_walking(false)
	_place_camera(_seat_camera_transform())
	_refresh_avatars()


func _grab_mode() -> Input.MouseMode:
	if Args.has("bot") or Args.has("no-grab"):
		return Input.MOUSE_MODE_VISIBLE
	return Input.MOUSE_MODE_CAPTURED


## Le regard a la souris passe avant tout le reste (_input et non _unhandled_input).
func _input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion == null or not _walking or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var turn := motion.relative * mouse_sensitivity * Profile.mouse_sensitivity
	_pitch = clampf(_pitch - turn.y, -deg_to_rad(pitch_limit), deg_to_rad(pitch_limit))
	_walker.yaw = wrapf(_walker.yaw - turn.x, -PI, PI)
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not _walking:
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed(&"toggle_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if captured else _grab_mode()
	elif event is InputEventMouseButton and event.pressed and not captured:
		# Clic dans la salle (pas sur une fenetre, qui l'aurait garde) : on reprend la souris.
		Input.mouse_mode = _grab_mode()
	elif event.is_action_pressed(&"talk_sit") and _can_sit():
		_sit_down()
	elif event.is_action_pressed(&"interact") and _can_pick() >= 0:
		Game.request_pickup(_can_pick())


func _process(delta: float) -> void:
	if not _walking:
		return
	# Un champ de texte a le clavier (lobby, reglages) : les lettres ne font pas marcher.
	var typing := get_viewport().gui_get_focus_owner() is LineEdit
	var mouse_free := Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	if mouse_free and not typing and _walker.wants_to_move() and DisplayServer.window_is_focused():
		Input.mouse_mode = _grab_mode()
	_walker.controls_enabled = not typing and (not mouse_free or _grab_mode() != Input.MOUSE_MODE_CAPTURED)
	if _camera_tween == null or not _camera_tween.is_running():
		_camera.global_transform = _walking_camera()
	_sit_pill.visible = _can_sit()
	_pick_pill.visible = _can_pick() >= 0
	_play_steps(delta)
	_update_remote_avatars(delta)
	_move_timer -= delta
	if _move_timer <= 0.0:
		_move_timer = MOVE_SEND_INTERVAL
		_send_move()


func _physics_process(delta: float) -> void:
	# Assis, on ne marche pas mais on voit quand meme les autres se promener.
	if not _walking:
		_update_remote_avatars(delta)
		_move_timer -= delta
		if _move_timer <= 0.0 and Game.phase == Game.Phase.RESEARCH:
			_move_timer = MOVE_SEND_INTERVAL
			_send_move()


func _play_steps(delta: float) -> void:
	if not _walker.is_on_floor():
		return
	_step_distance += Vector2(_walker.velocity.x, _walker.velocity.z).length() * delta
	if _step_distance >= step_length:
		_step_distance = 0.0
		Sfx.play_random("footstep", 4, step_volume_db)


## Envoie la position du joueur local, seulement quand elle a change.
func _send_move() -> void:
	var feet: Vector3 = _walker.global_position if _walking else Vector3.ZERO
	var yaw: float = _walker.yaw if _walking else 0.0
	var move := [feet.snappedf(0.01), snappedf(yaw, 0.005), snappedf(_pitch, 0.005), not _walking]
	if move == _last_sent_move:
		return
	_last_sent_move = move
	Game.send_move(feet, yaw, _pitch, not _walking)


# --- Avatars -------------------------------------------------------------------

func _refresh_avatars() -> void:
	var by_slot := {}
	for id in Net.player_ids():
		by_slot[Net.player_slot(id)] = id
	var first_person := Game.phase != Game.Phase.LOBBY or _walking
	for slot in Net.MAX_PLAYERS:
		var avatar := _station_avatar(slot)
		if avatar == null:
			continue
		var id: int = by_slot.get(slot, 0)
		# Le joueur local qui marche n'a pas de corps a lui : il voit par ses yeux.
		avatar.visible = id != 0 and not (_walking and id == Net.local_id())
		if id == 0:
			continue
		avatar.player_color = Net.player_color(id)
		avatar.display_name = Net.player_name(id)
		avatar.set_hat(StringName(Net.player_hat(id)))
		avatar.emoji = Net.player_emoji(id)
		avatar.set_typing(Game.phase == Game.Phase.RESEARCH and not bool(_roaming.get(avatar, false)))
		avatar.set_body_visible(not (first_person and id == Net.local_id()))


func _station(slot: int) -> Node3D:
	return _room.get_node_or_null("Stations/Station%d" % slot) as Node3D


func _station_avatar(slot: int) -> Avatar:
	return _room.get_node_or_null("Stations/Station%d/Avatar" % slot) as Avatar


func _station_screen(slot: int) -> MeshInstance3D:
	return _room.get_node_or_null("Stations/Station%d/ScreenMesh" % slot) as MeshInstance3D


## Ecrans des laptops : en recherche, ceux des autres passent au filtre de confidentialite.
## Hors recherche, tout le monde a le fond d'ecran d'origine (il n'y a rien a cacher).
func _refresh_screens() -> void:
	var own := Net.player_slot(Net.local_id())
	for slot: int in _screen_materials:
		var screen := _station_screen(slot)
		var hidden := Game.phase == Game.Phase.RESEARCH and slot != own
		screen.material_override = _privacy_material if hidden else _screen_materials[slot]


## Remet un avatar assis a son poste.
func _send_home(avatar: Avatar) -> void:
	_roaming[avatar] = false
	avatar.transform = _home[avatar]
	avatar.set_walking(0.0)
	avatar.set_pose(&"sit")
	avatar.set_look(0.0, 0.0)
	avatar.set_typing(Game.phase == Game.Phase.RESEARCH)


## Pose un avatar debout a un endroit de la salle, tourne vers `yaw`.
func _place(avatar: Avatar, feet: Vector3, yaw: float, pitch: float, walk_amount: float) -> void:
	if not bool(_roaming.get(avatar, false)):
		_roaming[avatar] = true
		avatar.set_typing(false)
		avatar.set_pose(&"stand")
	avatar.global_transform = Transform3D(Basis(Vector3.UP, yaw), feet)
	avatar.set_look(0.0, pitch)
	avatar.set_walking(walk_amount)


func _on_player_moved(player_id: int, feet: Vector3, yaw: float, pitch: float, seated: bool) -> void:
	_remote[player_id] = {"position": feet, "yaw": yaw, "pitch": pitch, "seated": seated}


## Les avatars des autres rattrapent en douceur la derniere position recue.
func _update_remote_avatars(delta: float) -> void:
	var weight := 1.0 - exp(-remote_smoothing * delta)
	for id: int in _remote:
		if id == Net.local_id() or not Net.players.has(id):
			continue
		var avatar := _station_avatar(Net.player_slot(id))
		if avatar == null:
			continue
		var state: Dictionary = _remote[id]
		if bool(state["seated"]):
			if bool(_roaming.get(avatar, false)):
				_send_home(avatar)
			continue
		var target: Vector3 = state["position"]
		if not bool(_roaming.get(avatar, false)):
			# Il vient de se lever : il apparait directement la ou il est.
			_place(avatar, target, float(state["yaw"]), float(state["pitch"]), 0.0)
			continue
		var before := avatar.global_position
		var feet := before.lerp(target, weight)
		var yaw := lerp_angle(avatar.global_rotation.y, float(state["yaw"]), weight)
		var speed := Vector2(feet.x - before.x, feet.z - before.z).length() / maxf(delta, 0.0001)
		_place(avatar, feet, yaw, float(state["pitch"]), clampf(speed / _walker.walk_speed, 0.0, 1.0))


# --- Camera --------------------------------------------------------------------

func _overview_transform() -> Transform3D:
	var overview := _room.get_node_or_null("OverviewCamera") as Node3D
	return overview.global_transform if overview != null else _camera.global_transform


## Vue fixe de la salle d'attente, la fenetre du lobby a droite (noeud LobbyCamera).
func _lobby_transform() -> Transform3D:
	var lobby := _room.get_node_or_null("LobbyCamera") as Node3D
	return lobby.global_transform if lobby != null else _overview_transform()


func _seat_camera_transform() -> Transform3D:
	var point := _room.get_node_or_null("Stations/Station%d/CameraPoint" % Net.player_slot(Net.local_id())) as Node3D
	return point.global_transform if point != null else _overview_transform()


## Camera a hauteur d'yeux du corps qui marche, tournee selon le regard.
func _walking_camera() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, _walker.yaw) * Basis(Vector3.RIGHT, _pitch), _walker.get_eye_position())


func _place_camera(target: Transform3D) -> void:
	if _camera_tween != null:
		_camera_tween.kill()
	_camera.global_transform = target


func _move_camera(target: Transform3D) -> void:
	if _camera_tween != null:
		_camera_tween.kill()
	_camera_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_camera_tween.tween_property(_camera, "global_transform", target, camera_move_time)


# --- Aile de bureaux et objets ----------------------------------------------------

## L'aile du LOBBY est toujours la meme et vide ; chaque manche a la sienne, avec ses objets.
func _build_wing() -> void:
	var with_items := Game.phase != Game.Phase.LOBBY
	var layout_seed := Game.wing_seed if with_items else 7
	var key := "%d:%s" % [layout_seed, with_items]
	if key == _wing_key:
		return
	_wing_key = key
	_wing.build(layout_seed, with_items, Game.wing_taken)


## Emplacement de l'objet a portee de main du joueur local, ou -1.
func _can_pick() -> int:
	if not _walking or Game.phase != Game.Phase.RESEARCH or Game.inventory.size() >= Items.CAPACITY:
		return -1
	return _wing.pickup_near(_walker.global_position)


func _on_wing_item_taken(index: int, player_id: int) -> void:
	var item := _wing.item_at(index)
	_wing.remove_pickup(index)
	if player_id != Net.local_id() or item == &"":
		return
	Sfx.play("notify")
	_found_toast.text = tr("You found: %s") % tr(Items.display_name(item))
	_found_toast.visible = true
	_found_toast.modulate.a = 1.0
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.0)
	_toast_tween.tween_property(_found_toast, "modulate:a", 0.0, 0.5)


## Les objets portes, en icones a cote des aides de deplacement.
func _refresh_inventory() -> void:
	for child in _inventory_items.get_children():
		child.queue_free()
	for item in Game.inventory:
		var icon := TextureRect.new()
		icon.texture = Items.icon(item)
		icon.custom_minimum_size = Vector2(38, 38)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_inventory_items.add_child(icon)
	_inventory_bar.visible = not Game.inventory.is_empty()
