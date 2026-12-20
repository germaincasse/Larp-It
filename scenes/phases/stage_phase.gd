extends Node3D
## Ecran de la conference : exposes (TALK_INTRO, TALK), vote, resultats, classement final.
##
## La scene (res://scenes/world/ted_stage.tscn) contient 8 sieges de public avec leur
## avatar, et un `SpeakerAvatar` sur scene qui prend l'apparence de l'orateur. Aucun
## avatar n'est cree en jeu : ce sont ces noeuds-la qu'on habille et qu'on deplace.
##
## Pendant un expose, tout le monde joue a la premiere personne, souris capturee :
##   - l'orateur demarre sur scene, micro en main. En visant l'ecran geant et en
##     maintenant le clic, il dessine dessus (les traits partent par Game.send_stroke).
##   - le public demarre assis et voit la scene habillee comme un direct. Il peut lancer
##     des objets sur l'orateur (clic droit, touches 1 a 4 pour choisir : voir ThrowableDef)
##     et buzzer a son pupitre (clic gauche).
##   - tout le monde peut se lever et marcher dans la salle ou sur la scene (noeud
##     Walker), prendre le logo LARP IT (clic gauche, clic droit pour le lancer), et sortir
##     son telephone (F, ou clic droit pour l'orateur) pour relire ses notes. Telephone sorti, on
##     ne marche plus. R le tourne (ou le sort tourne) : les autres le voient a l'horizontale.
##   - le telephone du larpeur a ses applis (PhoneApps) : sorti, la souris y reste enfermee
##     (_phoning) et le regard ne tourne plus. Tourne, il y a son PC (bouton Close : il le range).
## La position de chacun part par Game.send_move ; les avatars des autres suivent.

enum View { OVERVIEW, PLAY }

## Radians de rotation par pixel de souris (multiplie par le reglage du joueur).
@export var mouse_sensitivity: float = 0.0025
## Angle maximal de rotation de la tete d'un spectateur assis, de chaque cote, en degres.
@export var seat_yaw_limit: float = 115.0
## Angle maximal vers le haut et vers le bas, en degres.
@export var pitch_limit: float = 75.0
## Epaisseur du feutre sur l'ecran geant, en pixels de l'ecran.
@export var marker_width: float = 8.0
## Volume du bruit du feutre, en dB.
@export var marker_volume_db: float = -12.0
## Duree du mouvement de camera entre deux points de vue, en secondes.
@export var camera_move_time: float = 0.9

@export_group("Deplacement")
## Vivacite avec laquelle les avatars des autres rattrapent leur position recue. Plus
## c'est grand, plus ils collent au reseau (et saccadent s'il est mauvais).
@export var remote_smoothing: float = 14.0

@export_group("Lancers")
## Scene d'un objet en vol (res://scenes/talk/projectile.tscn).
@export var projectile_scene: PackedScene
## Delai entre deux lancers du joueur, en secondes.
@export var throw_cooldown: float = 5.0
## Point de depart d'un lancer par rapport a la camera : a droite, un peu bas, devant.
@export var throw_offset: Vector3 = Vector3(0.25, -0.2, -0.5)
## Un objet recu pousse le joueur touche (m/s par m/s de l'objet, a l'horizontale) : pour le fun.
@export var hit_shove: float = 0.45
## Peau de banane posee (ThrowableDef.slippery) : on glisse dessus a moins de tant de metres de ses
## pieds, projete vers l'avant a tant de m/s.
@export var slip_radius: float = 0.45
@export var slip_speed: float = 6.0

@export_group("Bruits de pas")
## Distance parcourue entre deux bruits de pas du joueur, en metres.
@export var step_length: float = 1.5
## Volume des bruits de pas, en dB.
@export var step_volume_db: float = -16.0

@export_group("Buzzers")
## Les pupitres (BuzzerStand) forment un arc de ce rayon autour de l'orateur (SpeakerSpot),
## tournes vers lui, l'ouverture cote ecran geant. En metres.
@export var stand_radius: float = 4.5
## Ouverture de l'arc, en degres : les pupitres du public s'y repartissent a egale distance.
@export var stand_arc_degrees: float = 160.0
## Avancee de scene en demi-cercle, centree sur l'orateur, pour porter l'arc : rayon en metres.
@export var apron_radius: float = 5.6
## Le spectateur commence l'expose a cette distance derriere son pupitre, en metres.
@export var stand_back: float = 0.55
## Vote : rayon du cercle des joueurs sur scene (metres), selon leur nombre.
@export var vote_circle_radius: Vector2 = Vector2(1.3, 2.4)
## Distance a son pupitre en dessous de laquelle on peut buzzer, en metres.
@export var buzz_distance: float = 1.4
## Portee (m) du viseur pour toucher son buzzer.
@export var buzz_reach: float = 2.2
## Le viseur doit tomber a moins de tant (m) du centre du bouton.
@export var buzz_aim_radius: float = 0.3
@export_group("Public anonyme")
## Part des sieges occupes par des figurants anonymes au premier rang et au dernier.
@export_range(0.0, 1.0) var extra_fill_front: float = 0.7
@export_range(0.0, 1.0) var extra_fill_back: float = 0.3
## Ecart de probabilite selon que le voisin de rangee est assis ou non : des petits groupes.
@export_range(0.0, 0.5) var extra_grouping: float = 0.12
## Figurants qui sautent de joie quand un objet touche l'orateur.
@export var extra_cheers: int = 8

@export_group("Logo LARP IT")
## Fixe (playtest du 2026-12-18) : le public ne le prend plus pour le promener pendant les exposes,
## ca distrayait tout le monde. Il reste solide : on ne le traverse pas.
@export var logo_movable: bool = false
## Masse du logo : en marchant dedans, on le pousse a peine.
@export var logo_mass: float = 400.0
## Portee pour l'attraper, depuis les yeux, en metres.
@export var logo_reach: float = 3.0
## Vitesse de marche quand on le porte (part de la vitesse normale).
@export var logo_walk_scale: float = 0.4
## Vivacite avec laquelle il suit les mains (bas : il traine, il est lourd).
@export var logo_follow: float = 3.0
## Vitesse d'un lancer, en m/s (lourd : il ne va pas loin).
@export var logo_throw_speed: float = 3.0
## Porte, son centre est a tant de metres des yeux, dans la direction du regard.
@export var logo_hold_distance: float = 2.2
## Hauteur de sa base sous les yeux quand on regarde droit devant, en metres (presque au sol).
@export var logo_hold_low: float = 1.5
## Rayon du corps autour des yeux : en regardant a ses pieds, le logo reste devant. Plus large
## que le corps : le logo est presque aussi haut que le joueur, colle a lui il remplirait
## l'ecran.
@export var logo_body_radius: float = 0.6

## Cartes du mode "Larper + Accomplice" (ecrire, role, notes, debat).
const AccompliceHudScript := preload("res://scenes/phases/accomplice_hud.gd")
const ResultsScript := preload("res://scenes/results/results_ui.gd")
## Mode complice : phases jouees debout en cercle sur scene, chacun derriere son pupitre.
const CIRCLE_PHASES: Array[Game.Phase] = [Game.Phase.WRITE, Game.Phase.INTRO, Game.Phase.ANSWERS,
	Game.Phase.DEBATE, Game.Phase.VOTE]
## Rayon (m) du cercle des joueurs du mode complice : 1.6 + 0.25 par joueur, borne. Plus large
## que le cercle de vote : les pupitres des voisins ne bouchent pas la vue.
const CIRCLE_RADIUS_MIN := 2.4
const CIRCLE_RADIUS_MAX := 3.6
## Camera du cercle : un peu derriere et au-dessus des yeux, vers ce point du centre (hauteur
## en m), pour voir son propre buzzer en bas de l'ecran et les autres par-dessus leurs pupitres.
const CIRCLE_LOOK_HEIGHT := 0.7
const CIRCLE_CAMERA_BACK := 0.45
const CIRCLE_CAMERA_UP := 0.35

const MOVE_SEND_INTERVAL := 0.08
const STROKE_SEND_INTERVAL := 0.06
## Duree pendant laquelle un trait recu fait entendre le feutre, en ms (gigue reseau comprise).
const STROKE_HEARD_MSEC := 250
const SLOT_ACTIONS: Array[StringName] = [&"slot_1", &"slot_2", &"slot_3", &"slot_4", &"slot_5", &"slot_6", &"slot_7", &"slot_8"]
## Mots du chat Twitch qui font lancer un objet au spectateur sur l'orateur (le premier trouve).
const CHAT_THROWS: Dictionary = {
	"tomato": &"tomato", "tomatoes": &"tomato", "flower": &"rose", "flowers": &"rose",
	"rose": &"rose", "roses": &"rose", "paper": &"paper_ball", "banana": &"banana", "bananas": &"banana",
}
## Un lancer par spectateur toutes les CHAT_THROW_COOLDOWN s, et au plus CHAT_THROW_MAX objets
## en vol : un gros chat ne noie pas la salle sous les tomates.
const CHAT_THROW_COOLDOWN := 15.0
const CHAT_THROW_MAX := 40

var _view := View.OVERVIEW
## Mode complice : camera a sa place dans le cercle, son propre corps cache.
var _circle_view := false
## Cartes du mode complice (AccompliceHudScript).
var _accomplice_hud: Control
## Le joueur local est assis sur son siege (jamais vrai pour l'orateur).
var _seated := false
var _seat: Node3D
var _anchor := Transform3D.IDENTITY
## Assis : angle de la tete par rapport au siege. Debout, c'est Walker.yaw qui compte.
var _yaw := 0.0
var _pitch := 0.0
var _camera_tween: Tween

var _marker_color := 0
var _drawing := false
var _stroke_begins := true
var _pending := PackedVector2Array()
var _last_point := Vector2.INF
var _stroke_timer := 0.0
## Fin (Time.get_ticks_msec) du bruit de feutre declenche par le dernier trait recu.
var _heard_stroke_until := 0
var _move_timer := 0.0
var _last_sent_move: Array = []

var _item := 0
var _step_distance := 0.0
var _throw_ready_at := 0
## Etch-a-Sketch (orateur) : secondes depuis le dernier effacement de l'ecran geant.
var _etch_timer := 0.0
## Defi de la roue (TalkEvents.PROMPTS) : celui de l'expose en cours est deja arrive.
var _prompt_shown := false
## Ammo Limit : lancers du joueur local pendant l'expose en cours.
var _ammo_used := 0
var _base_walk_speed := 0.0
## Le logo LARP IT, objet lourd qu'on peut prendre (seul meuble mobile de la salle : index 0).
var _logo: MovableProp
var _holding_logo := false
## Renverse par un objet : on ne retombe pas avant KO_COOLDOWN s apres s'etre releve.
const KO_COOLDOWN := 3.0
## Duree du retour de la vue aux yeux apres un renversement.
const KO_RECOVER_TIME := 0.4
## Avatar -> heure (ms) jusqu'a laquelle il ne peut plus etre renverse.
var _ko_immune_until: Dictionary = {}
var _ko_recover := 0.0
## Tout le public a buzze : la mort de l'orateur en cours (null sinon), et la vue qu'il en a, de face.
var _death: SpeakerDeath
var _death_view := Transform3D.IDENTITY
var _red_left := 0.0
## Secousse de la vue (0 : aucune), qui retombe toute seule.
var _shake := 0.0
## Spectateurs dont une rose a deja rapporte des points pendant l'expose en cours.
var _gift_from: Array[int] = []
## Resultats : projecteur qui cherche le larpeur parmi les joueurs, et sa mise en scene en cours.
var _finder: SpotLight3D
var _reveal_tween: Tween
## Le larpeur demasque, tant que tout le monde peut lui lancer des tomates (null sinon).
var _pilloried: Avatar
## Buzzer entoure (vise et a portee), pour retirer le contour quand on ne le vise plus.
var _outlined_buzzer: MeshInstance3D
var _logo_basis := Basis.IDENTITY
## Sleepy Eyes : voile noir par-dessus tout l'affichage.
var _sleep_shade: ColorRect
## Fin d'un expose : nom de l'orateur et points gagnes, avant l'annonce suivante (Game.talk_gain).
var _gain_box: CenterContainer
var _gain_card: PanelContainer
var _gain_label: Label
## Sous le total : les oui / non du public quand l'expose avait un defi (JUDGE).
var _gain_detail: Label
var _gain_tween: Tween
## JUDGE : carte ou le public dit si l'orateur a tenu son defi (l'orateur attend le verdict).
var _judge_box: CenterContainer
var _judge_kind: Label
var _judge_title: Label
var _judge_line: Label
var _judge_buttons: HBoxContainer
var _judge_status: Label
## Blackout, Disco, Grayscale : lumieres de la salle -> [visible, couleur] d'origine.
var _lights: Dictionary = {}
var _env: Environment
var _env_saturation := 1.0
var _env_ambient := 1.0
## Larper's Choice : boutons du larpeur sur la carte d'annonce, un par evenement.
var _event_picker: HFlowContainer
## Pupitres a buzzer, un par place de joueur (Net.player_slot).
var _stands: Array[BuzzerStand] = []
## Spectateurs Twitch assis dans les rangees (_row_seats).
var _crowd: ChatterCrowd
## Pseudo Twitch -> [index de son siege dans _crowd, sa chaine].
var _chatter_seats: Dictionary = {}
## Index de siege -> pseudo assis.
var _taken: Dictionary = {}
## Pseudo Twitch -> heure (ms) ou il peut relancer (CHAT_THROWS).
var _chatter_throw_at: Dictionary = {}
## (id du spectateur) -> son pupitre pour l'expose en cours (_layout_stands).
var _stand_by_id: Dictionary = {}
## Centre de l'arc : les pieds de l'orateur au depart, dans le repere de la salle.
var _stand_center := Vector3(0.0, 1.0, 2.4)

## Lancers : menu radial, objets en vol.
var _fx: ItemEffects
## Roue des evenements (TalkEvents) sur la carte d'annonce, et ce qu'elle a tire pour la manche.
var _wheel: EventWheel
var _event_name: Label
var _event_text: Label

## Habillage Office (maquettes B-Stage, BC-TalkIntro) : barre du haut, bandeau d'infos,
## carte "Larp Live — up next", carte d'attente.
var _bar: OfficeBar
var _leave_button: Button
var _band: OfficeBand
var _band_clock: Label  ## case sombre du bandeau : temps restant de la phase (null : aucune)
var _band_voted: Label  ## VOTE / JUDGE : votes recus
var _intro_card: Control
var _intro_queue: GridContainer
var _intro_avatar: Panel
var _intro_name: Label
var _intro_subject: Label
var _intro_swapped: Label  ## l'orateur seul voit que son sujet a ete echange
## Revenu en pleine manche (Game.is_spectating) : "Back next round" jusqu'a la suivante.
var _wait_card: Control

## id du joueur -> vrai s'il a son telephone sorti.
var _phones_up: Dictionary = {}
## id du joueur -> vrai s'il tient son telephone tourne (le larpeur sur son PC).
var _phones_sideways: Dictionary = {}
## id du joueur -> derniere position recue { "position", "yaw", "pitch", "seated" }.
var _remote: Dictionary = {}
## id du joueur -> metres marches par son avatar depuis son dernier bruit de pas.
var _remote_steps: Dictionary = {}
## Avatar -> sa place d'origine dans la scene (Transform3D local).
var _home: Dictionary = {}
## Avatar -> vrai tant qu'il se promene hors de sa place.
var _roaming: Dictionary = {}

@onready var _stage: Node3D = %Stage
@onready var _camera: Camera3D = %Camera
@onready var _walker: Walker = %Walker
@onready var _projectile_root: Node3D = %Projectiles
@onready var _hud: TalkHud = %TalkHud
@onready var _vote_ui: Control = %VoteUI
@onready var _results_ui: Control = %ResultsUI
@onready var _final_ui: Control = %FinalUI
@onready var _phone: Phone = %Phone
@onready var _overlay_crosshair: Control = %StreamOverlay.get_node("Crosshair")

@onready var _screen_mesh: MeshInstance3D = _stage.get_node_or_null("BigScreen/ScreenMesh")
@onready var _speaker_avatar: Avatar = _stage.get_node_or_null("SpeakerAvatar")


func _ready() -> void:
	Net.players_changed.connect(_refresh_avatars)
	Game.phase_changed.connect(_apply_phase)
	Game.player_moved.connect(_on_player_moved)
	Game.item_thrown.connect(_on_item_thrown)
	Game.phone_updated.connect(_on_phone_updated)
	Game.question_changed.connect(_on_question_changed)
	_phone.sideways_changed.connect(_on_phone_sideways)
	_phone.exit_requested.connect(_toggle_phone)
	Game.player_returned.connect(_on_player_returned)
	Game.whiteboard_stroke.connect(_on_stroke_heard)
	Game.buzzers_changed.connect(func() -> void:
		# Discret : un buzz ne doit pas couvrir l'orateur (retour du playtest 2026-12).
		Sfx.play("buzzer", -14.0)
		_refresh_stands())
	Net.players_changed.connect(_refresh_stands)
	_build_office()
	_build_item_fx()
	_build_stands()
	_build_logo()
	_setup_crowd()
	_base_walk_speed = _walker.walk_speed
	_sleep_shade = ColorRect.new()
	_sleep_shade.color = Color.BLACK
	_sleep_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sleep_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sleep_shade.hide()
	_hud.get_parent().add_child(_sleep_shade)
	# Carte Office flottante, centree.
	_gain_box = CenterContainer.new()
	_gain_box.theme = Office.theme()
	_gain_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gain_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_gain_box.hide()
	_gain_card = PanelContainer.new()
	_gain_card.add_theme_stylebox_override("panel", Office.floating(Office.PANEL, 18))
	_gain_card.custom_minimum_size = Vector2(560, 0)
	_gain_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gain_card.resized.connect(func() -> void: _gain_card.pivot_offset = _gain_card.size / 2.0)
	_gain_box.add_child(_gain_card)
	var gain_rows := VBoxContainer.new()
	_gain_card.add_child(gain_rows)
	_gain_label = Label.new()
	_gain_label.add_theme_font_override("font", Office.font(700, true))
	_gain_label.add_theme_font_size_override("font_size", 96)
	_gain_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gain_rows.add_child(_gain_label)
	_gain_detail = Label.new()
	_gain_detail.add_theme_font_override("font", Office.font(600))
	_gain_detail.add_theme_font_size_override("font_size", 34)
	_gain_detail.add_theme_color_override("font_color", Office.AMBER_TEXT)
	_gain_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gain_rows.add_child(_gain_detail)
	_hud.get_parent().add_child(_gain_box)
	_build_judge_card()
	_finder = SpotLight3D.new()
	_finder.spot_angle = 9.0
	_finder.spot_range = 16.0
	_finder.light_energy = 14.0
	_finder.light_color = Color(1.0, 0.97, 0.88)
	_finder.position = Vector3(0.0, 9.0, -4.0)
	_finder.visible = false
	_stage.add_child(_finder)
	_results_ui.connect(&"step_shown", _on_results_step)
	_results_ui.connect(&"tomato_wanted", _throw_at_larper)
	_accomplice_hud = AccompliceHudScript.new() as Control
	_accomplice_hud.theme = Office.theme()
	_hud.get_parent().add_child(_accomplice_hud)
	for light in _stage.get_node("Lights").find_children("*", "Light3D", true, false):
		_lights[light] = [light.visible, (light as Light3D).light_color]
	var world_env := _stage.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env != null:
		_env = world_env.environment
		_env_saturation = _env.adjustment_saturation
		_env_ambient = _env.ambient_light_energy
	for slot in Net.MAX_PLAYERS:
		var avatar := _seat_avatar(slot)
		if avatar != null:
			_home[avatar] = avatar.transform
	if _speaker_avatar != null:
		_home[_speaker_avatar] = _speaker_avatar.transform
	_camera.global_transform = _overview_transform()
	_apply_phase(Game.phase)


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.stop_loop("marker_draw_loop")
	# Hors de la salle, plus d'effet de la roue : voix normales, son remis.
	AudioServer.set_bus_mute(0, false)
	for id in Net.player_ids():
		Voice.set_effect(id)
	_set_lighting(false, false)  # l'Environment est une ressource partagee


# =============================================================================
# Phases
# =============================================================================

func _apply_phase(phase: Game.Phase) -> void:
	_stop_drawing()
	_circle_view = false
	# Chaque expose commence telephones ranges et tout le monde a sa place.
	_phones_up.clear()
	_phones_sideways.clear()
	_remote.clear()
	_etch_timer = 0.0
	_prompt_shown = false
	# Sujet echange par le larpeur : l'orateur l'apprend a l'annonce, puis sur son telephone.
	_phone.prompt = "%s\n%s" % [tr("Your subject was swapped!"), tr("Your notes are about: %s") % Game.subject] \
		if Game.is_subject_swapped() else ""
	_ammo_used = 0
	_gift_from.clear()
	_fx.reset()
	_end_death()
	_end_reveal()
	_drop_logo(Vector3.ZERO)
	_walker.set_active(false)
	_seated = false
	for avatar: Avatar in _home:
		_send_home(avatar)
	_phone.set_raised(false, false)
	# Revenu en pleine manche : il regarde (vue d'ensemble), sans telephone, buzzer ni vote.
	var watching := Game.is_spectating()
	_wait_card.visible = watching
	_phone.visible = _playing() and not watching
	_intro_card.visible = phase == Game.Phase.TALK_INTRO
	# Debat du mode complice : meme habillage que le public d'un expose (direct, chat, rappels).
	_hud.visible = _playing() and not watching
	_vote_ui.visible = phase == Game.Phase.VOTE and not watching
	_results_ui.visible = phase == Game.Phase.RESULTS
	_final_ui.visible = phase == Game.Phase.FINAL
	_refresh_office(phase)
	_judge_box.visible = false
	if phase == Game.Phase.JUDGE:
		_fill_judge()
	_show_gain()
	_layout_stands()  # avant _enter_play : chacun commence derriere son pupitre
	match phase:
		Game.Phase.TALK_INTRO:
			_fill_intro_queue()
			_show_intro_name(Game.talk_index > 0 and TalkEvents.current() == TalkEvents.VPN)
			_intro_subject.text = Game.speaker_subject
			_intro_swapped.visible = Game.is_subject_swapped()
			_show_overview()
			# Sons doux (retour de Germain) : un petit pizzicato, les applaudissements loin derriere.
			Sfx.play("talk_start", -8.0)
			Sfx.play("applause", -18.0)
			# La roue est tombee sur Larper's Choice au debut de la manche : il choisit avant le premier expose.
			_event_picker.visible = Game.talk_index == 0 and Game.is_larper \
				and TalkEvents.id_at(Game.round_event) == TalkEvents.LARPER_CHOICE
			# Seulement les autres parts de la roue de la manche.
			var choices := TalkEvents.pickable(Game.wheel_events)
			for button: Button in _event_picker.get_children():
				button.set_pressed_no_signal(false)
				button.visible = button.get_index() in choices
			_wheel.show_at(Game.round_event)  # deja tournee pendant l'annonce de la manche (CdiPhase)
		# Debat du mode complice : comme un expose sans orateur, chacun part de son pupitre du cercle.
		Game.Phase.TALK, Game.Phase.DEBATE:
			if watching:
				_show_overview()
			else:
				_enter_play()
		Game.Phase.WRITE, Game.Phase.INTRO, Game.Phase.ANSWERS:
			_enter_circle()  # seulement en mode complice : sinon ces phases sont dans la salle des PC
		Game.Phase.VOTE when Game.accomplice_round:
			_enter_circle()
		# Resultats : le cercle du vote reste en place, le larpeur y sera revele (_on_results_step).
		Game.Phase.VOTE, Game.Phase.RESULTS:
			_form_vote_circle()
			_view = View.OVERVIEW
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			_move_camera(_vote_view(), camera_move_time)
		_:
			_show_overview()
	_refresh_avatars()
	_apply_round_event()
	_refresh_stands()  # VPN ON s'applique seulement maintenant (phase TALK)


func _show_overview() -> void:
	_view = View.OVERVIEW
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_move_camera(_overview_transform(), camera_move_time)


## Debut d'un expose : l'orateur est debout sur scene, le public assis a sa place.
func _enter_play() -> void:
	_view = View.PLAY
	_yaw = 0.0
	_pitch = 0.0
	_last_sent_move = []
	var forced := _items().map(func(d: ThrowableDef) -> StringName: return d.id).find(TalkEvents.forced_item())
	_select_item(maxi(forced, 0))
	_marker_color = TalkEvents.mono_color(Game.round_index) if TalkEvents.active(TalkEvents.MONOCHROME) else 0
	_hud.set_marker_color(_marker_color)
	if Game.is_local_speaker():
		_seat = null
		var spot := _stage.get_node_or_null("SpeakerSpot") as Node3D
		var feet := spot.global_position if spot != null else Vector3.ZERO
		_walker.set_active(true, feet, spot.global_rotation.y if spot != null else 0.0)
		_update_local_avatar()
		_move_camera(_walking_camera(), camera_move_time)
	else:
		var slot := Net.player_slot(Net.local_id())
		_seat = _stage.get_node_or_null("Audience/Seat%d" % slot) as Node3D
		_anchor = _marker_transform("Audience/Seat%d/CameraPoint" % slot)
		# Debout derriere son pupitre, face a l'orateur (Glued Seats : colle a son pupitre).
		var stand: BuzzerStand = _stand_by_id.get(Net.local_id())
		if stand == null:
			_seated = _seat != null
			_move_camera(_seat_camera(), camera_move_time)
		else:
			# Le devant du pupitre (+Z) regarde l'orateur ; le joueur, derriere, regarde pareil.
			_walker.set_active(true, _stand_spot(stand), stand.global_rotation.y + PI)
			_update_local_avatar()
			_move_camera(_walking_camera(), camera_move_time)
	Input.mouse_mode = _grab_mode()


func _move_camera(target: Transform3D, duration: float) -> void:
	if _camera_tween != null:
		_camera_tween.kill()
	_camera_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_camera_tween.tween_property(_camera, "global_transform", target, duration)


func _overview_transform() -> Transform3D:
	return _marker_transform("OverviewCamera")


## Vue plongeante sur le cercle des joueurs (vote, revelation).
func _vote_view() -> Transform3D:
	return _marker_transform("VoteCamera")


func _marker_transform(path: String) -> Transform3D:
	var marker := _stage.get_node_or_null(path) as Node3D
	return marker.global_transform if marker != null else _camera.global_transform


## Camera aux yeux de son avatar (qui suit le corps qui marche), tournee selon le regard. Les
## yeux de l'avatar ne gardent qu'une petite part du balancement de la tete (Avatar.get_eye_position).
func _walking_camera() -> Transform3D:
	var eyes := _walker.clear_eyes(_eye_position(_walker.get_eye_position()))
	return Transform3D(Basis(Vector3.UP, _walker.yaw) * Basis(Vector3.RIGHT, _pitch), eyes)


## Camera assise : orientation du CameraPoint du siege plus le regard, depuis les yeux de
## son avatar assis.
func _seat_camera() -> Transform3D:
	return Transform3D(_anchor.basis * Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch), _eye_position(_anchor.origin))


## Yeux de l'avatar du joueur local : la camera suit sa tete animee. `fallback` sans avatar.
func _eye_position(fallback: Vector3) -> Vector3:
	var own := _avatar_of(Net.local_id())
	return own.get_eye_position() if own != null else fallback


# =============================================================================
# Avatars
# =============================================================================

func _refresh_avatars() -> void:
	# JUDGE : l'orateur reste sur scene pendant que le public le juge.
	var on_stage := Game.phase in [Game.Phase.TALK_INTRO, Game.Phase.TALK, Game.Phase.JUDGE]
	var speaker := Game.speaker_id if on_stage else 0
	var first_person := _view == View.PLAY or _circle_view
	var by_slot := {}
	for id in Net.player_ids():
		by_slot[Net.player_slot(id)] = id
	for slot in Net.MAX_PLAYERS:
		var avatar := _seat_avatar(slot)
		if avatar == null:
			continue
		var occupied: bool = by_slot.has(slot) and by_slot[slot] != speaker
		avatar.visible = occupied
		if occupied:
			_dress(avatar, by_slot[slot])
			avatar.set_body_visible(not (first_person and by_slot[slot] == Net.local_id()))
		avatar.set_phone_visible(occupied and bool(_phones_up.get(by_slot.get(slot, 0), false)))
		avatar.set_phone_sideways(occupied and bool(_phones_sideways.get(by_slot.get(slot, 0), false)))
	# Pendant sa mort, l'orateur peut deja avoir disparu : il ne revient pas si un joueur part.
	if _speaker_avatar != null and _death == null:
		_speaker_avatar.visible = speaker != 0 and Net.players.has(speaker)
		if _speaker_avatar.visible:
			_dress(_speaker_avatar, speaker)
			_speaker_avatar.mic_shown = true
			_speaker_avatar.set_body_visible(not (first_person and speaker == Net.local_id()))
		_speaker_avatar.set_phone_visible(_speaker_avatar.visible and bool(_phones_up.get(speaker, false)))
		_speaker_avatar.set_phone_sideways(false)  # l'orateur ne cherche plus : c'est son tour


func _dress(avatar: Avatar, id: int) -> void:
	avatar.player_id = id
	# VPN ON (roue des evenements) : pas de nom, la couleur d'un autre, pas de chapeau.
	# Clones : la couleur de l'orateur.
	var vpn := TalkEvents.active(TalkEvents.VPN)
	var color := Net.player_color(id)
	if vpn:
		color = TalkEvents.vpn_colors(Net.player_ids(), Game.round_index).get(id, color)
	elif TalkEvents.active(TalkEvents.CLONES):
		color = Net.player_color(Game.speaker_id)
	avatar.player_color = color
	avatar.display_name = "" if vpn else Net.player_name(id)
	avatar.set_hat(&"" if vpn else StringName(Net.player_hat(id)))
	avatar.emoji = Net.player_emoji(id)


## Spectateurs Twitch : la salle se remplit dans l'ordre d'arrivee (ceux qui ont deja ecrit,
## puis chaque nouveau qui ecrit), par-dessus les figurants anonymes (_seat_extras). Une fois
## assis, un spectateur garde sa place : salle pleine, les nouveaux restent debout (dehors).
## Les dummies sont prets apres quelques images.
func _setup_crowd() -> void:
	_crowd = ChatterCrowd.new()
	_stage.add_child(_crowd)
	await _crowd.setup(_row_seats())
	_fx.crowd = _crowd
	if not is_inside_tree():
		return
	_seat_extras()
	Twitch.message_received.connect(_on_twitch_message)
	Twitch.chatters_changed.connect(_unseat_gone_chatters)
	Twitch.channel_icons_changed.connect(_refresh_chatter_icons)
	for author: String in Twitch.chatters:
		_seat_chatter(author, Twitch.chatters[author]["color"], Twitch.chatters[author]["channel"])


## Figurants anonymes (ChatterCrowd.seat_extra), meme sans Twitch : une salle pleine aux
## premiers rangs, plus clairsemee au fond, par petits groupes. Tire avec une graine commune
## (manche et nom de l'hote) : chacun voit les memes figurants aux memes places. Couleurs un
## peu passees, pour que les joueurs a leurs pupitres ressortent.
func _seat_extras() -> void:
	var seats := _row_seats()
	if seats.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	# Nom brut : player_name passe par le filtre de grossieretes, qui depend du reglage de chacun.
	rng.seed = hash([Game.round_index, str(Net.players.get(1, {}).get("name", ""))])
	var center := _stage.global_transform * _stand_center
	var near := INF
	var far := 0.0
	for seat in seats:
		near = minf(near, seat.origin.distance_to(center))
		far = maxf(far, seat.origin.distance_to(center))
	var faces := Emojis.FACES.size()
	var previous := false
	for i in seats.size():
		var depth := inverse_lerp(near, far, seats[i].origin.distance_to(center)) if far > near else 0.0
		# Les sieges se suivent rangee par rangee : un voisin assis rend la place plus probable.
		var chance := lerpf(extra_fill_front, extra_fill_back, depth) + (extra_grouping if previous else -extra_grouping)
		previous = rng.randf() < chance
		if previous:
			var color := Color.from_hsv(rng.randf(), rng.randf_range(0.35, 0.7), rng.randf_range(0.6, 0.9))
			_crowd.seat_extra(i, color, rng.randi_range(0, faces - 1))


## Siege du spectateur (l'assoit s'il reste de la place), -1 si la salle est pleine. Le siege
## vient du pseudo (meme place chez tous les joueurs, sauf collision), le suivant s'il est pris.
func _seat_chatter(author: String, color: Color, channel: String) -> int:
	if _chatter_seats.has(author):
		# Le meme pseudo ecrit maintenant sur une autre chaine : son image change.
		if _chatter_seats[author][1] != channel:
			_chatter_seats[author][1] = channel
			_crowd.set_icon(_chatter_seats[author][0], Twitch.channel_icon(channel))
		return _chatter_seats[author][0]
	var count := _crowd.seat_count()
	if _taken.size() >= count:
		return -1
	var index := posmod(author.hash(), count)
	while _taken.has(index):
		index = (index + 1) % count
	_taken[index] = author
	_chatter_seats[author] = [index, channel]
	_crowd.seat(index, author, color, Twitch.channel_icon(channel))
	return index


## Un spectateur ecrit : il s'assoit s'il y a de la place, saute, et son message sort de lui
## (sauf si le joueur a coupe ces messages dans les Parametres).
func _on_twitch_message(author: String, text: String, color: Color, emotes: Dictionary, channel: String) -> void:
	var index := _seat_chatter(author, color, channel)
	if index >= 0:
		_crowd.say(index, text, emotes, Profile.crowd_shouts)
		_chatter_throw(author, index, text)


## L'objet (id du catalogue) du premier mot de CHAT_THROWS dans le message, &"" sinon.
static func chat_throw_item(text: String) -> StringName:
	for word in text.to_lower().split(" ", false):
		var item: StringName = CHAT_THROWS.get(word.strip_edges().rstrip("!?.,:;)*"), &"")
		if item != &"":
			return item
	return &""


## Un spectateur assis ecrit "tomato", "flower", "paper" ou "banana" : il le lance sur
## l'orateur pendant un expose. Chaque machine lit le chat elle-meme et fait voler son objet
## (lanceur 0 : pas de stats) ; la visee vient du message, la meme chez tous.
func _chatter_throw(author: String, index: int, text: String) -> void:
	if Game.phase != Game.Phase.TALK or Game.throwables == null or _speaker_avatar == null or not _speaker_avatar.visible:
		return
	if Time.get_ticks_msec() < int(_chatter_throw_at.get(author, 0)) or _fx.projectile_count() >= CHAT_THROW_MAX:
		return
	var item_id := chat_throw_item(text)
	if item_id == &"":
		return
	if not TalkEvents.item_allowed(item_id):
		item_id = TalkEvents.forced_item()
	var definition := Game.throwables.find(item_id)
	if definition == null:
		return
	_chatter_throw_at[author] = Time.get_ticks_msec() + int(CHAT_THROW_COOLDOWN * 1000.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = (author + text).hash()
	var origin := _crowd.throw_origin(index)
	var target := _speaker_avatar.get_eye_position() + Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.9, 0.3), rng.randf_range(-0.6, 0.6))
	_fx.spawn_projectile(0, definition, origin, ItemEffects.lob(origin, target, definition))


## Une chaine n'est plus lue (son joueur est parti ou l'a changee) : ses spectateurs se levent.
func _unseat_gone_chatters() -> void:
	for author: String in _chatter_seats.keys():
		if not Twitch.is_reading(_chatter_seats[author][1]):
			var index: int = _chatter_seats[author][0]
			_crowd.clear_seat(index)
			_taken.erase(index)
			_chatter_seats.erase(author)


## Les images de chaine arrivent apres les premiers messages, ou ne servent plus (une seule chaine).
func _refresh_chatter_icons() -> void:
	for author: String in _chatter_seats:
		_crowd.set_icon(_chatter_seats[author][0], Twitch.channel_icon(_chatter_seats[author][1]))


## Les sieges des rangees (tools/blender/ted_layout.py : 14 au centre, 6 sur les cotes,
## 0.7 m par place), sans les 4 places des joueurs au milieu des 2 premiers rangs.
func _row_seats() -> Array[Transform3D]:
	var seats: Array[Transform3D] = []
	var rows := _stage.get_node_or_null("SeatRows")
	if rows == null:
		return seats
	for row: Node3D in rows.get_children():
		var row_name := String(row.name)
		var center := row_name.ends_with("Center")
		var count := 14 if center else 6
		for i in count:
			var x := (i - (count - 1) / 2.0) * 0.7
			if center and (row_name.begins_with("Row01") or row_name.begins_with("Row02")) and absf(x) < 1.4:
				continue
			seats.append(row.global_transform * Transform3D(Basis.IDENTITY, Vector3(x, 0.0, 0.0)))
	return seats


func _seat_avatar(slot: int) -> Avatar:
	return _stage.get_node_or_null("Audience/Seat%d/Avatar" % slot) as Avatar


## L'avatar qui represente ce joueur en ce moment (celui de la scene pour l'orateur,
## celui de son siege pour un spectateur).
func _avatar_of(id: int) -> Avatar:
	if not Net.players.has(id):
		return null
	if id == Game.speaker_id and _speaker_avatar != null and _speaker_avatar.visible:
		return _speaker_avatar
	return _seat_avatar(Net.player_slot(id))


## Vote : tout le monde debout en cercle sur scene, face au centre, pour debattre de qui
## etait le larpeur (retour du test du 2026-12-06). Personne pile devant la camera.
func _form_vote_circle() -> void:
	var spot := _stage.get_node_or_null("SpeakerSpot") as Node3D
	var ids := Net.player_ids()
	if spot == null or ids.is_empty():
		return
	var radius := clampf(0.9 + 0.22 * ids.size(), vote_circle_radius.x, vote_circle_radius.y)
	for i in ids.size():
		var avatar := _seat_avatar(Net.player_slot(ids[i]))
		if avatar == null:
			continue
		var angle := TAU * (i + 0.5) / ids.size()
		var offset := Vector3(sin(angle), 0.0, -cos(angle)) * radius
		_place(avatar, spot.global_position + offset, atan2(offset.x, offset.z), 0.0, 0.0)


## Mode complice : vrai pendant les phases jouees en cercle (CIRCLE_PHASES).
func _in_circle() -> bool:
	return Game.accomplice_round and Game.phase in CIRCLE_PHASES


## Rayon du cercle des joueurs (la ou ils se tiennent), selon leur nombre.
func _circle_radius(count: int) -> float:
	return clampf(1.6 + 0.25 * count, CIRCLE_RADIUS_MIN, CIRCLE_RADIUS_MAX)


## Mode complice, avant le debat (WRITE, ANSWERS, INTRO) : la camera prend la place du joueur
## local dans le cercle (derriere son pupitre, place par _layout_stands), tournee vers le
## centre, souris libre pour les cartes. Elimine (spectateur) : vue d'ensemble du cercle.
func _enter_circle() -> void:
	_view = View.OVERVIEW
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var stand: BuzzerStand = _stand_by_id.get(Net.local_id())
	var spot := _stage.get_node_or_null("SpeakerSpot") as Node3D
	var own := _avatar_of(Net.local_id())
	if stand == null or spot == null or own == null:
		_move_camera(_vote_view(), camera_move_time)
		return
	_circle_view = true
	var center := spot.global_position + Vector3.UP * CIRCLE_LOOK_HEIGHT
	var outward := own.get_eye_position() - spot.global_position
	outward.y = 0.0
	var eyes := own.get_eye_position() + outward.normalized() * CIRCLE_CAMERA_BACK + Vector3.UP * CIRCLE_CAMERA_UP
	_move_camera(Transform3D.IDENTITY.translated(eyes).looking_at(center, Vector3.UP), camera_move_time)


## On joue a la premiere personne (marcher, buzzer, le logo) : pendant un expose, ou le debat
## du mode complice (sans orateur : ni lancers, ni dessin, ni defis de la roue).
func _playing() -> bool:
	return Game.phase == Game.Phase.TALK or Game.phase == Game.Phase.DEBATE


## Remet un avatar a sa place dans la scene : assis sur son siege, ou debout sur le rond
## de l'orateur.
func _send_home(avatar: Avatar) -> void:
	_roaming[avatar] = false
	avatar.set_ragdoll(false)
	avatar.transform = _home[avatar]
	avatar.set_walking(0.0)
	avatar.set_pose(&"stand" if avatar == _speaker_avatar else &"sit")
	avatar.set_look(0.0, 0.0)


## Pose un avatar debout a un endroit de la salle, tourne vers `yaw`.
func _place(avatar: Avatar, feet: Vector3, yaw: float, pitch: float, walk_amount: float) -> void:
	_roaming[avatar] = true
	if avatar.get_pose() != &"stand":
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
		var avatar := _avatar_of(id)
		if avatar == null or id == Net.local_id() or (_death != null and avatar == _speaker_avatar):
			continue
		var state: Dictionary = _remote[id]
		if bool(state["seated"]) and avatar != _speaker_avatar:
			if bool(_roaming.get(avatar, false)):
				_send_home(avatar)
			avatar.set_look(float(state["yaw"]), float(state["pitch"]))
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
		_remote_steps[id] = float(_remote_steps.get(id, 0.0)) + speed * delta
		if _remote_steps[id] >= step_length:
			_remote_steps[id] = 0.0
			Sfx.play_at("footstep_%d" % randi_range(1, 4), feet, step_volume_db + 6.0, randf_range(0.95, 1.05))


## L'avatar du joueur local suit son corps : il est invisible pour lui, mais c'est sur
## lui que les objets lances par les autres viennent s'ecraser.
func _update_local_avatar() -> void:
	var avatar := _avatar_of(Net.local_id())
	if avatar == null or (_death != null and avatar == _speaker_avatar):
		return
	if _seated:
		avatar.set_look(_yaw, _pitch)
	else:
		_place(avatar, _walker.global_position, _walker.yaw, _pitch, _walker.get_walk_amount())


func _on_phone_updated(player_id: int, raised: bool, sideways: bool) -> void:
	_phones_up[player_id] = raised
	_phones_sideways[player_id] = sideways
	var avatar := _avatar_of(player_id)
	if avatar != null:
		avatar.set_phone_visible(raised)
		avatar.set_phone_sideways(sideways)


## Telephone tourne ou remis droit : les autres le voient, la souris du larpeur suit l'ecran.
func _on_phone_sideways(sideways: bool) -> void:
	_on_phone_updated(Net.local_id(), _phone.raised, sideways)
	Game.send_phone(_phone.raised, sideways)
	if Input.mouse_mode == Input.MOUSE_MODE_CONFINED:
		get_viewport().warp_mouse(_phone.screen_rect().get_center())


## Main levee de celui qui pose une question (Game.asker), baissee pour tous les autres.
func _on_question_changed() -> void:
	for id in Net.player_ids():
		var avatar := _avatar_of(id)
		if avatar != null:
			avatar.set_hand_raised(id == Game.asker)
	if Game.asker != 0:
		Sfx.play("notify", -6.0)


## Sort ou range le telephone du joueur local, et previent les autres.
func _toggle_phone() -> void:
	_phone.toggle()
	_on_phone_updated(Net.local_id(), _phone.raised, _phone.sideways)
	Game.send_phone(_phone.raised, _phone.sideways)
	if _phone.has_apps():
		# Larpeur : la souris passe dans le telephone sorti, et redevient le regard une fois range.
		_stop_drawing()
		Input.mouse_mode = _play_mouse_mode()
		if Input.mouse_mode == Input.MOUSE_MODE_CONFINED:
			get_viewport().warp_mouse(_phone.screen_rect().get_center())


## (larpeur) La souris est dans son telephone sorti : elle clique dans les applis au lieu de
## tourner le regard, de dessiner ou de buzzer.
func _phoning() -> bool:
	return _phone.raised and _phone.has_apps() and Input.mouse_mode == _play_mouse_mode()


## Mode de la souris quand le joueur dirige son personnage (voir _phoning).
func _play_mouse_mode() -> Input.MouseMode:
	if _phone.raised and _phone.has_apps() and _grab_mode() == Input.MOUSE_MODE_CAPTURED:
		return Input.MOUSE_MODE_CONFINED
	return _grab_mode()


# =============================================================================
# Se lever (repli sans pupitre)
# =============================================================================

## Le spectateur quitte son siege : son corps apparait dans le passage, devant le siege.
func _stand_up() -> void:
	if _seat == null or not _seated:
		return
	var stand := _seat.get_node_or_null("StandPoint") as Node3D
	var feet := stand.global_position if stand != null else _seat.global_transform * Vector3(0.0, 0.0, -0.7)
	_walker.set_active(true, feet, _seat.global_rotation.y + _yaw)
	_seated = false


# =============================================================================
# Buzzers
# =============================================================================

## L'avancee de scene, puis un pupitre par place possible (places en arc : _layout_stands).
func _build_stands() -> void:
	var spot := _stage.get_node_or_null("SpeakerSpot") as Node3D
	if spot != null:
		_stand_center = spot.position
	_build_apron()
	for slot in Net.MAX_PLAYERS:
		var stand := BuzzerStand.new()
		_stage.add_child(stand)
		_stands.append(stand)
	_layout_stands()


## La scene s'agrandit vers le public : un demi-disque centre sur l'orateur, a la hauteur et
## dans la matiere de la scene. Le disque entier est coupe au bord avant de la scene, pour ne
## pas doubler son plancher (scintillement).
func _build_apron() -> void:
	# Bord avant du sol solide de la scene (sa collision) : devant, le modele n'a que la
	# facade lumineuse, sans collision ; l'avancee la recouvre d'un plancher.
	var front := _stand_center.z - apron_radius  # sans la scene : un disque entier
	var solid := _stage.get_node_or_null("Collision/Stage/Floor") as CollisionShape3D
	if solid != null and solid.shape is BoxShape3D:
		front = (_stage.global_transform.affine_inverse() * solid.global_transform).origin.z - (solid.shape as BoxShape3D).size.z / 2.0
	var apron := CSGCylinder3D.new()
	apron.name = "Apron"
	apron.radius = apron_radius
	apron.height = _stand_center.y
	apron.sides = 64
	apron.use_collision = true
	apron.position = Vector3(_stand_center.x, _stand_center.y / 2.0, _stand_center.z)
	# Degrade du plancher (stage_apron.tres, prevu pour 1 m de haut), et le liseré rouge du
	# bord de scene repris du modele.
	var edge_mesh := _stage.get_node_or_null("Stage/Stage/EdgeLights") as MeshInstance3D
	apron.material = preload("res://assets/materials/stage_apron.tres")
	if edge_mesh != null:
		var edge := CSGTorus3D.new()
		edge.inner_radius = apron_radius - 0.02
		edge.outer_radius = apron_radius + 0.03
		edge.sides = 64
		edge.ring_sides = 6
		edge.position.y = _stand_center.y / 2.0 - 0.06
		edge.material = _flat_copy(edge_mesh, 0)
		apron.add_child(edge)
	var cut := CSGBox3D.new()
	cut.operation = CSGShape3D.OPERATION_SUBTRACTION
	cut.size = Vector3(apron_radius * 2.0 + 1.0, _stand_center.y + 1.0, apron_radius * 2.0)
	cut.position = Vector3(0.0, 0.0, front - _stand_center.z + cut.size.z / 2.0)
	apron.add_child(cut)
	_stage.add_child(apron)
	# Les pupitres sont a 0.55 m du bord : un spectateur renverse basculerait dans les sieges.
	# Garde-fou invisible sur le demi-cercle avant, que seuls les pantins touchent.
	var fence := StaticBody3D.new()
	fence.name = "RagdollFence"
	fence.collision_layer = Avatar.RAGDOLL_FENCE_LAYER
	fence.collision_mask = 0
	const POSTS := 32
	for i in POSTS + 1:
		var angle := PI * (float(i) / POSTS - 0.5)
		var box := BoxShape3D.new()
		box.size = Vector3(PI * apron_radius / POSTS + 0.05, 1.6, 0.1)
		var post := CollisionShape3D.new()
		post.shape = box
		post.position = _stand_center + Vector3(sin(angle) * apron_radius, 0.8, -cos(angle) * apron_radius)
		post.rotation.y = -angle  # a plat le long du bord, comme les pupitres
		fence.add_child(post)
	_stage.add_child(fence)


## Copie de la matiere d'une surface du modele, avec la couleur de son point le plus haut au
## lieu des couleurs de sommets.
func _flat_copy(mesh: MeshInstance3D, surface: int) -> Material:
	var source := mesh.get_active_material(surface) as BaseMaterial3D
	if source == null:
		return null
	var copy := source.duplicate() as BaseMaterial3D
	var arrays := mesh.mesh.surface_get_arrays(surface)
	var colors = arrays[Mesh.ARRAY_COLOR]
	if copy.vertex_color_use_as_albedo and colors is PackedColorArray and not colors.is_empty():
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var top := 0
		for i in verts.size():
			if verts[i].y > verts[top].y:
				top = i
		copy.vertex_color_use_as_albedo = false
		copy.albedo_color = copy.albedo_color * (colors as PackedColorArray)[top]
	return copy


## Un pupitre par spectateur de l'expose, repartis a egale distance sur l'arc autour de
## l'orateur, chacun tourne vers lui. Refait a chaque phase (l'orateur change).
func _layout_stands() -> void:
	_stand_by_id.clear()
	# Mode complice : cercle complet des joueurs encore en jeu, les elimines au public.
	var circle := _in_circle()
	var audience := Game.active_ids() if circle else Game.audience()
	# Par place et non par id : un joueur deconnecte revient avec un autre id, au meme pupitre.
	audience.sort_custom(func(a: int, b: int) -> bool: return Net.player_slot(a) < Net.player_slot(b))
	var count := mini(audience.size(), _stands.size())
	# En cercle, les joueurs se tiennent sur le rayon du cercle de vote, leur pupitre devant eux.
	var radius := _circle_radius(count) - stand_back if circle else stand_radius
	for i in count:
		var angle := TAU * (i + 0.5) / count if circle else deg_to_rad(stand_arc_degrees) * ((i + 0.5) / count - 0.5)
		var stand := _stands[i]
		stand.position = _stand_center + Vector3(sin(angle), 0.0, -cos(angle)) * radius
		stand.rotation.y = -angle  # le devant (+Z) vers l'orateur
		_stand_by_id[audience[i]] = stand
		# Chacun (bots compris) attend debout derriere son pupitre ; _home est vide au tout premier appel.
		var avatar := _avatar_of(audience[i])
		if avatar != null and _home.has(avatar):
			_place(avatar, _stand_spot(stand), stand.global_rotation.y + PI, 0.0, 0.0)
	_refresh_stands()


## Un joueur deconnecte est revenu : il retrouve son pupitre. Parti avant le debut de la phase, il
## n'en avait pas : on refait une place (pupitres, ou cercle du vote).
func _on_player_returned(old_id: int, new_id: int) -> void:
	_remote.erase(old_id)
	_phones_up.erase(old_id)
	_phones_sideways.erase(old_id)
	if _stand_by_id.has(old_id):
		_stand_by_id[new_id] = _stand_by_id[old_id]
		_stand_by_id.erase(old_id)
		return  # _refresh_stands le rallume a l'arrivee de la liste des joueurs
	await Net.players_changed  # sa place et sa couleur arrivent juste apres
	if not is_inside_tree() or Game.is_spectator(new_id):
		return
	if Game.phase == Game.Phase.VOTE and not Game.accomplice_round:
		_form_vote_circle()
	elif Game.phase in [Game.Phase.TALK_INTRO, Game.Phase.TALK] or _in_circle():
		_layout_stands()
		if _circle_view:
			_enter_circle()


## Ou se tient le spectateur : derriere son pupitre, cote public.
func _stand_spot(stand: BuzzerStand) -> Vector3:
	return stand.global_transform * Vector3(0.0, 0.0, -stand_back)


## Chaque pupitre aux couleurs de son spectateur (caches : ceux en trop, et ceux des
## joueurs partis), allume s'il a buzze. VPN ON : couleurs melangees.
func _refresh_stands() -> void:
	var talking := Game.phase == Game.Phase.TALK_INTRO or Game.phase == Game.Phase.TALK or _in_circle()
	var vpn := TalkEvents.active(TalkEvents.VPN)
	var colors := TalkEvents.vpn_colors(Net.player_ids(), Game.round_index) if vpn else {}
	for stand in _stands:
		stand.set_player(Color.WHITE, false)
		stand.set_buzzed(false)
		stand.set_answer("")
	for id: int in _stand_by_id:
		if not Net.players.has(id):
			continue
		var stand: BuzzerStand = _stand_by_id[id]
		stand.set_player(colors.get(id, Net.player_color(id)), talking)
		stand.set_buzzed(id in Game.buzzed)
		# Debat du mode complice : la reponse que chacun defend, face au cercle.
		if Game.phase == Game.Phase.DEBATE:
			stand.set_answer(str(Game.debate_subjects.get(id, "")))


## Le spectateur local peut buzzer : pas encore fait, a son pupitre, et le viseur sur le
## bouton (retour client : pas de buzz par accident en cliquant ailleurs).
func _can_buzz() -> bool:
	if Game.is_local_speaker() or Net.local_id() in Game.buzzed:
		return false
	var stand: BuzzerStand = _stand_by_id.get(Net.local_id())
	return not _seated and stand != null and _walker.global_position.distance_to(_stand_spot(stand)) <= buzz_distance \
			and _aiming_buzzer(stand)


## Contour jaune sur son buzzer tant qu'on le vise et qu'on peut buzzer.
func _outline_buzzer(on: bool) -> void:
	var stand: BuzzerStand = _stand_by_id.get(Net.local_id())
	var target: MeshInstance3D = stand.buzzer() if on and stand != null else null
	if target == _outlined_buzzer:
		return
	if is_instance_valid(_outlined_buzzer):
		GrabOutline.set_aimed(_outlined_buzzer, false)
	_outlined_buzzer = target
	if target != null:
		GrabOutline.set_aimed(target, true)


## Le rayon du viseur touche le pupitre pres du bouton.
func _aiming_buzzer(stand: BuzzerStand) -> bool:
	var from := _camera.global_position
	var query := PhysicsRayQueryParameters3D.create(from, from - _camera.global_basis.z * buzz_reach,
			1, [_walker.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.get("collider") == stand and (hit["position"] as Vector3).distance_to(stand.buzzer_top()) <= buzz_aim_radius


# =============================================================================
# Entrees
# =============================================================================

## Le regard a la souris passe avant tout le reste (_input et non _unhandled_input) : aucun
## element de l'affichage ne peut avaler le mouvement de la souris.
func _input(event: InputEvent) -> void:
	if _phone_exit_pressed(event):
		_toggle_phone()
		get_viewport().set_input_as_handled()
		return
	var motion := event as InputEventMouseMotion
	if motion == null or not _playing() or _view != View.PLAY:
		return
	if _fx.radial.is_open():
		_fx.radial.feed(motion.relative)  # menu radial ouvert : la souris choisit, la camera ne bouge pas
		get_viewport().set_input_as_handled()
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var turn := motion.relative * mouse_sensitivity * Profile.mouse_sensitivity
	# Upside Down : la vue de l'orateur est retournee, la souris aussi, sinon le viseur part a
	# l'envers de la main (playtest 2026-12).
	if Game.is_local_speaker() and TalkEvents.active(TalkEvents.UPSIDE_DOWN):
		turn = -turn
	_pitch = clampf(_pitch - turn.y, -deg_to_rad(pitch_limit), deg_to_rad(pitch_limit))
	if _seated:
		_yaw = clampf(_yaw - turn.x, -deg_to_rad(seat_yaw_limit), deg_to_rad(seat_yaw_limit))
	else:
		_walker.yaw = wrapf(_walker.yaw - turn.x, -PI, PI)
	get_viewport().set_input_as_handled()


## (larpeur) Ranger le telephone sorti marche toujours, meme quand ses applis ou son PC ont la
## souris et le clavier (une page, le champ de recherche gardaient le clic droit et la touche) :
## Echap, clic droit, ou sa touche hors d'un champ de saisie (retour du playtest 2026-12).
func _phone_exit_pressed(event: InputEvent) -> bool:
	if not _phone.raised or not _phone.has_apps() or not _playing() or Game.is_spectating() or TextChat.typing:
		return false
	if event.is_action_pressed(&"toggle_mouse"):
		return true
	var button := event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_RIGHT:
		return true
	if button == null and event.is_action_pressed(&"talk_phone"):
		var focus := get_viewport().gui_get_focus_owner()
		return not (focus is LineEdit or focus is TextEdit)
	return false


func _unhandled_input(event: InputEvent) -> void:
	if not _playing() or Game.is_spectating() or (_death != null and Game.is_local_speaker()):
		return
	# Pendant la saisie du chat, un clic ne lance rien.
	if TextChat.typing and event is InputEventMouseButton:
		return
	if event.is_action_pressed(&"radial_menu") and not Game.is_local_speaker():
		_fx.radial.open(_radial_entries(), _item)
		return
	if event.is_action_released(&"radial_menu") and _fx.radial.is_open():
		_select_item(_fx.radial.close())
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var phoning := _phoning()
	if phoning and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		return  # a cote d'un bouton du telephone : ni buzzer, ni dessin
	if phoning and _phone.press_key(_pressed_slot(event)):
		return
	if event.is_action_pressed(&"toggle_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if captured or phoning else _play_mouse_mode()
		_stop_drawing()
		return
	# Molette exclue : en bout de liste (parametres) elle remonte ici et refermait le menu.
	# Sans capture de souris possible (--no-grab, bots), les clics servent directement, comme
	# dans la salle des PC : sinon prendre et lancer a la souris n'y marcheraient jamais.
	var in_control := captured or phoning or _grab_mode() != Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseButton and event.pressed and not in_control and event.button_index < MOUSE_BUTTON_WHEEL_UP:
		Input.mouse_mode = _play_mouse_mode()
		return
	# Le public leve la main pour poser une question (le chrono s'arrete), ou la baisse.
	if event.is_action_pressed(&"talk_question") and Game.phase == Game.Phase.TALK and not Game.is_local_speaker():
		Game.ask_question(Game.asker != Net.local_id())
		return
	# Le clic droit lance (throw) quand on a de quoi lancer ; sinon (l'orateur) il sort le
	# telephone, comme F. Souris dans le telephone : il le range toujours.
	if event.is_action_pressed(&"talk_phone") and (phoning or not (event.is_action(&"throw") and _can_throw())):
		_toggle_phone()
		return
	# Tourner le telephone (R) : tout le monde peut, pour bluffer ; range, il sort deja tourne.
	if event.is_action_pressed(&"talk_phone_turn"):
		if not _phone.raised:
			_toggle_phone()
		_phone.set_sideways(not _phone.sideways)
		return
	# Telephone sorti : la molette fait defiler les notes.
	if _phone.raised and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_phone.scroll_notes(1)
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_phone.scroll_notes(-1)
			return
	# Clic gauche (grab) : le logo passe avant tout (on le prend en le visant et il reste en
	# main tant que le bouton est enfonce, retour du test du 2026-12-06 : il collait a la
	# main), puis le buzzer. Le meme clic dessine pour l'orateur : il ne dessine pas en
	# visant ou en portant le logo.
	if event.is_action_pressed(&"grab") and not _holding_logo and _aiming_logo():
		_grab_logo()
		return
	if _holding_logo and event.is_action_released(&"grab"):
		_drop_logo(_walker.velocity)
		return
	# Clic droit (throw) : le logo porte part, sinon l'objet choisi du public (plus bas).
	if _holding_logo and event.is_action_pressed(&"throw"):
		_drop_logo(_walker.velocity - _camera.global_basis.z * logo_throw_speed + Vector3.UP * 1.5)
		Sfx.play("throw_whoosh", -6.0)
		return
	# Orateur : la molette change la couleur du feutre (comme les touches 1 a 8).
	if Game.is_local_speaker() and event is InputEventMouseButton and event.pressed 			and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if not TalkEvents.active(TalkEvents.MONOCHROME):
			var turn := 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
			_marker_color = posmod(_marker_color + turn, Whiteboard.MARKER_COLORS.size())
			_hud.set_marker_color(_marker_color)
			Sfx.play("ui_hover", -10.0)
		return
	var slot := _pressed_slot(event)
	if Game.is_local_speaker():
		if event.is_action_pressed(&"talk_draw"):
			# Le bruit du feutre part de _update_marker_sound, seulement sur l'ecran geant.
			_drawing = true
			_stroke_begins = true
			_last_point = Vector2.INF
		elif event.is_action_released(&"talk_draw"):
			_stop_drawing()
		elif event.is_action_pressed(&"talk_clear"):
			Game.whiteboard_cleared.emit()
			Game.clear_whiteboard()
		elif event.is_action_pressed(&"talk_end"):
			Game.end_talk()
		elif event.is_action_pressed(&"talk_next_slide"):
			Game.turn_slide(1)
		elif event.is_action_pressed(&"talk_prev_slide"):
			Game.turn_slide(-1)
		elif slot >= 0 and slot < Whiteboard.MARKER_COLORS.size() and not TalkEvents.active(TalkEvents.MONOCHROME):
			_marker_color = slot
			_hud.set_marker_color(slot)
	elif event.is_action_pressed(&"throw") and not _fx.radial.is_open():
		_throw()
	elif event.is_action_pressed(&"grab"):
		# Buzzer : a son pupitre, en visant le bouton.
		if _can_buzz():
			Game.buzz()
	elif slot >= 0:
		_select_item(slot)


## Renvoie 0 a 7 si l'evenement est l'appui sur une des touches 1 a 8, sinon -1.
func _pressed_slot(event: InputEvent) -> int:
	if event is InputEventMouseMotion:
		return -1
	for i in SLOT_ACTIONS.size():
		if event.is_action_pressed(SLOT_ACTIONS[i]):
			return i
	return -1


func _process(delta: float) -> void:
	# Le bouton pour quitter n'apparait que quand la souris est libre.
	_leave_button.visible = Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
	if _band_clock != null:
		var seconds := ceili(Game.time_left)
		_band_clock.text = "%d:%02d" % [seconds / 60, seconds % 60]
		OfficeBand.warn(_band_clock, seconds <= 10)
		OfficeBand.pause(_band_clock, Game.phase == Game.Phase.TALK and Game.asker != 0)
	if Game.is_buzzed_out():
		if _death == null and _speaker_avatar != null and _speaker_avatar.visible:
			_start_death()
	elif _death != null:
		# Un spectateur est revenu sans avoir buzze : l'expose continue, l'orateur ressuscite.
		_end_death()
		_send_home(_speaker_avatar)
		_refresh_avatars()
		_apply_round_event()
	if not _playing() or _view != View.PLAY:
		return
	# Souris liberee (Echap, retour sur la fenetre) : des qu'on veut bouger, on la reprend,
	# pour que diriger son personnage aille toujours avec le regard a la souris.
	var phoning := _phoning()
	var mouse_free := Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not phoning
	# Chat textuel ouvert (TextChat), ou telephone sorti (le larpeur tape sur son PC) : les
	# lettres tapees ne font ni marcher ni sauter.
	var typing := TextChat.typing or _phone.raised
	if mouse_free and not typing and _walker.wants_to_move() and DisplayServer.window_is_focused():
		Input.mouse_mode = _play_mouse_mode()
	if phoning and Input.mouse_mode == Input.MOUSE_MODE_CONFINED and DisplayServer.window_is_focused():
		var cursor := get_viewport().get_mouse_position()
		var kept := _phone.clamp_cursor(cursor)
		if not kept.is_equal_approx(cursor):
			get_viewport().warp_mouse(kept)
	var in_control := phoning or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or _grab_mode() != Input.MOUSE_MODE_CAPTURED
	var me := _avatar_of(Net.local_id())
	var dying := _death != null and Game.is_local_speaker()
	var knocked_out := me != null and me.is_ragdoll()
	_walker.controls_enabled = in_control and not typing and not TalkEvents.active(TalkEvents.GLUED) and not knocked_out and not dying
	# Glued Seats : on reste assis.
	if _seated and in_control and not typing and _walker.wants_to_move() and not TalkEvents.active(TalkEvents.GLUED):
		_stand_up()
	# L'avatar d'abord : la camera suit sa tete.
	_update_local_avatar()
	if dying:
		_camera.global_transform = _camera.global_transform.interpolate_with(_death_view, 1.0 - exp(-9.0 * delta))
	elif knocked_out:
		# Renverse : la vue tombe avec la tete du pantin (retour du test du 2026-12-06).
		_camera.global_transform = _camera.global_transform.interpolate_with(me.ragdoll_view(), 1.0 - exp(-14.0 * delta))
		_ko_recover = KO_RECOVER_TIME
	elif _camera_tween == null or not _camera_tween.is_running():
		var view := _seat_camera() if _seated else _walking_camera()
		# Releve : la vue rejoint les yeux en douceur au lieu de sauter d'un coup.
		if _ko_recover > 0.0:
			_ko_recover = maxf(_ko_recover - delta, 0.0)
			view = _camera.global_transform.interpolate_with(view, 1.0 - exp(-12.0 * delta))
		_camera.global_transform = view
		# Drunk View, Earthquake, Upside Down.
		_camera.global_basis *= TalkEvents.camera_tilt(Time.get_ticks_msec() / 1000.0, Game.is_local_speaker(), 1.0)
	if _shake > 0.0:
		_shake = maxf(_shake - delta * 2.0, 0.0)
		_camera.global_basis *= Basis.from_euler(Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * 0.03 * _shake)
	_update_remote_avatars(delta)
	_fx.update(_hand())
	_check_slips()
	# Pendant la recharge (anneau sur l'objet de la barre), le point blanc du direct s'efface.
	_overlay_crosshair.visible = not Game.is_local_speaker() and not _fx.is_cooling_down()
	_play_steps(delta)
	var can_buzz := _can_buzz()
	_hud.set_can_buzz(can_buzz)
	_accomplice_hud.call(&"set_can_buzz", can_buzz)
	_outline_buzzer(can_buzz)
	_carry_logo()
	_update_logo_aim()
	# Point vise sur l'ecran geant (orateur seulement : lui seul dessine).
	var aim_uv := _aimed_uv() if Game.is_local_speaker() else Vector2.INF
	if Game.is_local_speaker():
		# Le logo prend le clic gauche (le prendre, le lacher) : pas de dessin tant qu'on le
		# vise ou qu'on le porte.
		_hud.set_draw_aim(aim_uv != Vector2.INF and not _holding_logo and not _aiming_logo())
	_update_marker_sound(aim_uv)
	_move_timer -= delta
	if _move_timer <= 0.0:
		_move_timer = MOVE_SEND_INTERVAL
		_send_move()
	# Defis (Sponsor Break, Plot Twist...) : au moment prevu, il arrive chez tout le monde.
	var event := TalkEvents.current()
	if Game.phase == Game.Phase.TALK and TalkEvents.PROMPTS.has(event) and not _prompt_shown \
			and Game.time_left <= Game.phase_duration * float(TalkEvents.PROMPTS[event]["at"]):
		_prompt_shown = true
		_show_prompt(event)
	var now := Time.get_ticks_msec() / 1000.0
	if _sleep_shade.visible:
		_sleep_shade.color.a = TalkEvents.sleepy_alpha(now)
	if TalkEvents.active(TalkEvents.DISCO):
		var i := 0
		for light: Light3D in _lights:
			light.light_color = Color.from_hsv(fposmod(now * 0.25 + i * 0.13, 1.0), 0.85, 1.0)
			i += 1
	# Tout le public a buzze : la salle passe au rouge un instant, puis en pleine lumiere pour la
	# mort de l'orateur (meme en Blackout ou Disco).
	if _death != null:
		_red_left -= delta
		for light: Light3D in _lights:
			light.visible = _lights[light][0]
			light.light_color = Color(1.0, 0.08, 0.05) if _red_left > 0.0 else _lights[light][1]
	if Game.is_local_speaker():
		_update_drawing(delta)
		# Etch-a-Sketch, Quick Wipe : l'orateur efface l'ecran pour tout le monde, par le chemin habituel.
		_etch_timer += delta
		if TalkEvents.wipe_interval() > 0.0 and _etch_timer >= TalkEvents.wipe_interval():
			_etch_timer = 0.0
			_stop_drawing()
			Game.whiteboard_cleared.emit()
			Game.clear_whiteboard()
	# Food Fight : clic droit maintenu, ca part en rafale.
	elif TalkEvents.active(TalkEvents.FOOD_FIGHT) and in_control and not phoning and Input.is_action_pressed(&"throw") \
			and not _fx.radial.is_open() and not _holding_logo:
		_throw()


## Bruits de pas du joueur local : un pas tous les `step_length` metres parcourus au sol.
func _play_steps(delta: float) -> void:
	if _seated or not _walker.is_on_floor():
		return
	_step_distance += Vector2(_walker.velocity.x, _walker.velocity.z).length() * delta
	if _step_distance >= step_length:
		_step_distance = 0.0
		Sfx.play_random("footstep", 4, step_volume_db)


## Envoie la position du joueur local, seulement quand elle a change.
func _send_move() -> void:
	var feet: Vector3 = Vector3.ZERO if _seated else _walker.global_position
	var yaw: float = _yaw if _seated else _walker.yaw
	var move := [feet.snappedf(0.01), snappedf(yaw, 0.005), snappedf(_pitch, 0.005), _seated]
	if move == _last_sent_move:
		return
	_last_sent_move = move
	Game.send_move(feet, yaw, _pitch, _seated)


# =============================================================================
# Lancers (public)
# =============================================================================

func _select_item(index: int) -> void:
	if index < 0 or index >= _items().size() or not TalkEvents.item_allowed(_items()[index].id):
		return
	_item = index
	_hud.set_item(index)


## Le joueur local lance l'objet choisi dans la direction qu'il vise.
func _throw() -> void:
	var definition := _chosen_item()
	if definition == null or Time.get_ticks_msec() < _throw_ready_at:
		return
	# Food Fight : un peu au-dessus du garde-fou de l'hote, pour que le decalage reseau ne fasse pas sauter de lancers.
	var cooldown := TalkEvents.FOOD_FIGHT_INTERVAL * 1.5 if TalkEvents.active(TalkEvents.FOOD_FIGHT) else throw_cooldown
	var speed := definition.speed
	if TalkEvents.active(TalkEvents.FASTBALL):
		cooldown *= TalkEvents.FASTBALL_COOLDOWN
		speed *= TalkEvents.FASTBALL_SPEED
	_throw_ready_at = Time.get_ticks_msec() + int(cooldown * 1000.0)
	_fx.throw_ready_at = _throw_ready_at
	_fx.throw_cooldown_ms = int(cooldown * 1000.0)
	_hud.set_throw_cooldown(_throw_ready_at, _fx.throw_cooldown_ms)
	_launch_own(definition, _fx.throw_origin(), _fx.throw_direction(definition.loft) * speed)


## Ce que le joueur local a en main (voir ItemEffects.update) : un objet du catalogue.
func _hand() -> StringName:
	return ItemEffects.THROWABLE if _chosen_item() != null else &""


## Le clic droit (throw) a quelque chose a lancer : le logo porte, ou l'objet du public.
func _can_throw() -> bool:
	return _holding_logo or ItemEffects.can_aim(_hand())


## (bots) Lance un objet au hasard sur l'orateur, depuis la place du joueur local.
func throw_at_speaker() -> void:
	if Game.phase != Game.Phase.TALK or Game.is_local_speaker() or _speaker_avatar == null or not _speaker_avatar.visible \
			or Game.is_spectating():
		return
	if Time.get_ticks_msec() < _throw_ready_at:
		return
	_throw_ready_at = Time.get_ticks_msec() + int(throw_cooldown * 1000.0)
	var items := _items()
	if items.is_empty():
		return
	var definition := items[randi() % items.size()]
	if not TalkEvents.item_allowed(definition.id):
		definition = Game.throwables.find(TalkEvents.forced_item())
	var origin := _camera.global_transform * throw_offset
	var target := _speaker_avatar.get_eye_position() + Vector3(randf_range(-0.6, 0.6), randf_range(-0.9, 0.3), randf_range(-0.6, 0.6))
	_launch_own(definition, origin, ItemEffects.lob(origin, target, definition))


## Objets que le public peut lancer (catalogue de Game).
func _items() -> Array[ThrowableDef]:
	var items: Array[ThrowableDef] = []
	if Game.throwables != null:
		items = Game.throwables.items
	return items


func _chosen_item() -> ThrowableDef:
	var items := _items()
	if Game.is_local_speaker() or _item < 0 or _item >= items.size():
		return null
	return items[_item]


func _launch_own(definition: ThrowableDef, origin: Vector3, velocity: Vector3) -> void:
	# Ammo Limit : l'hote compte aussi, et ignore les lancers de trop.
	if TalkEvents.active(TalkEvents.AMMO):
		if _ammo_used >= TalkEvents.AMMO_LIMIT:
			return
		_ammo_used += 1
		if _ammo_used == TalkEvents.AMMO_LIMIT:
			Game.post_chat(tr("Ammo Limit"), tr("Out of ammo until the next talk!"), TalkEvents.def_of(TalkEvents.AMMO)["color"])
	_fx.spawn_projectile(Net.local_id(), definition, origin, velocity)
	Game.send_throw(definition.id, origin, velocity)


func _on_item_thrown(player_id: int, item_id: StringName, origin: Vector3, velocity: Vector3) -> void:
	var definition: ThrowableDef = Game.throwables.find(item_id) if Game.throwables != null else null
	if definition != null and (Game.phase in [Game.Phase.TALK, Game.Phase.DEBATE] or _pilloried != null):
		_fx.spawn_projectile(player_id, definition, origin, velocity)


## Un objet vient de toucher quelqu'un ou le decor. Une tomate sur la tete du joueur
## local barbouille son ecran un moment.
func _on_projectile_landed(projectile: Projectile, avatar: Avatar, on_head: bool) -> void:
	if projectile.definition.gift:
		# Le pupitre arrete aussi les roses lancees au joueur derriere (voir _stand_occupant).
		var receiver := avatar if avatar != null else _stand_occupant(projectile)
		if receiver != null:
			_on_gift(projectile, receiver)
		return
	# L'hote fait voler tous les objets : il compte les coups pour les etoiles bonus.
	if Net.is_host() and Game.phase == Game.Phase.TALK and avatar != null and avatar.player_id != 0:
		if on_head:
			Game.add_stat(projectile.thrower_id, "head_hits")
		if avatar.player_id == Game.speaker_id:
			Game.add_stat(avatar.player_id, "speaker_hits")
			if on_head:
				Game.add_stat(projectile.thrower_id, "speaker_head_hits")  # succes Sharpshooter
	# L'orateur touche : quelques figurants du public sautent de joie.
	if avatar != null and avatar == _speaker_avatar and _crowd != null:
		_crowd.cheer(extra_cheers)
	# Qui est touche tombe un moment (chaque machine voit le meme objet le toucher), et le joueur
	# local touche est pousse dans le sens de l'objet (playtest du 2026-12-18 : pour le fun).
	# Un coup sur le haut d'un pupitre compte pour le spectateur juste derriere : le pupitre
	# arretait presque tous les lancers sur le public (playtest 2026-12).
	var struck := avatar if avatar != null else _stand_occupant(projectile)
	if struck != null:
		_knock_down(struck, (struck.global_position - projectile.global_position).normalized() * 4.0)
		if struck == _avatar_of(Net.local_id()) and not _seated:
			_walker.shove(Vector3(projectile.hit_velocity.x, 0.0, projectile.hit_velocity.z) * hit_shove)
	var definition := projectile.definition
	if avatar == null or definition.splat == null:
		return
	if avatar != _avatar_of(Net.local_id()) or Game.phase not in [Game.Phase.TALK, Game.Phase.DEBATE]:
		return
	# La tache collee sur son propre bonhomme se verrait de l'interieur : on la cache au
	# joueur touche (les autres la voient), il a celle de son ecran.
	projectile.hide()
	if on_head and definition.face_splat_time > 0.0:
		_hud.show_face_splat(definition.face_splat_color,
			definition.face_splat_time * (TalkEvents.STICKY_SCALE if TalkEvents.active(TalkEvents.STICKY) else 1.0))


## Spectateur dont le pupitre vient d'etre touche dans sa moitie haute par `projectile` (null sinon).
func _stand_occupant(projectile: Projectile) -> Avatar:
	var stand := projectile.hit_collider as BuzzerStand
	if stand == null or projectile.hit_point.y < stand.global_position.y + BuzzerStand.SIZE.y * 0.5:
		return null
	for id: int in _stand_by_id:
		if _stand_by_id[id] == stand:
			return _avatar_of(id)
	return null


## Une rose ne renverse personne : des coeurs sur tous ceux qu'elle touche. Sur l'orateur pendant son
## expose, en plus, des points a la premiere rose de chaque spectateur (l'hote les compte, tous
## voient le meme vol).
func _on_gift(projectile: Projectile, avatar: Avatar) -> void:
	var hearts: Array[Color] = [Color("#ff4d6d"), Color("#ff8fa3"), Color("#ff2e63")]
	var burst := Burst.spawn(_projectile_root, projectile.global_position, hearts, 12, 2.2, 1.2, 0.2, 1.4,
			preload("res://assets/icons/heart.svg"))
	burst.spread = 60.0
	if avatar != _speaker_avatar or Game.phase != Game.Phase.TALK or _death != null:
		return
	if _crowd != null:
		_crowd.cheer(extra_cheers)
	if projectile.thrower_id == 0 or projectile.thrower_id in _gift_from:
		return
	_gift_from.append(projectile.thrower_id)
	Sfx.play("captcha_ok", -6.0)
	if Net.is_host():
		Game.add_gift_points()
	var points := Label3D.new()
	points.text = "+%d" % Game.rules.rose_points
	points.font = Office.font(700, true)
	points.font_size = 96
	points.pixel_size = 0.004
	points.outline_size = 24
	points.modulate = hearts[0]
	points.outline_modulate = Color.WHITE
	points.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	points.no_depth_test = true
	_projectile_root.add_child(points)
	points.global_position = avatar.get_eye_position() + Vector3.UP * 0.6
	var tween := points.create_tween()
	tween.tween_property(points, "position:y", points.position.y + 0.8, 1.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_callback(points.queue_free)


## Renverse `avatar` un moment (pousse par `push`, m/s). Une fois releve, il ne retombe pas avant
## KO_COOLDOWN s (retour du test : on restait au sol). Faux s'il ne peut pas tomber maintenant.
func _knock_down(avatar: Avatar, push: Vector3) -> bool:
	if avatar.is_ragdoll() or (_death != null and avatar == _speaker_avatar) \
			or Time.get_ticks_msec() < int(_ko_immune_until.get(avatar, 0)):
		return false
	avatar.set_ragdoll(true, push)
	# Renverse, on lache ce qu'on porte : il part dans le sens du coup.
	if avatar == _avatar_of(Net.local_id()):
		_drop_logo(push + Vector3.UP * 2.0)
	get_tree().create_timer(TalkEvents.RAGDOLL_TIME).timeout.connect(func() -> void:
		if is_instance_valid(avatar) and not (_death != null and avatar == _speaker_avatar):
			avatar.set_ragdoll(false)
			_ko_immune_until[avatar] = Time.get_ticks_msec() + int(KO_COOLDOWN * 1000.0))
	return true


## Peaux de banane posees (ThrowableDef.slippery) : qui marche dessus glisse et tombe. Chaque machine
## le voit pour tous les bonshommes (memes peaux, memes places a peu pres) ; le joueur local glisse
## en plus vers l'avant. La peau sert une fois.
func _check_slips() -> void:
	for projectile: Projectile in _fx.resting_projectiles():
		if not projectile.definition.slippery:
			continue
		for id in Net.player_ids():
			var avatar := _avatar_of(id)
			if avatar == null or not avatar.visible or (id == Net.local_id() and _seated):
				continue
			var feet := _walker.global_position if id == Net.local_id() else avatar.global_position
			var gap := projectile.global_position - feet
			if Vector2(gap.x, gap.z).length() > slip_radius or absf(gap.y) > 0.5:
				continue
			var forward := -avatar.global_basis.z
			if id == Net.local_id():
				var moving := Vector3(_walker.velocity.x, 0.0, _walker.velocity.z)
				if moving.length() > 0.5:
					forward = moving.normalized()
			if not _knock_down(avatar, forward * 3.0 + Vector3.UP * 3.0):
				continue
			projectile.kick(forward * 2.5)
			# Glissade discrete (le "boing" faisait trop dessin anime) : un frottement, puis la chute.
			Sfx.play_at("throw_whoosh", projectile.global_position, -12.0, 0.8)
			get_tree().create_timer(0.35).timeout.connect(Sfx.play_at.bind("thud_soft", avatar.global_position, -8.0, 0.8))
			if id == Net.local_id():
				_walker.shove(forward * slip_speed)
			break


# =============================================================================
# Tout le public a buzze : la mort de l'orateur
# =============================================================================

func _start_death() -> void:
	var index := SpeakerDeath.pick(Game.wheel_events, Game.round_index, Game.talk_index)
	var def := SpeakerDeath.DEFS[index]
	_speaker_avatar.set_phone_visible(false)
	if Game.is_local_speaker():
		_stop_drawing()
		_drop_logo(Vector3.ZERO)
		_phone.set_raised(false, false)
		if _camera_tween != null:
			_camera_tween.kill()
	_red_left = SpeakerDeath.RED_TIME
	_death = SpeakerDeath.new()
	_death.impact.connect(func() -> void:
		_shake = 1.0
		if _crowd != null:
			_crowd.cheer(extra_cheers * 4)
		Sfx.play("laugh", -10.0))
	_stage.add_child(_death)
	_death.play(_speaker_avatar, index)
	Sfx.play("crowd_gasp", -4.0)
	# Sa voix glisse avec lui, sauf si la roue la transforme deja (VPN, Helium...).
	if not Game.is_local_speaker() and TalkEvents.voice_effect(Game.speaker_id, Game.round_index) == [1.0, false, false]:
		_death.create_tween().tween_method(_pitch_speaker, 1.0, float(def["voice"]), 2.0)
	if Game.is_local_speaker():
		# L'orateur se voit mourir, de face, depuis le public.
		_speaker_avatar.set_body_visible(true)
		_death_view = Transform3D(Basis.IDENTITY, _death.global_position + Vector3(1.0, 2.4, -5.2)) \
				.looking_at(_death.global_position + Vector3.UP * 1.7, Vector3.UP)
	elif _view == View.PLAY and not _seated:
		# On vient de regarder son buzzer : le regard remonte vers l'orateur (la souris reste libre).
		var to := (_death.global_position + Vector3.UP * 1.6 - _camera.global_position).normalized()
		var turn := _death.create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		turn.tween_property(_walker, "yaw", _walker.yaw + angle_difference(_walker.yaw, atan2(-to.x, -to.z)), 0.45)
		turn.tween_property(self, "_pitch", asin(to.y), 0.45)


func _pitch_speaker(pitch: float) -> void:
	Voice.set_effect(Game.speaker_id, pitch)


## La phase change : plus de mort. _send_home, _refresh_avatars et _apply_round_event remettent
## l'avatar et la voix de l'orateur comme avant.
func _end_death() -> void:
	_shake = 0.0
	if _death != null:
		# Hors de l'arbre tout de suite : sinon ses tweens bougent encore l'avatar une image de plus.
		_stage.remove_child(_death)
		_death.queue_free()
		_death = null
		_speaker_avatar.name_shown = true
		_speaker_avatar.set_frozen(false)
		_speaker_avatar.cut_above(1000.0)


# =============================================================================
# Resultats : le larpeur revele sur scene
# =============================================================================

## Temps de l'ecran de resultats (ResultsScript.Step), chacun a son rythme : rien ne passe par le
## reseau, sauf les tomates des joueurs.
func _on_results_step(step: int, seconds: float) -> void:
	if Game.phase != Game.Phase.RESULTS:
		return
	if _reveal_tween != null:
		_reveal_tween.kill()
	_pilloried = null
	match step:
		ResultsScript.Step.DRUMROLL:
			_sweep_finder(seconds)
		ResultsScript.Step.SHOW:
			_show_larper(seconds)
		ResultsScript.Step.REVEAL:
			_move_camera(_vote_view(), 0.8)
		ResultsScript.Step.SCORES:
			_end_reveal()


## Salle eteinte : le projecteur saute de joueur en joueur, de plus en plus lentement.
func _sweep_finder(seconds: float) -> void:
	_set_lighting(true, false)
	for light: Light3D in _lights:
		light.visible = false
	_finder.visible = true
	_move_camera(_vote_view(), 0.5)
	var ids := Net.player_ids()
	var larper := int(Game.results.get("larper", 0))
	const HOPS := 13
	var weights := 0.0
	for i in HOPS:
		weights += 1.0 + 0.25 * i
	_reveal_tween = create_tween()
	var last := 0
	for i in HOPS:
		# Jamais deux fois de suite le meme ; le dernier n'est pas le larpeur : il a eu chaud.
		var choices := ids.filter(func(id: int) -> bool: return id != last and (i < HOPS - 1 or id != larper))
		if choices.is_empty():
			break
		last = choices.pick_random()
		_reveal_tween.tween_callback(_point_finder.bind(last))
		_reveal_tween.tween_interval(seconds * (1.0 + 0.25 * i) / weights)


func _point_finder(player_id: int) -> void:
	var avatar := _avatar_of(player_id)
	if avatar == null:
		return
	_finder.look_at(avatar.global_position + Vector3.UP * 1.2, Vector3.UP)
	Sfx.play("countdown_tick", -8.0)


## Le projecteur s'arrete sur le larpeur, gros plan. Demasque : les tomates pleuvent (la salle, et
## chaque joueur qui clique). Echappe : il danse sous les confettis, ceux qui se sont trompes tombent.
func _show_larper(seconds: float) -> void:
	var larper := int(Game.results.get("larper", 0))
	var avatar := _avatar_of(larper)
	if avatar == null:
		return
	_finder.visible = true
	_point_finder(larper)
	var head := avatar.global_position + Vector3.UP * 1.6
	# Depuis le centre du cercle : il regarde vers nous.
	var front := -avatar.global_basis.z
	var eye := head + front * 2.6 + Vector3.UP * 0.5
	_move_camera(Transform3D(Basis.IDENTITY, eye).looking_at(head - Vector3.UP * 0.25, Vector3.UP), 0.5)
	_reveal_tween = create_tween()
	if bool(Game.results.get("survived", false)):
		avatar.play_clip(&"Dance")
		for i in 3:
			_reveal_tween.tween_callback(func() -> void:
				Sfx.play("popup", -4.0, 1.0 + 0.15 * i)
				for side: float in [-1.0, 1.0]:
					Burst.spawn(_projectile_root, avatar.global_transform * Vector3(side * 1.1, 0.3, 0.2), Burst.CONFETTI, 45, 9.0))
			_reveal_tween.tween_interval(seconds * 0.16)
		_reveal_tween.tween_callback(func() -> void: _move_camera(_vote_view(), 0.5))
		_reveal_tween.tween_interval(seconds * 0.1)
		var votes: Dictionary = Game.results.get("suspect_votes", {})
		for voter: int in votes:
			var fooled := _avatar_of(voter)
			if int(votes[voter]) == larper or voter == larper or fooled == null:
				continue
			_reveal_tween.tween_interval(0.15)
			_reveal_tween.tween_callback(func() -> void:
				fooled.set_ragdoll(true, fooled.global_basis.z * 2.5 + Vector3.UP)
				Sfx.play("thud_soft", 0.0, randf_range(0.7, 1.1)))
		return
	_pilloried = avatar
	var tomato := Game.throwables.find(&"tomato") if Game.throwables != null else null
	if tomato == null or _crowd == null:
		return
	const CROWD_INTERVAL := 0.16
	_reveal_tween.tween_interval(0.4)
	for i in int((seconds - 1.0) / CROWD_INTERVAL):
		_reveal_tween.tween_callback(func() -> void:
			var origin := _crowd.random_origin(avatar.global_position, 13.0)
			if origin.is_finite():
				_fx.spawn_projectile(0, tomato, origin, ItemEffects.lob(origin, _scatter(avatar), tomato)))
		_reveal_tween.tween_interval(CROWD_INTERVAL)


func _scatter(avatar: Avatar) -> Vector3:
	return avatar.global_position + Vector3(randf_range(-0.4, 0.4), randf_range(0.8, 2.0), randf_range(-0.4, 0.4))


## Un clic pendant que le larpeur est au pilori : une tomate de plus, vue par tout le monde.
func _throw_at_larper() -> void:
	var me := _avatar_of(Net.local_id())
	var tomato := Game.throwables.find(&"tomato") if Game.throwables != null else null
	if _pilloried == null or me == null or me == _pilloried or tomato == null or Time.get_ticks_msec() < _throw_ready_at:
		return
	_throw_ready_at = Time.get_ticks_msec() + int(Game.MIN_THROW_INTERVAL * 1100.0)
	var target := _scatter(_pilloried)
	var origin := me.global_position + Vector3.UP * 2.0
	origin += (target - origin).normalized() * 0.5
	var velocity := ItemEffects.lob(origin, target, tomato)
	_fx.spawn_projectile(Net.local_id(), tomato, origin, velocity)
	Game.send_throw(tomato.id, origin, velocity)


## Lumieres rallumees, tout le monde debout. Aussi a chaque changement de phase.
func _end_reveal() -> void:
	if _reveal_tween != null:
		_reveal_tween.kill()
	_pilloried = null
	if not _finder.visible:
		return
	_finder.visible = false
	_set_lighting(false, false)
	if Game.phase == Game.Phase.RESULTS:
		for id in Net.player_ids():
			var avatar := _avatar_of(id)
			if avatar != null:
				avatar.set_ragdoll(false)


# =============================================================================
# Dessin sur l'ecran geant (orateur)
# =============================================================================

## Point de l'ecran geant vise par le centre de la camera, en coordonnees 0..1.
## Renvoie Vector2.INF si l'orateur ne vise pas l'ecran.
func _aimed_uv() -> Vector2:
	if _screen_mesh == null or _screen_mesh.mesh == null:
		return Vector2.INF
	var to_screen := _screen_mesh.global_transform.affine_inverse()
	var origin := to_screen * _camera.global_position
	var direction := to_screen.basis * (-_camera.global_basis.z)
	if absf(direction.z) < 0.0001:
		return Vector2.INF
	var distance := -origin.z / direction.z
	if distance <= 0.0:
		return Vector2.INF
	var hit := origin + direction * distance
	var bounds := _screen_mesh.mesh.get_aabb()
	var uv := Vector2(
		(hit.x - bounds.position.x) / bounds.size.x,
		1.0 - (hit.y - bounds.position.y) / bounds.size.y)
	if uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
		return Vector2.INF
	return uv


func _update_drawing(delta: float) -> void:
	if not _drawing:
		return
	var uv := _aimed_uv()
	if uv == Vector2.INF:
		# Sortir de l'ecran coupe le trait : le prochain point en commence un nouveau.
		_flush_stroke()
		_stroke_begins = true
		_last_point = Vector2.INF
		return
	if _last_point == Vector2.INF or uv.distance_to(_last_point) > 0.003:
		_pending.append(uv)
		_last_point = uv
	_stroke_timer -= delta
	if _stroke_timer <= 0.0 or _pending.size() >= 32:
		_flush_stroke()


func _flush_stroke() -> void:
	_stroke_timer = STROKE_SEND_INTERVAL
	if _pending.is_empty():
		return
	var width := marker_width * TalkEvents.marker_scale()
	Game.whiteboard_stroke.emit(_pending, _marker_color, width, _stroke_begins)
	Game.send_stroke(_pending, _marker_color, width, _stroke_begins)
	_stroke_begins = false
	_pending = PackedVector2Array()


func _stop_drawing() -> void:
	if _drawing:
		_flush_stroke()
	_drawing = false
	_set_marker_sound(false)


## Bruit du feutre, seulement quand le tableau est concerne : le sien quand on dessine
## vraiment sur l'ecran geant (pas en cliquant ailleurs), celui des traits des autres quand
## l'ecran est dans le champ de la camera. Avant, on entendait l'orateur gribouiller depuis
## n'importe ou dans la salle, meme dos au tableau.
func _update_marker_sound(aim_uv: Vector2) -> void:
	var own := _drawing and aim_uv != Vector2.INF
	var others := Time.get_ticks_msec() < _heard_stroke_until and _board_in_view()
	_set_marker_sound(own or others)


func _set_marker_sound(on: bool) -> void:
	if on:
		Sfx.play_loop("marker_draw_loop", marker_volume_db)
	else:
		Sfx.stop_loop("marker_draw_loop", 0.08)


## L'ecran geant est a l'image : son centre est dans le champ de la camera du joueur local.
func _board_in_view() -> bool:
	if _screen_mesh == null or _screen_mesh.mesh == null or not _screen_mesh.is_visible_in_tree():
		return false
	var center := _screen_mesh.global_transform * _screen_mesh.mesh.get_aabb().get_center()
	return _camera.is_position_in_frustum(center)


## Trait recu d'un autre (l'orateur, vu depuis le public) : le feutre s'entend un instant,
## le temps que le trait suivant arrive (Game.send_stroke en envoie toutes les 0.06 s).
func _on_stroke_heard(_points: PackedVector2Array, _color: int, _width: float, _begins: bool) -> void:
	if not Game.is_local_speaker():
		_heard_stroke_until = Time.get_ticks_msec() + STROKE_HEARD_MSEC


## Un bot ne capture jamais la souris : sa fenetre est cachee hors de l'ecran et
## piegerait le curseur du joueur. Pareil pour une fenetre de test lancee avec --no-grab.
func _grab_mode() -> Input.MouseMode:
	if Args.has("bot") or Args.has("no-grab"):
		return Input.MOUSE_MODE_VISIBLE
	return Input.MOUSE_MODE_CAPTURED


# =============================================================================
# Lancers (ItemEffects) et roue des evenements (TalkEvents)
# =============================================================================

func _build_item_fx() -> void:
	_fx = ItemEffects.new()
	_fx.phases = [Game.Phase.TALK, Game.Phase.DEBATE]
	_fx.camera = _camera
	_fx.world = _projectile_root
	_fx.projectile_scene = projectile_scene
	_fx.throw_offset = throw_offset
	_fx.avatar_of = _avatar_of
	add_child(_fx)
	_fx.setup(_hud.get_parent(), _hud.theme)
	_fx.projectile_landed.connect(_on_projectile_landed)


## Choix du menu radial (touche maintenue) : les objets lancables.
func _radial_entries() -> Array:
	var entries: Array = []
	var items := _items()
	for i in items.size():
		entries.append({"icon": items[i].icon, "name": tr(items[i].display_name), "index": i})
	return entries


# =============================================================================
# Habillage Office (maquettes B-Stage, BC-TalkIntro)
# =============================================================================

## Barre du haut, bandeau d'infos, carte d'annonce, carte d'attente.
func _build_office() -> void:
	var ui := _hud.get_parent()
	_bar = OfficeBar.new("Larp Live")
	_leave_button = _bar.add_leave_button(tr("Leave"), func() -> void:
		ConfirmDialog.ask(self, tr("Leave the game?"), tr("Leave"), Net.leave))
	ui.add_child(_bar)
	_band = OfficeBand.new()
	# Plus de barre LARP_OS en jeu (playtest 2026-12) : on quitte par Echap (PauseMenu). Elle reste
	# cachee pour ses textes (statut, appli), le bandeau remonte a sa place.
	_bar.visible = false
	_band.offset_top = OfficeBand.TOP_WITHOUT_BAR
	ui.add_child(_band)
	_build_intro_card()
	ui.add_child(_intro_card)
	_wait_card = Office.panel(_card_style(Vector2(36, 21)))
	_wait_card.theme = Office.theme()
	_wait_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wait_card.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_wait_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_wait_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_wait_card.offset_bottom = -48
	_wait_card.visible = false
	var wait := Office.label("Back next round", 30, 600)
	wait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wait_card.add_child(wait)
	ui.add_child(_wait_card)
	Game.vote_progress_changed.connect(func(done: int, total: int) -> void:
		if _band_voted != null:
			_band_voted.text = "%d / %d" % [done, total])
	Voice.mute_changed.connect(func() -> void:
		if Game.phase == Game.Phase.TALK:
			_refresh_office(Game.phase))


static func _card_style(pad: Vector2) -> StyleBoxFlat:
	var style := Office.floating()
	style.content_margin_left = pad.x
	style.content_margin_right = pad.x
	style.content_margin_top = pad.y
	style.content_margin_bottom = pad.y
	return style


## Carte "Larp Live — up next" : ordre de passage, l'orateur et son sujet, la roue de la manche.
func _build_intro_card() -> void:
	var window := OfficeWindow.new("Larp Live — up next", Office.RED, false, preload("res://assets/icons/lucide/presentation.svg"))
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.set_anchors_preset(Control.PRESET_CENTER_TOP)
	window.grow_horizontal = Control.GROW_DIRECTION_BOTH
	window.offset_left = -600
	window.offset_right = 600
	window.offset_top = 140
	window.visible = false
	_intro_card = window

	var queue_style := Office.box(Color.TRANSPARENT, 0, Office.RULE_LIGHT, 0, Vector2(30, 18))
	queue_style.border_width_bottom = 2
	var queue_band := Office.panel(queue_style)
	window.body.add_child(queue_band)
	_intro_queue = GridContainer.new()
	_intro_queue.add_theme_constant_override("h_separation", 9)
	queue_band.add_child(_intro_queue)

	var pad := Office.margin(36, 30, 36, 36)
	window.body.add_child(pad)
	var column := Office.vbox(9)
	pad.add_child(column)
	column.add_child(Office.caption("Now speaking", Office.MUTED, 16))
	var line := Office.hbox(21)
	line.custom_minimum_size.y = 99
	_intro_avatar = Office.dot(Office.GREEN, 66)
	_intro_avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(_intro_avatar)
	_intro_name = Office.label("", 84, 700)
	_intro_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_intro_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_intro_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_intro_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(_intro_name)
	column.add_child(line)
	var topic := Office.hbox(12)
	var lead := Office.label("will give a talk on", 22, 400, Office.MUTED)
	lead.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	topic.add_child(lead)
	_intro_subject = Office.label("", 30, 700, Color("FACC15"))
	_intro_subject.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_intro_subject.add_theme_stylebox_override("normal", Office.box(Office.STRIP, 9, Color.TRANSPARENT, 0, Vector2(18, 4)))
	_intro_subject.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_intro_subject.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	topic.add_child(_intro_subject)
	column.add_child(topic)
	_intro_swapped = Office.label("Your subject was swapped!", 24, 700, Office.RED_TEXT)
	_intro_swapped.hide()
	column.add_child(_intro_swapped)

	# La roue : tournee une fois par manche, a son annonce (CdiPhase) ; ici elle montre le tirage.
	var wheel_box := Office.panel(Office.box(Office.WHITE, 15, Office.RULE, 2, Vector2(27, 21)))
	wheel_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 18
	column.add_child(spacer)
	column.add_child(wheel_box)
	var wheel_row := Office.hbox(27)
	wheel_box.add_child(wheel_row)
	_wheel = EventWheel.new()
	_wheel.custom_minimum_size = Vector2(150, 150)
	_wheel.show_labels = false
	wheel_row.add_child(_wheel)
	var says := Office.vbox(3)
	says.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	says.alignment = BoxContainer.ALIGNMENT_CENTER
	wheel_row.add_child(says)
	says.add_child(Office.caption("The wheel says", Office.MUTED, 16))
	_event_name = Office.label("", 36, 700)
	_event_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	says.add_child(_event_name)
	_event_text = Office.label("", 22, 400, Office.MUTED)
	_event_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_event_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	says.add_child(_event_text)
	_wheel.stopped.connect(func(index: int) -> void:
		var event: Dictionary = TalkEvents.DEFS[index]
		_event_name.text = tr(event["name"])
		_event_text.text = tr(event["text"])
		# VPN ON : le nom de l'orateur disparait des que la roue le revele.
		if TalkEvents.id_at(index) == TalkEvents.VPN:
			_show_intro_name(true)
		Sfx.play("notify"))
	# Larper's Choice : un bouton par evenement (sauf Larper's Choice, le dernier).
	_event_picker = HFlowContainer.new()
	_event_picker.add_theme_constant_override("h_separation", 9)
	_event_picker.add_theme_constant_override("v_separation", 9)
	_event_picker.visible = false
	var group := ButtonGroup.new()
	for i in TalkEvents.DEFS.size() - 1:
		var button := Office.button(TalkEvents.DEFS[i]["name"], "Nav")  # traduit par le bouton lui-meme
		button.toggle_mode = true
		button.button_group = group
		button.add_theme_font_size_override("font_size", 20)
		button.pressed.connect(Game.pick_event.bind(i))
		_event_picker.add_child(button)
	says.add_child(_event_picker)


## Ordre de passage de la manche : passes en pale, l'orateur en vert.
func _fill_intro_queue() -> void:
	for chip in _intro_queue.get_children():
		_intro_queue.remove_child(chip)
		chip.queue_free()
	# Jusqu'a 5 sur une ligne ; au-dela deux lignes, sinon les noms sont coupes (« Kevin (... »).
	var count := maxi(Game.talk_order.size(), 1)
	_intro_queue.columns = count if count <= 5 else ceili(count / 2.0)
	for i in Game.talk_order.size():
		var id := Game.talk_order[i]
		var now := i == Game.talk_index
		var chip := Office.panel(Office.box(Office.GREEN_SOFT if now else Office.WHITE, 12,
			Office.GREEN if now else Office.RULE_LIGHT, 2, Vector2(12, 0)))
		chip.custom_minimum_size.y = 45
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.modulate.a = 0.5 if i < Game.talk_index else 1.0
		var row := Office.hbox(9)
		chip.add_child(row)
		var dot := Office.dot(Net.player_color(id), 21)
		PlayerPicture.put(dot, id)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(dot)
		var nick := Office.label(Net.player_name(id), 18, 600)
		nick.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		nick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		nick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nick.custom_minimum_size.x = 30
		row.add_child(nick)
		_intro_queue.add_child(chip)
	_intro_queue.get_parent().visible = not Game.talk_order.is_empty()


## Barre du haut et bandeau : une appli du PC du bureau par etape de la manche (maquettes B,
## BC) ; le bandeau donne la manche, l'etape et le temps restant (case sombre, _process).
func _refresh_office(phase: Game.Phase) -> void:
	var round_text := "%d / %d" % [Game.round_index + 1, Game.rounds_total]
	var watching := tr("%d watching") % maxi(Net.players.size() - 1, 0)
	var app := "Larp Live"
	var detail := watching
	_bar.set_status("")
	_band.clear()
	_band.visible = true
	_band_clock = null
	_band_voted = null
	match phase:
		Game.Phase.TALK_INTRO:
			_band.add_cell("Round", round_text)
			_band.add_cell("Talk", "%d / %d" % [Game.talk_index + 1, Game.talk_count])
			_band_clock = _band.add_dark_cell("On stage in")
		Game.Phase.TALK:
			_bar.set_status("REC", Office.RED_TEXT, Office.RED)
			# VPN ON : l'orateur est anonyme pour le public ; lui-meme se voit "You".
			var me := Game.is_local_speaker()
			var vpn := TalkEvents.active(TalkEvents.VPN) and not me
			var presenter := _band.add_cell("Presenting", tr("You") if me else "???" if vpn else Net.player_name(Game.speaker_id))
			presenter.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			var cell := presenter.get_parent().get_parent() as Control
			var column := presenter.get_parent()
			cell.remove_child(column)
			var row := Office.hbox(15)
			var avatar := Office.dot(Office.SUBTLE if vpn else Net.player_color(Game.speaker_id), 51)
			PlayerPicture.put(avatar, 0 if vpn else Game.speaker_id)
			avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(avatar)
			row.add_child(column)
			# Orateur au micro coupe : le public sait que ce n'est pas son son qui manque.
			if not vpn and Voice.is_muted(Game.speaker_id):
				var muted := TextureRect.new()
				muted.texture = preload("res://assets/icons/lucide/mic-off.svg")
				muted.modulate = Office.RED_TEXT
				muted.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				muted.custom_minimum_size = Vector2(27, 27)
				muted.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				row.add_child(muted)
			cell.add_child(row)
			var topic := _band.add_cell("Topic", Game.speaker_subject)
			topic.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			topic.add_theme_font_size_override("font_size", 30)
			_band_clock = _band.add_dark_cell("Left")
		Game.Phase.JUDGE:
			_band.add_cell("Round", round_text)
			_band_voted = _band.add_cell("Voted", "0 / %d" % Game.audience().size())
			_band_clock = _band.add_dark_cell("Left")
		Game.Phase.DEBATE:
			_bar.set_status("REC", Office.RED_TEXT, Office.RED)
			_band.visible = false  # le debat a son propre bandeau (AccompliceHud)
		Game.Phase.WRITE, Game.Phase.ANSWERS, Game.Phase.INTRO:
			# Mode complice : chaque etape a sa carte et son bandeau (AccompliceHud).
			app = "Larp Mail" if phase == Game.Phase.WRITE else "Larp Brainstorm" if phase == Game.Phase.ANSWERS else "Larp Live"
			detail = tr("%d colleagues on stage") % Net.players.size() if phase == Game.Phase.WRITE \
				else tr("%d colleagues typing") % Net.players.size() if phase == Game.Phase.ANSWERS else watching
			_band.visible = false
		Game.Phase.VOTE:
			if Game.accomplice_round:
				_bar.set_status("VOTE", Office.RED_TEXT, Office.RED)
			else:
				app = "Larp Poll"
				detail = tr("%d talks today") % Game.talks.size()
			_band.add_cell("Round", round_text)
			_band_voted = _band.add_cell("Voted", "0 / %d" % Net.players.size())
			_band_clock = _band.add_dark_cell("Left")
		Game.Phase.RESULTS:
			app = "Larp Poll" if Game.accomplice_round else "Larp Sheets"
			detail = tr("Results") if Game.accomplice_round else "round%d_results" % (Game.round_index + 1)
			_band.add_cell("Round", round_text)
			_band_clock = _band.add_dark_cell("Next in")
		Game.Phase.FINAL:
			app = "Larp Sheets"
			detail = "performance_review"
			_band.visible = false  # l'ecran final a son propre bandeau (FinalUI)
		_:
			_band.visible = false
	_bar.app_label.text = tr(app)
	_bar.set_detail(detail)


## Defi de la roue (TalkEvents.PROMPTS) : dans le chat de tout le monde, et sur le telephone
## de l'orateur, sorti tout seul pour qu'il le voie.
func _show_prompt(event: StringName) -> void:
	var prompt: Dictionary = TalkEvents.PROMPTS[event]
	var line := tr(TalkEvents.prompt_line(event, Game.round_index, Game.talk_index))
	Sfx.play("notify")
	Game.post_chat(tr(prompt["author"]), line, TalkEvents.def_of(event)["color"])
	if Game.is_local_speaker():
		_phone.prompt = "%s\n%s\n%s" % [tr(prompt["title"]), line, tr(prompt["hint"])]
		_phone.show_notes()
		if _phone.raised:
			_phone.refresh()
		else:
			_toggle_phone()


## Points du dernier expose : le nom de l'orateur surgit, le score monte, puis l'annonce
## de l'orateur suivant (ou le vote) reprend la main.
func _show_gain() -> void:
	if _gain_tween != null:
		_gain_tween.kill()
	_gain_box.hide()
	if Game.talk_gain.is_empty():
		return
	var id := int(Game.talk_gain["id"])
	# Buzzers, plus le defi juge par le public (JUDGE) : le total peut etre negatif.
	var points := int(Game.talk_gain["points"]) + int(Game.talk_gain.get("challenge", 0))
	# VPN ON : l'annonce cache les noms jusqu'au vote, le gain aussi.
	var hidden := Game.phase == Game.Phase.TALK_INTRO and TalkEvents.current() == TalkEvents.VPN
	var player_name := "???" if hidden else Net.player_name(id)
	_gain_label.add_theme_color_override("font_color", Office.INK if hidden else Net.player_text_color(id))
	var judged := Game.talk_gain.has("challenge")
	_gain_detail.visible = judged
	if judged:
		_gain_detail.text = tr("Challenge: %d yes, %d no") % [int(Game.talk_gain["yes"]), int(Game.talk_gain["no"])]
	var intro_was_visible := _intro_card.visible
	_intro_card.hide()
	var set_points := func(value: float) -> void:
		_gain_label.text = "%s\n%+d" % [player_name, roundi(value)]
	set_points.call(0.0)
	_gain_card.scale = Vector2.ZERO
	_gain_box.show()
	Sfx.play("talk_end", -6.0)
	# La carte grossit et rapetisse (pas de fondu : le verre ne suivrait pas modulate).
	_gain_tween = create_tween()
	_gain_tween.tween_property(_gain_card, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_gain_tween.tween_method(set_points, 0.0, float(points), 0.8)
	_gain_tween.tween_callback(Sfx.play.bind("score_soft" if points > 0 else "boo", -6.0 if points > 0 else -14.0))
	_gain_tween.tween_interval(1.6 if judged else 1.0)  # le temps de lire les oui / non
	_gain_tween.tween_property(_gain_card, "scale", Vector2.ZERO, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	_gain_tween.tween_callback(func() -> void:
		_gain_box.hide()
		_intro_card.visible = intro_was_visible)


## Carte du JUDGE, sur le modele de la carte d'annonce : le defi, la question, Oui / Non.
func _build_judge_card() -> void:
	_judge_box = CenterContainer.new()
	_judge_box.theme = Office.theme()
	_judge_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_judge_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_judge_box.hide()
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _card_style(Vector2(48, 36)))
	card.custom_minimum_size = Vector2(900, 0)
	_judge_box.add_child(card)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 14)
	card.add_child(rows)
	var label := func(size: int, color: Color) -> Label:
		var made := Label.new()
		made.add_theme_font_override("font", Office.font(600))
		made.add_theme_font_size_override("font_size", size)
		made.add_theme_color_override("font_color", color)
		made.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rows.add_child(made)
		return made
	_judge_kind = label.call(20, Office.MUTED)
	_judge_title = label.call(42, Office.INK)
	_judge_line = label.call(30, Office.AMBER_TEXT)
	_judge_buttons = HBoxContainer.new()
	_judge_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_judge_buttons.add_theme_constant_override("separation", 24)
	rows.add_child(_judge_buttons)
	for answer: bool in [true, false]:
		var button := Office.button("", "Primary" if answer else "Danger")
		button.text = "Yes" if answer else "No"
		button.custom_minimum_size = Vector2(240, 76)
		button.add_theme_font_size_override("font_size", 34)
		button.pressed.connect(func() -> void:
			Game.judge_challenge(answer)
			_judge_buttons.hide()
			Sfx.play("vote_cast"))
		_judge_buttons.add_child(button)
	_judge_status = label.call(21, Office.MUTED)
	Game.vote_progress_changed.connect(func(done: int, total: int) -> void:
		if Game.phase == Game.Phase.JUDGE:
			_set_judge_status(done, total))
	_hud.get_parent().add_child(_judge_box)


## Remplit la carte du JUDGE pour le defi de l'expose qui vient de finir.
func _fill_judge() -> void:
	var event := TalkEvents.current()
	var prompt: Dictionary = TalkEvents.PROMPTS.get(event, {})
	_judge_box.visible = not prompt.is_empty()
	if prompt.is_empty():
		return
	var speaking := Game.is_local_speaker()
	_judge_kind.text = tr(prompt["title"])
	_judge_title.text = tr("The audience is judging your challenge") if speaking \
		else tr(prompt["ask"]) % Net.player_name(Game.speaker_id)
	_judge_line.text = tr(TalkEvents.prompt_line(event, Game.round_index, Game.talk_index))
	_judge_buttons.visible = not speaking and not Game.is_spectating()
	_set_judge_status(0, Game.audience().size())


func _set_judge_status(done: int, total: int) -> void:
	var count := tr("%d / %d voted") % [done, total]
	_judge_status.text = tr("Vote sent!") + "  ·  " + count if Game.has_judged else count


func _show_intro_name(hidden: bool) -> void:
	var shown := "???" if hidden else Net.player_name(Game.speaker_id)
	_intro_name.text = shown
	# Ligne de hauteur fixe : le nom rapetisse avec sa longueur au lieu de deborder.
	_intro_name.add_theme_font_size_override("font_size", 84 if shown.length() <= 10 else 69 if shown.length() <= 16 else 57)
	_intro_avatar.add_theme_stylebox_override("panel", Office.box(Office.SUBTLE if hidden else Net.player_color(Game.speaker_id), 66))
	PlayerPicture.put(_intro_avatar, 0 if hidden else Game.speaker_id)
	# VPN ON : l'ordre de passage dirait qui parle.
	_intro_queue.get_parent().visible = not hidden and not Game.talk_order.is_empty()


## Effets de l'evenement de la manche, appliques sur chaque machine pendant les exposes et
## retires aux autres phases. Bonus Points est compte par l'hote au vote.
func _apply_round_event() -> void:
	# VPN ON : voix d'extraterrestre, tres grave ou tres aigue selon le joueur.
	# Drunk View : voix pateuse, plus grave avec un tremolo.
	# Helium, Deep State, Shaky Voice : hauteur, tremolo. Mime Time, Silent Crowd : micros coupes.
	_apply_voices()
	# Hear no Larp : l'orateur n'entend rien (bus Master coupe chez lui).
	AudioServer.set_bus_mute(0, TalkEvents.active(TalkEvents.DEAF) and Game.is_local_speaker())
	# Closed Book, notes melangees... : le telephone relit l'etat.
	_phone.refresh()
	_apply_walk_speed()
	# Blind Artist : l'ecran disparait chez l'orateur seulement (il vise toujours sa surface).
	if _screen_mesh != null:
		_screen_mesh.visible = not (TalkEvents.active(TalkEvents.BLIND_ARTIST) and Game.is_local_speaker())
	# Orateur seulement (retour du test du 2026-12-06 : pas drole pour le public).
	_sleep_shade.visible = TalkEvents.active(TalkEvents.SLEEPY) and Game.is_local_speaker()
	_set_lighting(TalkEvents.active(TalkEvents.BLACKOUT), TalkEvents.active(TalkEvents.GRAYSCALE))


## Voix de chacun selon l'evenement de la roue.
func _apply_voices() -> void:
	for id in Net.player_ids():
		var voice := TalkEvents.voice_effect(id, Game.round_index)
		Voice.set_effect(id, voice[0], voice[1], voice[2])


## Lumieres de la salle : d'origine, ou eteintes (Blackout) et sans couleurs (Grayscale).
## Disco les recolore ensuite a chaque image (_process).
func _set_lighting(blackout: bool, gray: bool) -> void:
	for light: Light3D in _lights:
		light.visible = _lights[light][0] and (not blackout or String(light.name) in TalkEvents.BLACKOUT_KEEP)
		light.light_color = _lights[light][1]
	if _env != null:
		_env.adjustment_saturation = 0.0 if gray else _env_saturation
		_env.ambient_light_energy = _env_ambient * (TalkEvents.BLACKOUT_AMBIENT if blackout else 1.0)


# =============================================================================
# Logo LARP IT (lourd, on peut le prendre)
# =============================================================================

## Le logo devient un meuble mobile lourd, avec une boite de collision a sa taille et a sa
## place (son ancienne boite fixe etait restee la ou il etait avant).
func _build_logo() -> void:
	var mesh := _stage.get_node_or_null("LarpItLetters") as MeshInstance3D
	if mesh == null:
		return
	var box := mesh.get_aabb()
	var place := mesh.global_transform
	mesh.get_parent().remove_child(mesh)
	_logo = MovableProp.make(mesh, box.size, Transform3D.IDENTITY, logo_mass, box.get_center() - Vector3(0.0, box.size.y / 2.0, 0.0))
	_logo.name = "LarpItLogo"
	_logo.pickable = logo_movable
	_logo.anchored = not logo_movable
	_logo.freeze = not logo_movable
	_logo.hold_follow = logo_follow
	_logo.continuous_cd = true
	_logo.sleeping = true  # il attend a sa place qu'on y touche
	_logo.transform = _stage.global_transform.affine_inverse() * place
	_stage.add_child(_logo)
	_logo.index = 0
	# Pas de contour GrabOutline sur ce logo (retour du 2026-12-01) : il est assez gros pour
	# se voir, seule l'aide Grab / Drop signale qu'on peut le prendre.
	Game.prop_moved.connect(func(index: int, at: Transform3D) -> void:
		if index == 0 and is_instance_valid(_logo) and _logo.pickable:
			_logo.follow(at))


## Logo vise : l'aide Grab / Drop suit (pas de contour sur le logo).
func _update_logo_aim() -> void:
	_hud.set_logo_hint(not _holding_logo and _aiming_logo(), _holding_logo)


## Le joueur vise le logo, a portee de main.
func _aiming_logo() -> bool:
	if _logo == null or not _logo.pickable or not _walker.is_active():
		return false
	var from := _camera.global_position
	var query := PhysicsRayQueryParameters3D.create(from, from - _camera.global_basis.z * logo_reach,
			1 | MovableProp.LAYER, [_walker.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).get("collider") == _logo


func _grab_logo() -> void:
	var me := _avatar_of(Net.local_id())
	if me != null and me.is_ragdoll():
		return  # renverse : on ne ramasse rien
	if _logo.freeze:
		return  # un autre joueur le porte (il le suit) : a deux, chacun le voyait ailleurs
	_holding_logo = true
	_logo_basis = Basis(Vector3.UP, _walker.yaw).inverse() * _logo.global_basis.orthonormalized()
	_logo.add_collision_exception_with(_walker)
	_apply_walk_speed()
	_carry_logo()
	Sfx.play("ui_click", -8.0)


## Le logo suit le regard : porte bas devant soi, presque au sol, quand on regarde droit
## devant (il est lourd ; ses lettres ajourees laissent voir devant), il monte quand on leve
## la tete et reste au sol, devant les pieds, quand on la baisse.
func _carry_logo() -> void:
	if not _holding_logo:
		return
	# Bouton relache sans que l'evenement arrive (menu ouvert, fenetre quittee) : on lache.
	if not Input.is_action_pressed(&"grab"):
		_drop_logo(_walker.velocity)
		return
	var upright := Basis(Vector3.UP, _walker.yaw) * _logo_basis
	# Base du logo a logo_hold_low sous les yeux en regardant droit devant : son centre est
	# plus haut de sa demi-hauteur.
	var drop := logo_hold_low - _logo.extent_along(Vector3.UP, upright)
	_logo.hold_in_view(_camera.global_position, _walker.yaw, _pitch, logo_hold_distance, drop,
			upright, _walker.global_position.y, logo_body_radius)


## Lache le logo a la vitesse `velocity` (un petit lancer s'il va vite).
func _drop_logo(velocity: Vector3) -> void:
	if not _holding_logo:
		return
	_holding_logo = false
	_apply_walk_speed()
	if not is_instance_valid(_logo):
		return
	_logo.release(velocity)
	var logo := _logo
	# Le temps qu'il s'eloigne avant que le corps du joueur ne bute dessus.
	get_tree().create_timer(0.6).timeout.connect(func() -> void:
		if is_instance_valid(logo) and is_instance_valid(_walker):
			logo.remove_collision_exception_with(_walker))


## Vitesse de marche : evenement de la roue, et plus lent en portant le logo.
func _apply_walk_speed() -> void:
	_walker.walk_speed = _base_walk_speed * TalkEvents.walk_scale(Game.is_local_speaker()) \
			* (logo_walk_scale if _holding_logo else 1.0)
