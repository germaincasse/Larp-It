extends Node3D
## Ecran du CDI (un open space de bureau) : salle d'attente (LOBBY), annonce de la manche
## (INTRO) et recherches sur les PC (RESEARCH).
##
## La salle (res://scenes/world/cdi_room.tscn) contient 8 postes. Chaque joueur recoit
## un poste selon son rang d'arrivee (Net.player_slot). Les avatars sont deja poses sur
## les postes dans la scene : on les affiche, on les colore, ou on les cache.
##
## On s'y promene a la premiere personne (noeud Walker, comme dans la salle de conference) :
##   - au LOBBY, on ne marche pas : son avatar se tient debout dans l'allee, derriere son
##     poste, et la camera le cadre (sa couleur, son chapeau, sa tete) ;
##   - en RESEARCH, chacun demarre assis devant son bureau (plein ecran). "Se lever" dans le
##     menu Demarrer, ou une touche de deplacement (fleches comprises), le fait marcher dans
##     la salle ; C pres de son poste, ou un clic gauche sur son fauteuil ou son laptop, le
##     rassoit. Clic gauche : prendre l'objet vise (puis le lacher), clic droit : le lancer.
## Les ecrans des laptops ne montrent jamais le contenu d'un autre joueur : en RESEARCH,
## ceux des autres affichent un filtre de confidentialite sombre, et le sien une capture
## de son propre bureau prise sur sa machine (rien ne passe par le reseau).
## La position de chacun part par Game.send_move ; les avatars des autres suivent.

## Duree du travelling de la vue d'ensemble vers le poste du joueur, en secondes.
@export var camera_move_time: float = 1.8
@export_group("Lobby camera")
## Salle d'attente : le joueur local se leve dans l'allee, tourne vers la camera, pour voir sa
## personnalisation. Distance de la camera a l'avatar, en metres.
@export var lobby_camera_distance: float = 3.0
## Hauteur de la camera au-dessus des pieds de l'avatar, en metres.
@export var lobby_camera_height: float = 1.45
## Hauteur du point vise sur l'avatar, au-dessus de ses pieds, en metres.
@export var lobby_look_height: float = 1.12
## Decalage du point vise vers la droite de l'ecran, en metres : l'avatar se place a gauche,
## le panneau de personnalisation a cote de lui, la fenetre du lobby a droite.
@export var lobby_frame_shift: float = 1.3
## Quart de tour de l'avatar par rapport a la camera (radians) : de trois quarts, le chapeau
## se voit mieux que de face.
@export var lobby_avatar_turn: float = 0.4
@export_group("")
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
## Distance (depuis les yeux) a laquelle on attrape un objet ou clique sur l'enceinte (clic
## gauche), en metres.
@export var pick_reach: float = 2.4
## Distance (px) entre la fleche vers la salle des serveurs et le bord de l'ecran.
@export var router_arrow_margin: float = 90.0
## Distance de l'objet tenu en main devant les yeux, en metres (plus sa demi-taille).
@export var hold_distance: float = 0.55
## L'objet tenu se place un peu sous la ligne du regard, de tant de metres : il ne cache pas
## le viseur.
@export var hold_drop: float = 0.15
## Rayon du corps autour des yeux, en metres : l'objet tenu reste devant, meme en regardant
## a ses pieds (il traverse le corps du joueur, voir MovableProp.hold_in_view).
@export var hold_body_radius: float = 0.3
## Vitesse d'un objet lance (clic droit), en metres par seconde.
@export var throw_speed: float = 9.0

const MOVE_SEND_INTERVAL := 0.08
const GRAB_ICON := preload("res://assets/icons/lucide/hand.svg")
const MUSIC_ICON := preload("res://assets/icons/lucide/volume-2.svg")
const SIT_ICON := preload("res://assets/icons/lucide/armchair.svg")
const ROUTER_ICON := preload("res://assets/icons/lucide/router.svg")
const THROW_ICON := preload("res://assets/icons/lucide/send.svg")
const PLUG_ICON := preload("res://assets/icons/lucide/plug.svg")
const HACK_ICON := preload("res://assets/icons/lucide/zap.svg")
const USB_ICON := preload("res://assets/icons/lucide/usb.svg")
## (larpeur) L'ecran du joueur dont le routeur porte sa cle USB, en haut a droite.
const PIP_SCENE := preload("res://scenes/desktop/hack_console/hack_target_tile.tscn")
## Parties de son poste (noeuds du modele pc_station.glb) sur lesquelles un clic fait s'asseoir.
const SEAT_PARTS: Array[StringName] = [&"Chair", &"Laptop", &"LaptopLid"]
## Assis au PC, les fleches font se lever (pas les lettres de deplacement : on tape au clavier).
const ARROW_KEYS: Array[Key] = [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]
const OS_THEME := preload("res://assets/ui/os_theme.tres")

## Le joueur local marche (corps Walker actif) au lieu d'etre assis a son poste.
var _walking := false
var _pitch := 0.0
var _step_distance := 0.0
var _move_timer := 0.0
var _last_sent_move: Array = []
var _camera_tween: Tween
## id du joueur -> derniere position recue { "position", "yaw", "pitch", "seated" }.
var _remote: Dictionary = {}
## id du joueur -> metres marches par son avatar depuis son dernier bruit de pas.
var _remote_steps: Dictionary = {}
## Avatar -> sa place d'origine dans la scene (Transform3D local), assis a son poste.
var _home: Dictionary = {}
## Avatar -> vrai tant qu'il se promene hors de son poste.
var _roaming: Dictionary = {}
## Numero de poste -> materiau d'origine de l'ecran de son laptop.
var _screen_materials: Dictionary = {}
var _privacy_material: StandardMaterial3D
## Meubles mobiles par numero (MovableProp.index).
var _props: Array[MovableProp] = []
## Objet tenu en main par le joueur local (null : mains vides), et son orientation par
## rapport au regard (il tourne avec le joueur).
var _held: MovableProp
var _held_basis := Basis.IDENTITY
## Objet dont le contour est allume (vise, a portee), null si aucun.
var _lit_prop: MovableProp
## Routeur dont le contour est allume, de meme.
var _lit_router: WifiRouter
## (larpeur) Routeur ou sa cle USB est branchee (null : nulle part), et l'ecran de son joueur.
var _usb_router: WifiRouter
var _pip: HackTargetTile
## Maillages de son poste qui font s'asseoir (SEAT_PARTS), et le poste auquel ils appartiennent.
var _seat_meshes: Array[MeshInstance3D] = []
var _seat_meshes_slot := -1
## Vrai tant que le contour de son poste est allume (on le vise, un clic assoit).
var _seat_lit := false
## Petite fenetre de l'enceinte : choisir un MP3, ou la couper.
var _link_dialog := PanelContainer.new()
var _link_stop := Button.new()
var _mp3_button := Button.new()
var _mp3_picker := FileDialog.new()

@onready var _room: CdiRoom = %Room
@onready var _camera: Camera3D = %Camera
@onready var _walker: Walker = %Walker
@onready var _lobby_ui: Control = %LobbyUI
@onready var _desktop: Desktop = %Desktop
@onready var _walk_hud: Control = %WalkHud
@onready var _sit_pill: Control = %SitPill
## Pastille du clic gauche (action grab) : Grab, Drop, Music ou Sit selon ce qu'on vise.
@onready var _grab_pill: Control = %GrabPill
@onready var _grab_icon: TextureRect = %GrabIcon
@onready var _grab_text: Label = %GrabText
## Pastille du clic droit (action throw) : Throw, quand on tient un objet.
@onready var _throw_pill: Control = %ThrowPill
@onready var _throw_icon: TextureRect = _throw_pill.get_node("HBox/Icon")
@onready var _throw_text: Label = %ThrowText
@onready var _seat_hud: Control = %SeatHud
## Temps restant de la recherche, quand la barre des taches du PC ne le montre pas.
@onready var _timer_pill: Control = %TimerPill
@onready var _timer_text: Label = %TimerText
## Fleche vers la salle des serveurs, au bord de l'ecran (_update_router_arrow) ; seule sa fleche tourne.
@onready var _router_arrow: Control = %RouterArrow
@onready var _router_arrow_icon: Control = %RouterArrow.get_node("Arrow")
## Revenu en pleine manche (Game.is_spectating) : "Back next round" jusqu'a la suivante.
@onready var _wait_card: Control = %WaitCard
## Fenetres Office (maquette BC-Topic) : "New topic" a la phase WRITE, son sujet a INTRO,
## dans un calque plein ecran (_intro), avec la barre du haut et le bandeau.
var _intro := Control.new()
var _bar: OfficeBar
var _band: OfficeBand
var _band_clock: Label
var _topic_window: OfficeWindow
var _from_label: Label
## Champ du sujet a ecrire (phase WRITE).
var _topic_input: LineEdit
var _topic_count: Label
var _send_button: Button
## (phase WRITE) Trois sujets du jeu proposes dans le pied de la fenetre, pour qui n'a pas
## d'idee : un clic remplit le champ (retour du test du 2026-12-06).
var _suggestions: HBoxContainer
var _brief_window: OfficeWindow
var _brief_kicker: Label
var _brief_subject: Label
var _brief_note: Label
## La roue de la manche, tournee pendant l'annonce (INTRO) ; la conference montre ensuite son tirage.
var _wheel_box: Control
var _wheel: EventWheel
var _event_name: Label
var _event_text: Label
var _pc_call := Label.new()
## (larpeur, debout) Sa cle USB et le hack copie dessus, en bas a gauche, jusqu'a ce qu'il parte.
var _usb_pill: PanelContainer
var _usb_name: Label


func _ready() -> void:
	Net.players_changed.connect(_refresh_avatars)
	Game.phase_changed.connect(_apply_phase)
	Game.brief_changed.connect(_fill_intro)
	Game.player_moved.connect(_on_player_moved)
	# Pastille "Stand up" en bas a droite : un clic fait se lever (les fleches aussi).
	var stand_pill := %StandPill as Control
	stand_pill.gui_input.connect(func(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			stand_pill.accept_event()
			Sfx.play("ui_click")
			_stand_up())
	stand_pill.mouse_entered.connect(func() -> void: stand_pill.modulate = Color(1.15, 1.15, 1.15))
	stand_pill.mouse_exited.connect(func() -> void: stand_pill.modulate = Color.WHITE)
	_build_mail()
	_build_usb_pill()
	# Larpeur debout quand son PC se libere : ses secondes ne partent qu'une fois assis.
	_pc_call.text = "Your PC is free: sit down to research your subject!"
	_pc_call.theme_type_variation = &"HudTitle"
	_pc_call.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pc_call.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_KEEP_SIZE, 120)
	_pc_call.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pc_call.visible = false
	_walk_hud.add_sibling(_pc_call)
	Game.screen_layout_received.connect(func(id: int) -> void:
		if _pip_mirror(id) != null:
			_pip.mirror.apply_layout(Game.screen_layouts[id]))
	Game.screen_page_received.connect(func(id: int) -> void:
		if _pip_mirror(id) != null:
			_pip.mirror.apply_page(Game.screen_pages[id]))
	Game.hack_frame_received.connect(func(id: int, jpg: PackedByteArray, cursor: Vector2) -> void:
		if _pip_mirror(id) != null and id in Game.hacked_players:
			_pip.mirror.show_frame(jpg, cursor))
	# Numero de chaque meuble mobile (rendus mobiles par la salle), le meme chez tous : ordre de l'arbre.
	for prop: MovableProp in get_tree().get_nodes_in_group(&"movable_props"):
		prop.index = _props.size()
		_props.append(prop)
	Game.prop_moved.connect(func(index: int, place: Transform3D) -> void:
		if index < _props.size() and is_instance_valid(_props[index]):
			_props[index].follow(place))
	Game.speaker_stopped.connect(_room.stop_music)
	Game.speaker_mp3_received.connect(_room.set_music_mp3)
	_build_link_dialog()
	_refresh_keys()
	# Touches reattribuees dans les parametres (menu Echap) : les rappels suivent.
	Profile.bindings_changed.connect(_refresh_keys)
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
	get_viewport().disable_3d = false


## Rappels de touches du HUD de marche, d'apres les touches du joueur (Profile), et le mot
## qui dit ce que fait chacune (les pastilles ne se traduisent pas seules : leurs touches,
## "C" par exemple, ne doivent pas passer par la traduction). Les boutons de la souris sont des
## icones (TalkHud.show_binding). Le mot et l'icone de Grab changent selon ce qu'on vise, voir
## _update_pills. Pas de rappel pour marcher, sauter ou ouvrir le menu : ce sont des
## commandes classiques (retour client), seules les actions propres au jeu en ont un. La
## pastille "Stand up" n'a pas de touche : c'est un bouton (clic), les fleches en plus.
func _refresh_keys() -> void:
	if not is_node_ready():
		return
	(%SitKeyLabel as Label).text = TalkHud.key_label(&"talk_sit")
	TalkHud.show_binding(&"grab", _grab_pill.get_node("HBox/Key"), _grab_pill.get_node("HBox/Mouse"))
	TalkHud.show_binding(&"throw", _throw_pill.get_node("HBox/Key"), _throw_pill.get_node("HBox/Mouse"))
	(%SitText as Label).text = tr("Sit")
	(%StandText as Label).text = tr("Stand up")
	(%ThrowText as Label).text = tr("Throw")


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_refresh_keys()


func _apply_phase(phase: Game.Phase) -> void:
	_lobby_ui.visible = phase == Game.Phase.LOBBY
	_intro.visible = phase == Game.Phase.INTRO  # WRITE : la carte arrive une fois assis (_fill_write)
	_bar.visible = phase in [Game.Phase.WRITE, Game.Phase.INTRO] and not Game.is_spectating()
	_topic_input.visible = phase == Game.Phase.WRITE
	_suggestions.visible = phase == Game.Phase.WRITE
	# Chaque phase commence avec tout le monde a son poste.
	_remote.clear()
	_last_sent_move = []
	for avatar: Avatar in _home:
		_send_home(avatar)
	_set_walking(false)
	_refresh_screens()
	_wait_card.visible = Game.is_spectating()
	if Game.is_spectating():
		# Revenu en pleine manche : vue de la salle, sans PC ni carte d'annonce (son role et
		# son sujet viendront avec la manche suivante).
		_intro.visible = false
		_topic_input.visible = false
		_suggestions.visible = false
		_place_camera(_overview_transform())
		_refresh_avatars()
		return
	match phase:
		Game.Phase.LOBBY:
			# Salle d'attente : camera sur son avatar (_frame_lobby, apres _refresh_avatars).
			_place_camera(_lobby_transform())
		Game.Phase.WRITE:
			_move_camera(_seat_camera_transform())
			_fill_write()
		Game.Phase.INTRO:
			_fill_intro()
			_spin_wheel()
			_move_camera(_seat_camera_transform())
		Game.Phase.RESEARCH:
			_place_camera(_seat_camera_transform())
			_desktop.start_session()
	_refresh_avatars()


## Barre "Larp Mail", bandeau, fenetre "New topic" (De, A, le sujet ; idees et Envoyer en bas)
## et fenetre du sujet recu (INTRO).
func _build_mail() -> void:
	_intro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_intro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intro.visible = false
	_walk_hud.add_sibling(_intro)
	_bar = OfficeBar.new(tr("Larp Mail"))
	_bar.add_leave_button(tr("Leave"), func() -> void:
		ConfirmDialog.ask(self, tr("Leave the game?"), tr("Leave"), Net.leave))
	_bar.visible = false
	_intro.add_sibling(_bar)
	_band = OfficeBand.new()
	_intro.add_child(_band)

	_topic_window = _mail_window("New topic", Office.BLUE, "notebook-pen")
	var sheet := Office.panel(Office.box(Office.WHITE, 0, Color.TRANSPARENT, 0, Vector2(30, 0)))
	_topic_window.body.add_child(sheet)
	var rows := Office.vbox(0)
	sheet.add_child(rows)
	_from_label = Office.label("", 21, 600)
	_from_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_mail_row(rows, "From", _from_label, 66)
	var to := Office.label("A random colleague", 21, 600)
	to.add_theme_stylebox_override("normal", Office.box(Color("EEF0F3"), 30, Color.TRANSPARENT, 0, Vector2(18, 4)))
	var to_row := _mail_row(rows, "To", to, 66)
	var why := Office.label("· they research it and give the talk", 21, 400, Office.MUTED)
	why.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	to_row.add_child(why)
	_topic_input = LineEdit.new()
	_topic_input.max_length = Game.MAX_TOPIC_LENGTH
	_topic_input.placeholder_text = "Ketchup"
	_topic_input.custom_minimum_size.y = 78
	_topic_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_topic_input.add_theme_font_size_override("font_size", 33)
	_topic_input.add_theme_font_override("font", Office.font(600))
	var field_style := Office.box(Office.WHITE, 12, Office.GREEN, 3, Vector2(21, 0))
	_topic_input.add_theme_stylebox_override("normal", field_style)
	_topic_input.add_theme_stylebox_override("focus", field_style)
	_topic_input.add_theme_stylebox_override("read_only", Office.box(Office.PANEL, 12, Office.RULE, 2, Vector2(21, 0)))
	_topic_input.text_submitted.connect(_send_topic)
	_topic_input.text_changed.connect(func(text: String) -> void:
		_topic_count.text = "%d / %d" % [text.length(), Game.MAX_TOPIC_LENGTH])
	_mail_row(rows, "Topic", _topic_input, 114, true)

	var foot := _topic_window.footer()
	var ideas := Office.label("Ideas", 20, 400, Office.MUTED)
	ideas.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(ideas)
	_suggestions = Office.hbox(12)
	_suggestions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_suggestions)
	for i in 3:
		var idea := Office.button("")
		idea.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		idea.custom_minimum_size.y = 45
		idea.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		idea.add_theme_font_size_override("font_size", 19)
		idea.clip_text = true
		idea.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		idea.custom_minimum_size.x = 60
		for state in ["normal", "hover", "pressed"]:
			var style: StyleBoxFlat = Office.theme().get_stylebox(state, &"Button").duplicate()  # pas encore dans l'arbre
			style.set_corner_radius_all(30)
			style.content_margin_left = 18
			style.content_margin_right = 18
			idea.add_theme_stylebox_override(state, style)
		idea.pressed.connect(func() -> void:
			if not _topic_input.editable:
				return
			Sfx.play("ui_click")
			_topic_input.text = idea.text
			_topic_input.caret_column = idea.text.length()
			_topic_input.text_changed.emit(idea.text)
			_topic_input.grab_focus())
		_suggestions.add_child(idea)
	_topic_count = Office.label("", 18, 400, Office.MUTED)
	_topic_count.add_theme_font_override("font", Office.font(400, true))
	_topic_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(_topic_count)
	_send_button = Office.button("Send topic", "Primary")
	_send_button.custom_minimum_size.y = 66
	_send_button.add_theme_font_size_override("font_size", 22)
	_send_button.pressed.connect(func() -> void: _send_topic(_topic_input.text))
	foot.add_child(_send_button)

	# Sujet recu : role, sujet en gros (rapetisse avec sa longueur), consigne.
	_brief_window = _mail_window("Your topic", Office.GREEN, "file-text")
	var only := Office.label("Only you see this", 18, 600, Office.MUTED)
	only.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_brief_window.title_bar.add_child(only)
	var pad := Office.margin(36, 27, 36, 33)
	_brief_window.body.add_child(pad)
	var column := Office.vbox(21)
	pad.add_child(column)
	var box := Office.panel(Office.box(Office.WHITE, 15, Office.GREEN, 3, Vector2(30, 24)))
	box.custom_minimum_size.y = 252
	column.add_child(box)
	var inside := Office.vbox(6)
	inside.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(inside)
	_brief_kicker = Office.caption("", Office.GREEN_TEXT, 16)
	_brief_kicker.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	inside.add_child(_brief_kicker)
	_brief_subject = Office.label("", 66, 700)
	_brief_subject.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_brief_subject.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_brief_subject.max_lines_visible = 2
	inside.add_child(_brief_subject)
	var strip := Office.panel(Office.box(Office.INK, 15, Color.TRANSPARENT, 0, Vector2(27, 21)))
	column.add_child(strip)
	_brief_note = Office.label("", 25, 600, Office.WHITE)
	_brief_note.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_brief_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	strip.add_child(_brief_note)

	# La roue, comme sur la carte d'annonce des exposes (StagePhase), mais au tout debut de la manche.
	_wheel_box = Office.panel(Office.box(Office.WHITE, 15, Office.RULE, 2, Vector2(27, 15)))
	column.add_child(_wheel_box)
	var wheel_row := Office.hbox(27)
	_wheel_box.add_child(wheel_row)
	_wheel = EventWheel.new()
	_wheel.custom_minimum_size = Vector2(132, 132)
	_wheel.show_labels = false
	wheel_row.add_child(_wheel)
	var says := Office.vbox(3)
	says.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	says.alignment = BoxContainer.ALIGNMENT_CENTER
	wheel_row.add_child(says)
	says.add_child(Office.caption("The wheel says", Office.MUTED, 16))
	_event_name = Office.label("", 33, 700)
	_event_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	says.add_child(_event_name)
	_event_text = Office.label("", 21, 400, Office.MUTED)
	_event_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_event_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	says.add_child(_event_text)
	_wheel.stopped.connect(func(index: int) -> void:
		_event_name.text = tr(TalkEvents.DEFS[index]["name"])
		_event_text.text = tr(TalkEvents.DEFS[index]["text"])
		Sfx.play("notify"))


func _mail_window(title: String, color: Color, glyph: String) -> OfficeWindow:
	var window := OfficeWindow.new(title, color, false, load("res://assets/icons/lucide/%s.svg" % glyph))
	window.set_anchors_preset(Control.PRESET_CENTER_TOP)
	window.grow_horizontal = Control.GROW_DIRECTION_BOTH
	window.offset_left = -525
	window.offset_right = 525
	window.offset_top = 210
	_intro.add_child(window)
	return window


## Ligne "From / To / Topic" du message : libelle gris a gauche, contenu a droite.
func _mail_row(parent: Control, caption: String, content: Control, height: int, last := false) -> HBoxContainer:
	var style := Office.box(Color.TRANSPARENT)
	if not last:
		style.border_color = Office.RULE_LIGHT
		style.border_width_bottom = 2
	var row_panel := Office.panel(style)
	row_panel.custom_minimum_size.y = height
	parent.add_child(row_panel)
	var row := Office.hbox(18)
	row_panel.add_child(row)
	var label := Office.label(caption, 21, 400, Office.MUTED)
	label.custom_minimum_size.x = 120
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	content.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(content)
	return row


## Bandeau du haut : la manche, l'etape, le temps restant (case sombre, _process).
func _fill_band(step: String) -> void:
	_band.clear()
	_band.add_cell("Round", "%d / %d" % [Game.round_index + 1, Game.rounds_total])
	_band.add_cell("Step", step)
	_band_clock = _band.add_dark_cell("Left")
	_bar.set_detail(tr("%d colleagues at their desks") % Net.players.size())


func _fill_write() -> void:
	_fill_band("Write a topic")
	_topic_window.visible = true
	_brief_window.visible = false
	_from_label.text = Net.player_name(Net.local_id())
	_topic_input.clear()
	_topic_input.text_changed.emit("")
	_set_topic_sent(Game.topic_sent)
	_fill_suggestions()
	get_tree().create_timer(Game.SEAT_TIME).timeout.connect(func() -> void:
		if Game.phase == Game.Phase.WRITE:
			_intro.visible = true
			_topic_input.grab_focus())


func _set_topic_sent(sent: bool) -> void:
	_topic_input.editable = not sent
	_suggestions.visible = not sent
	_send_button.disabled = sent
	_send_button.text = tr("Sent ✓") if sent else tr("Send topic")


## Trois sujets au hasard parmi ceux du jeu (langue du salon), tous differents.
func _fill_suggestions() -> void:
	var pool: Array[String] = []
	for entry: Dictionary in Game.topic_entries():
		for s: Variant in entry.get("subjects", []):
			if s is Dictionary:
				var topic_name := str((s as Dictionary).get("name", "")).strip_edges()
				if not topic_name.is_empty() and topic_name.length() <= Game.MAX_TOPIC_LENGTH:
					pool.append(topic_name)
	pool.shuffle()
	var buttons := _suggestions.get_children()
	for i in buttons.size():
		(buttons[i] as Button).visible = i < pool.size()
		if i < pool.size():
			var idea := buttons[i] as Button
			idea.text = pool[i]
			# clip_text ramene le bouton a sa taille mini : largeur du texte, plafonnee pour 3 pastilles
			var text_width := idea.get_theme_font(&"font").get_string_size(pool[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
			idea.custom_minimum_size.x = minf(text_width + idea.get_theme_stylebox(&"normal").get_minimum_size().x + 4, 230)


func _send_topic(text: String) -> void:
	if text.strip_edges().is_empty() or Game.topic_sent:
		return
	Game.submit_topic(text)
	_set_topic_sent(true)
	Sfx.play("ui_click")


func _fill_intro() -> void:
	if Game.phase == Game.Phase.WRITE:
		return  # le brief arrive juste avant INTRO : on ne cache pas encore le champ
	_fill_band("Your topic")
	_topic_window.visible = false
	_brief_window.visible = true
	# Le moins de texte possible : le sujet en gros, le theme au-dessus.
	if Game.is_larper:
		_brief_kicker.text = tr("YOU ARE THE LARPER")
		_brief_note.text = "%s · %s" % [tr("Sabotage the others"), Game.theme]
	else:
		_brief_kicker.text = Game.theme
		_brief_note.text = tr("Research it on your PC, then give the talk.")
	# Mode equipes (les equipes arrivent avec INTRO, juste apres le brief).
	var mates := Game.teammates()
	if not mates.is_empty():
		var names := PackedStringArray(mates.map(func(id: int) -> String: return Net.player_name(id)))
		_brief_note.text += "\n" + tr("Team with %s: one shared PC, a private voice room") % ", ".join(names)
	_brief_subject.text = Game.subject if not Game.subject.is_empty() else "???"  # larpeur : decouvert sur scene
	var length := _brief_subject.text.length()
	_brief_subject.add_theme_font_size_override("font_size", 96 if length <= 16 else 66 if length <= 32 else 48)


## La roue de la manche tourne pendant l'annonce et s'arrete un peu avant la recherche.
func _spin_wheel() -> void:
	_wheel_box.visible = Game.round_event >= 0 and not Game.wheel_events.is_empty()
	if _wheel_box.visible:
		_event_name.text = "…"
		_event_text.text = ""
		_wheel.spin_to(Game.round_event, maxf(Game.time_left - 1.5, 1.0))


# --- Marcher, s'asseoir ----------------------------------------------------------

## Passe le joueur local debout (corps actif, a cote de son poste) ou assis a son poste.
func _set_walking(walking: bool) -> void:
	_walking = walking
	var researching := Game.phase == Game.Phase.RESEARCH and not Game.is_spectating()
	# Assis en recherche, le bureau couvre tout l'ecran : inutile de dessiner la salle.
	_desktop.visible = researching and not walking
	_seat_hud.visible = researching and not walking
	_room.visible = walking or not researching
	get_viewport().disable_3d = _desktop.visible  # sinon ciel, SSAO et MSAA tournent derriere
	_walk_hud.visible = walking
	if not walking:
		_light_prop(null)
		_light_seat(false)
		_light_router(null)
		_unplug()
		_room.server_room.show_beacon(false)
		_router_arrow.hide()
		_drop(Vector3.ZERO)
		_link_dialog.hide()
		_walker.set_active(false)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	var station := _station(Net.player_slot(Net.local_id()))
	var station_basis := station.global_basis if station != null else Basis()
	var feet := (station.global_position if station != null else Vector3.ZERO) + station_basis.z * stand_offset
	_pitch = -0.15
	_walker.set_active(true, feet, station_basis.get_euler().y)
	# Debout tout de suite, pour que la camera parte de ses yeux et non du siege.
	var own := _avatar_of(Net.local_id())
	if own != null:
		_place(own, _walker.global_position, _walker.yaw, _pitch, 0.0)
	_place_camera(_walking_camera())


## Se lever (pastille "Stand up" ou fleches) : l'ecran de son laptop garde une image de son bureau.
func _stand_up() -> void:
	if _walking or Game.phase != Game.Phase.RESEARCH:
		return
	# Sans rendu (bots headless), frame_post_draw ne vient jamais (et il n'y a rien a capturer).
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw  # image du bureau tel qu'il est a l'ecran
	if _walking:
		return  # deja leve entre-temps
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
	var avatar := _avatar_of(Net.local_id())
	if avatar != null:
		_send_home(avatar)
	_place_camera(_seat_camera_transform())
	_refresh_avatars()


func _grab_mode() -> Input.MouseMode:
	if Args.has("bot") or Args.has("no-grab"):
		return Input.MOUSE_MODE_VISIBLE
	return Input.MOUSE_MODE_CAPTURED


## Le regard a la souris passe avant tout le reste (_input et non _unhandled_input). Assis au
## PC, les touches qui font se lever aussi : un bouton ou un champ valide qui a le clavier
## prendrait sinon les fleches pour deplacer le focus (voir _is_leave_key pour la saisie).
func _input(event: InputEvent) -> void:
	if not _walking and _is_leave_key(event):
		get_viewport().set_input_as_handled()
		_stand_up()
		return
	var motion := event as InputEventMouseMotion
	if motion == null or not _walking:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var turn := motion.relative * mouse_sensitivity * Profile.mouse_sensitivity
	_pitch = clampf(_pitch - turn.y, -deg_to_rad(pitch_limit), deg_to_rad(pitch_limit))
	_walker.yaw = wrapf(_walker.yaw - turn.x, -PI, PI)
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not _walking:
		return
	if _link_dialog.visible:
		if event.is_action_pressed(&"toggle_mouse"):
			_close_link_dialog()
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	# Sans capture de souris (--no-grab, bots), les clics servent directement.
	var in_control := captured or _grab_mode() != Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed(&"toggle_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if captured else _grab_mode()
	elif event is InputEventMouseButton and event.pressed and not in_control and event.button_index < MOUSE_BUTTON_WHEEL_UP:
		# Clic dans la salle (pas sur une fenetre, qui l'aurait garde) : on reprend la souris. Pas la molette :
		# en bout de liste (parametres) elle remonte jusqu'ici et refermait le menu.
		Input.mouse_mode = _grab_mode()
	elif event.is_action_pressed(&"talk_sit") and _can_sit():
		_sit_down()
	elif event.is_action_pressed(&"grab"):
		# Clic gauche : lacher ce qu'on tient (le geste qui l'a pris le repose, comme l'ancienne
		# touche E ; sans lui, rien ne permettrait de poser un objet sans le lancer). Mains
		# vides, dans l'ordre des pastilles (_update_pills) : appuyer sur le bouton du routeur
		# vise, prendre l'objet vise, ou se rasseoir en visant son fauteuil ou son laptop.
		get_viewport().set_input_as_handled()
		if _held != null:
			_drop(_walker.velocity)
			return
		var aimed := _aimed_prop()
		var router := _aimed_router()
		if router != null:
			_use_router(router)
		elif aimed != null and aimed.pickable:
			_grab(aimed)
		elif _aims_own_seat():
			_sit_down()
	elif event.is_action_pressed(&"throw") and _held != null:
		# Clic droit : lancer ce qu'on tient, la ou on regarde.
		get_viewport().set_input_as_handled()
		_drop(_walker.velocity - _camera.global_basis.z * throw_speed)
		Sfx.play("throw_whoosh", -6.0)
	elif event.is_action_pressed(&"throw") and _aims_usable_speaker():
		# Clic droit mains vides sur l'enceinte : la regler (clic gauche la prend, comme le reste).
		get_viewport().set_input_as_handled()
		_open_link_dialog()


## Assis au PC en recherche : une fleche fait se lever (les lettres ZQSD/WASD non, retour de
## Germain : on tape au clavier). Un champ de texte en cours de saisie garde ses fleches ;
## un champ qui a le clavier sans saisie (recherche validee) les laisse passer.
func _is_leave_key(event: InputEvent) -> bool:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return false
	if Game.phase != Game.Phase.RESEARCH or not _desktop.visible:
		return false
	var physical := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if not physical in ARROW_KEYS:
		return false
	var focus := get_viewport().gui_get_focus_owner()
	if (focus is LineEdit or focus is TextEdit) and (not focus.has_method(&"is_editing") or bool(focus.call(&"is_editing"))):
		return false
	# Une fenetre par-dessus le bureau (menu Echap, parametres) a la souris : ses touches a elle.
	var hovered := get_viewport().gui_get_hovered_control()
	return hovered == null or hovered == _desktop or _desktop.is_ancestor_of(hovered)


func _process(delta: float) -> void:
	_camera.fov = Profile.field_of_view - 10.0  # le CDI garde ses 10 deg de moins que la scene (60 contre 70)
	_update_own_head()
	_pc_call.visible = _walking and Game.is_larper and Game.larper_unlocked and Game.larper_pc_end < 0.0
	if _bar.visible and _band_clock != null:
		var seconds := ceili(Game.time_left)
		_band_clock.text = "%d:%02d" % [seconds / 60, seconds % 60]
		OfficeBand.warn(_band_clock, seconds <= 10)
	_update_timer_pill()
	var usb := usb_pill_hack(_walking)
	_usb_pill.visible = usb != null
	if usb != null:
		_usb_name.text = usb.display_name  # traduit par le label
	if not _walking:
		return
	# Un champ de texte a le clavier (lobby, reglages) : les lettres ne font pas marcher.
	var typing := get_viewport().gui_get_focus_owner() is LineEdit or _link_dialog.visible
	var mouse_free := Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	if mouse_free and not typing and _walker.wants_to_move() and DisplayServer.window_is_focused():
		Input.mouse_mode = _grab_mode()
	_walker.controls_enabled = not typing and (not mouse_free or _grab_mode() != Input.MOUSE_MODE_CAPTURED)
	# Son avatar suit son corps, et la camera suit sa tete.
	var own := _avatar_of(Net.local_id())
	if own != null:
		_place(own, _walker.global_position, _walker.yaw, _pitch, _walker.get_walk_amount())
	if _camera_tween == null or not _camera_tween.is_running():
		_camera.global_transform = _walking_camera()
	_carry()
	_update_usb()
	_update_pills()
	_update_router_arrow()
	_play_steps(delta)
	_update_remote_avatars(delta)
	_move_timer -= delta
	if _move_timer <= 0.0:
		_move_timer = MOVE_SEND_INTERVAL
		_send_move()


## Le temps restant ne quitte jamais l'ecran pendant la recherche : debout, spectateur, ou quand un
## effet (Wi-Fi perdu, hack) peut couvrir la barre des taches. Meme texte que son horloge.
func _update_timer_pill() -> void:
	_timer_pill.visible = Game.phase == Game.Phase.RESEARCH \
			and (not _desktop.visible or _desktop.hack_layer.get_child_count() > 0)
	var clock := _desktop.get_node("%Clock") as Label
	_timer_text.text = clock.text
	Office.tint(_timer_text, clock.get_theme_color("font_color"))


## Hack a montrer sur la pastille de la cle USB (null : pas de pastille). Seul le larpeur debout en
## recherche la voit : assis, la console de hack dit deja ce que porte sa cle.
static func usb_pill_hack(walking: bool) -> HackDef:
	if not walking or not Game.is_larper or Game.phase != Game.Phase.RESEARCH:
		return null
	return Game.catalog.find(Game.usb_hack)


## Pastille de la cle USB, faite comme TimerPill mais en bas a gauche.
func _build_usb_pill() -> void:
	_usb_pill = PanelContainer.new()
	_usb_pill.theme = _walk_hud.theme
	_usb_pill.theme_type_variation = &"HudPill"
	_usb_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_usb_pill.visible = false
	var row := Office.hbox(10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_usb_pill.add_child(row)
	var icon := TextureRect.new()
	icon.texture = USB_ICON
	icon.self_modulate = Color(0.106, 0.118, 0.141)
	icon.custom_minimum_size = Vector2(34, 34)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var lines := Office.vbox(0)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(lines)
	var kicker := Label.new()
	kicker.text = "USB stick"
	kicker.theme_type_variation = &"HudSmall"
	kicker.add_theme_font_size_override("font_size", 15)
	lines.add_child(kicker)
	_usb_name = Label.new()
	_usb_name.theme_type_variation = &"HudLabel"
	_usb_name.add_theme_font_size_override("font_size", 22)
	lines.add_child(_usb_name)
	_usb_pill.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 24)
	_usb_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_walk_hud.add_sibling(_usb_pill)


## Pastilles d'aide et contours, d'apres ce que le joueur peut faire la ou il vise. Clic
## gauche : prendre, lacher, appuyer (routeur) ou se rasseoir ; clic droit : lancer, ou regler l'enceinte mains
## vides ; C : se rasseoir pres de son poste.
func _update_pills() -> void:
	_sit_pill.visible = _can_sit()
	var aimed := _aimed_prop() if _held == null else null
	var grabbable := aimed if aimed != null and aimed.pickable else null
	var speaker := aimed != null and aimed == _room.speaker and _speaker_usable()
	var router := _aimed_router() if _held == null else null
	var on_seat := grabbable == null and router == null and _aims_own_seat()
	_light_prop(grabbable)
	_light_router(router)
	_light_seat(on_seat)
	_grab_pill.visible = _held != null or grabbable != null or router != null or on_seat
	_throw_pill.visible = _held != null or speaker
	_throw_icon.texture = MUSIC_ICON if speaker else THROW_ICON
	_throw_text.text = tr("Music") if speaker else tr("Throw")
	if _held != null:
		_grab_icon.texture = GRAB_ICON
		_grab_text.text = tr("Drop")
	elif grabbable != null:
		_grab_icon.texture = GRAB_ICON
		_grab_text.text = tr("Grab")
	elif router != null and _can_fire(router):
		_grab_icon.texture = HACK_ICON
		_grab_text.text = tr("Hack!")
	elif router != null and router.is_revealed() and _can_plug(router):
		_grab_icon.texture = PLUG_ICON
		_grab_text.text = tr("Plug in USB")
	elif router != null:
		_grab_icon.texture = ROUTER_ICON
		_grab_text.text = tr("Press")
	else:
		_grab_icon.texture = SIT_ICON
		_grab_text.text = tr("Sit")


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
	for slot in Net.MAX_PLAYERS:
		var avatar := _station_avatar(slot)
		if avatar == null:
			continue
		var id: int = by_slot.get(slot, 0)
		avatar.player_id = id
		# Le joueur local garde son avatar ; sa tete se cache quand la camera y entre (_update_own_head).
		avatar.visible = id != 0
		if id == 0:
			continue
		avatar.player_color = Net.player_color(id)
		avatar.display_name = Net.player_name(id)
		avatar.set_hat(StringName(Net.player_hat(id)))
		avatar.emoji = Net.player_emoji(id)
		avatar.set_typing(Game.phase == Game.Phase.RESEARCH and not bool(_roaming.get(avatar, false)))
		avatar.set_body_visible(id != Net.local_id() or not _camera_in_head(avatar))
		# Au lobby, la camera cadre son propre avatar : son nom flotterait sous le logo.
		avatar.name_shown = not (id == Net.local_id() and Game.phase == Game.Phase.LOBBY)
	_frame_lobby()


## Sa propre tete (boule emoji, chapeau, nom) reste visible tant que la camera n'y est pas
## entree : pendant le travelling de la salle d'attente vers son poste, on la voit arriver
## (retour client : elle disparaissait des le debut du mouvement). Chaque image, car la camera
## glisse (tween) et la tete bouge avec l'animation.
func _update_own_head() -> void:
	var own := _avatar_of(Net.local_id())
	if own != null:
		own.set_body_visible(not _camera_in_head(own))


## Vrai si la camera est dans la tete de `avatar`, ou assez pres pour que son plan de coupe
## avant y entre deja.
func _camera_in_head(avatar: Avatar) -> bool:
	return avatar.head_contains(_camera.global_position, _camera.near)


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
		_remote_steps[id] = float(_remote_steps.get(id, 0.0)) + speed * delta
		if _remote_steps[id] >= step_length:
			_remote_steps[id] = 0.0
			Sfx.play_at("footstep_%d" % randi_range(1, 4), feet, step_volume_db + 6.0, randf_range(0.95, 1.05))


# --- Camera --------------------------------------------------------------------

func _overview_transform() -> Transform3D:
	var overview := _room.get_node_or_null("OverviewCamera") as Node3D
	return overview.global_transform if overview != null else _camera.global_transform


## Salle d'attente : l'avatar du joueur local debout dans l'allee derriere son poste, tourne
## vers la camera, cadre a gauche de l'ecran. Sans poste connu (pas encore de liste des
## joueurs), la vue fixe de la salle (LobbyCamera).
func _frame_lobby() -> void:
	if Game.phase != Game.Phase.LOBBY or _walking:
		return
	var own := _avatar_of(Net.local_id())
	var station := _station(Net.player_slot(Net.local_id()))
	if own == null or station == null:
		_place_camera(_lobby_transform())
		return
	var aisle := station.global_basis.z  # du laptop vers le fauteuil, puis l'allee
	aisle.y = 0.0
	aisle = aisle.normalized()
	var feet := station.global_position + aisle * stand_offset
	# Un avatar regarde vers son -Z : le demi-tour depuis le poste le met face a l'allee.
	_place(own, feet, station.global_rotation.y + PI + lobby_avatar_turn, 0.0, 0.0)
	var eye := feet + aisle * lobby_camera_distance + Vector3.UP * lobby_camera_height
	var screen_right := (-aisle).cross(Vector3.UP)
	var target := feet + Vector3.UP * lobby_look_height + screen_right * lobby_frame_shift
	_place_camera(Transform3D(Basis(), eye).looking_at(target, Vector3.UP))


## Vue fixe de la salle d'attente, la fenetre du lobby a droite (noeud LobbyCamera).
func _lobby_transform() -> Transform3D:
	var lobby := _room.get_node_or_null("LobbyCamera") as Node3D
	return lobby.global_transform if lobby != null else _overview_transform()


## Vue assise : l'orientation du CameraPoint du poste (cadrage du laptop), depuis les yeux
## de son avatar assis.
func _seat_camera_transform() -> Transform3D:
	var point := _room.get_node_or_null("Stations/Station%d/CameraPoint" % Net.player_slot(Net.local_id())) as Node3D
	if point == null:
		return _overview_transform()
	return Transform3D(point.global_basis, _eye_position(point.global_position))


## Camera aux yeux de son avatar (qui suit le corps qui marche), tournee selon le regard. Les
## yeux de l'avatar ne gardent qu'une petite part du balancement de la tete (Avatar.get_eye_position).
func _walking_camera() -> Transform3D:
	var eyes := _walker.clear_eyes(_eye_position(_walker.get_eye_position()))
	return Transform3D(Basis(Vector3.UP, _walker.yaw) * Basis(Vector3.RIGHT, _pitch), eyes)


## Yeux de l'avatar du joueur local : la camera suit sa tete animee. `fallback` sans avatar.
func _eye_position(fallback: Vector3) -> Vector3:
	var own := _avatar_of(Net.local_id())
	return own.get_eye_position() if own != null else fallback


func _place_camera(target: Transform3D) -> void:
	if _camera_tween != null:
		_camera_tween.kill()
	_camera.global_transform = target


func _move_camera(target: Transform3D) -> void:
	if _camera_tween != null:
		_camera_tween.kill()
	_camera_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_camera_tween.tween_property(_camera, "global_transform", target, camera_move_time)


# --- Objets a prendre et a lancer -------------------------------------------------

## Objet mobile vise au centre de l'ecran, a portee de main (null si rien, ou un mur devant).
func _aimed_prop() -> MovableProp:
	return _aimed_body() as MovableProp


## Routeur de la salle des serveurs vise, a portee de main.
func _aimed_router() -> WifiRouter:
	var body := _aimed_body()
	return body.get_parent() as WifiRouter if body != null else null


func _aimed_body() -> Node:
	var from := _camera.global_position
	var skip: Array[RID] = [_walker.get_rid()]
	if _held != null:
		skip.append(_held.get_rid())
	var query := PhysicsRayQueryParameters3D.create(from, from - _camera.global_basis.z * pick_reach,
			1 | MovableProp.LAYER, skip)
	return get_world_3d().direct_space_state.intersect_ray(query).get("collider") as Node


## Allume le contour de l'objet vise (null : aucun), eteint celui d'avant.
func _light_prop(prop: MovableProp) -> void:
	if prop == _lit_prop:
		return
	if is_instance_valid(_lit_prop):
		GrabOutline.set_aimed(_lit_prop, false)
	_lit_prop = prop
	if prop != null:
		GrabOutline.set_aimed(prop, true)


func _light_router(router: WifiRouter) -> void:
	if router == _lit_router:
		return
	if _lit_router != null:
		_lit_router.set_aimed(false)
	_lit_router = router
	if router != null:
		router.set_aimed(true)


## Contour de son fauteuil et de son laptop, seulement quand on les vise (set_aimed sans
## apply) : les autres postes n'en ont jamais, et le sien ne brille pas en permanence.
func _light_seat(lit: bool) -> void:
	if lit == _seat_lit:
		return
	_seat_lit = lit
	for mesh in _seat_parts():
		GrabOutline.set_aimed(mesh, lit)
	# L'ecran du laptop aussi : le contour se dessine hors de tout ce qu'on voit de l'objet
	# vise, et l'ecran, devant le couvercle, se serait sinon rempli de jaune.
	var screen := _station_screen(Net.player_slot(Net.local_id()))
	if screen != null:
		GrabOutline.set_aimed(screen, lit)


## Maillages de son poste sur lesquels un clic fait s'asseoir (SEAT_PARTS).
func _seat_parts() -> Array[MeshInstance3D]:
	var slot := Net.player_slot(Net.local_id())
	if slot != _seat_meshes_slot:
		_seat_meshes_slot = slot
		_seat_meshes.clear()
		var model := _room.get_node_or_null("Stations/Station%d/Model" % slot)
		if model != null:
			for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
				if mesh.name in SEAT_PARTS:
					_seat_meshes.append(mesh)
	return _seat_meshes


## Vrai si le joueur, debout et les mains vides, vise son fauteuil ou son laptop a portee de
## main. Un objet mobile devant (on le prendrait) ou un mur cache le poste.
func _aims_own_seat() -> bool:
	if not _walking or _held != null or Game.phase != Game.Phase.RESEARCH:
		return false
	var from := _camera.global_position
	var to := from - _camera.global_basis.z * pick_reach
	var nearest := INF
	var target := Vector3.ZERO
	for mesh in _seat_parts():
		# Segment ramene dans le repere du maillage : sa boite y est alignee sur les axes.
		var local := mesh.global_transform.affine_inverse()
		var hit: Variant = mesh.get_aabb().intersects_segment(local * from, local * to)
		if hit != null and from.distance_to(mesh.global_transform * (hit as Vector3)) < nearest:
			target = mesh.global_transform * (hit as Vector3)
			nearest = from.distance_to(target)
	if nearest == INF:
		return false
	var query := PhysicsRayQueryParameters3D.create(from, to, 1 | MovableProp.LAYER, [_walker.get_rid()])
	var blocker := get_world_3d().direct_space_state.intersect_ray(query)
	if blocker.is_empty() or from.distance_to(blocker["position"] as Vector3) >= nearest - 0.05:
		return true
	# La boite de collision des bureaux englobe le laptop et une partie du fauteuil : elle ne
	# les cache pas. Un mur, un autre meuble ou un objet mobile devant, si.
	return not blocker["collider"] is MovableProp and _shape_encloses(blocker, target)


## Vrai si la boite de collision touchee par le rayon `hit` contient le point `point`.
static func _shape_encloses(hit: Dictionary, point: Vector3) -> bool:
	var body := hit["collider"] as CollisionObject3D
	if body == null:
		return false
	var shape := body.shape_owner_get_owner(body.shape_find_owner(int(hit["shape"]))) as CollisionShape3D
	if shape == null or not shape.shape is BoxShape3D:
		return false
	var size := (shape.shape as BoxShape3D).size
	var local := shape.global_transform.affine_inverse() * point
	return AABB(-size / 2.0, size).grow(0.05).has_point(local)


# --- Salle des serveurs (perte du Wi-Fi, scenes/hacks/wifi_drop) ------------------------

## Debout sans Wi-Fi : une balise marque l'entree de la salle des serveurs (ServerRoom.beacon), et
## une fleche au bord de l'ecran sa direction quand elle est hors champ. Une fois dedans, plus
## rien : a lui de trouver sa couleur.
func _update_router_arrow() -> void:
	var server_room := _room.server_room
	var guided := _walking and ServerRoom.is_needed() and not server_room.is_inside(_walker.global_position)
	server_room.show_beacon(guided)
	if not guided:
		_router_arrow.hide()
		return
	_router_arrow.modulate = Net.player_color(Net.local_id())
	var target := server_room.beacon.global_position
	var screen := get_viewport().get_visible_rect().size
	var center := screen / 2.0
	var behind := _camera.is_position_behind(target)
	if not behind and Rect2(Vector2.ZERO, screen).grow(-router_arrow_margin).has_point(_camera.unproject_position(target)):
		_router_arrow.hide()
		return
	# Direction dans le repere de la camera. Derriere soi : seulement a gauche ou a droite, le
	# cote dont on se retourne le plus vite.
	var local := _camera.global_transform.affine_inverse() * target
	var direction := Vector2(local.x, -local.y)
	if behind:
		direction = Vector2(1.0 if local.x >= 0.0 else -1.0, 0.0)
	direction = direction.normalized() if direction.length() > 0.001 else Vector2.RIGHT
	var half := center - Vector2.ONE * router_arrow_margin
	var reach := minf(half.x / maxf(absf(direction.x), 0.001), half.y / maxf(absf(direction.y), 0.001))
	_router_arrow.position = center + direction * reach - _router_arrow.size / 2.0
	_router_arrow_icon.rotation = direction.angle()
	_router_arrow.show()


## (bots, captures) Va directement dans la salle des serveurs et appuie sur un routeur au code de
## `owner_id` (0 : le sien). Le larpeur qui porte un hack se place devant : l'hote verifie qu'il
## est a portee avant d'accepter son Game.request_hack.
## Renvoie le rang du routeur dans Game.wifi_routers, -1 si aucun ne montre ce joueur.
func go_to_router(owner_id: int = 0) -> int:
	if not _walking:
		_set_walking(true)
	var wanted := owner_id if owner_id != 0 else Net.local_id()
	var spot := _room.server_room.spot
	_pitch = 0.0
	_walker.set_active(true, spot.global_position, spot.global_rotation.y)
	for router in _room.server_room.routers:
		if router.get_owner_id() != wanted:
			continue
		if _can_plug(router):
			var front := router.global_position - router.global_basis.z.normalized() * 0.8
			_walker.set_active(true, Vector3(front.x, spot.global_position.y, front.z), spot.global_rotation.y)
		router.press()
		return router.index
	return -1


# --- Cle USB du larpeur ------------------------------------------------------------

## Le larpeur porte un hack (copie a son bureau) et `router` montre le code d'un autre joueur.
func _can_plug(router: WifiRouter) -> bool:
	return Game.is_larper and Game.usb_hack != &"" and router.get_owner_id() not in [0, Net.local_id()]


## La cle est branchee sur `router` et son hack peut partir sur le joueur du routeur (un hack
## HackDef.requires_standing attend qu'il soit debout, comme l'hote).
func _can_fire(router: WifiRouter) -> bool:
	if router != _usb_router or not _can_plug(router):
		return false
	var hack := Game.catalog.find(Game.usb_hack)
	var seated := bool((_remote.get(router.get_owner_id(), {}) as Dictionary).get("seated", true))
	return hack != null and not (hack.requires_standing and seated)


## Clic sur un routeur : son bouton, puis son code et son nom s'affichent. Le larpeur qui porte un
## hack peut alors y brancher sa cle d'un second clic (l'ecran du joueur du routeur s'ouvre en haut
## a droite), et lancer le hack d'un troisieme.
func _use_router(router: WifiRouter) -> void:
	if _can_fire(router):
		Game.request_hack(router.get_owner_id(), router.index)
		Sfx.play("hack_send")
	elif router.is_revealed() and _can_plug(router):
		_usb_router = router
		_show_pip(router.get_owner_id())
		Sfx.play_at("ui_click", router.global_position)
	else:
		router.press()


## Cle branchee : elle se debranche quand le larpeur s'eloigne, et l'ecran suit le joueur du
## routeur, qui change au melange. Apres le hack (cle vide), l'ecran reste : on le regarde agir.
func _update_usb() -> void:
	if _usb_router == null:
		return
	var gap := _usb_router.global_position - _walker.global_position
	var owner_id := _usb_router.get_owner_id()
	if Vector2(gap.x, gap.z).length() > Game.USB_REACH or owner_id in [0, Net.local_id()]:
		_unplug()
		return
	if owner_id != _pip.player_id:
		_show_pip(owner_id)
	_pip.set_standing(not bool((_remote.get(owner_id, {}) as Dictionary).get("seated", true)))


func _show_pip(player_id: int) -> void:
	if _pip == null:
		_pip = PIP_SCENE.instantiate() as HackTargetTile
		_pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pip.custom_minimum_size = Vector2(560.0, 360.0)
		_walk_hud.add_sibling(_pip)
		_pip.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 24)
	_pip.set_player(player_id)
	if _pip.ensure_mirror() and _pip_mirror(player_id) != null:
		if Game.screen_layouts.has(player_id):
			_pip.mirror.apply_layout(Game.screen_layouts[player_id])
		if Game.screen_pages.has(player_id):
			_pip.mirror.apply_page(Game.screen_pages[player_id])
	Game.watch_screen(player_id)  # ses fenetres arrivent plus souvent, et le hack en images


func _unplug() -> void:
	if _usb_router == null:
		return
	_usb_router = null
	_pip.hide()
	Game.watch_screen(0)


## L'ecran reconstruit de `player_id` dans la petite fenetre, s'il y est (un bot n'envoie rien :
## son ecran est invente sur place, BotScreenSim).
func _pip_mirror(player_id: int) -> ScreenMirror:
	if _pip == null or not _pip.visible or _pip.player_id != player_id or _pip.is_bot():
		return null
	return _pip.mirror


## (bots) Retourne s'asseoir.
func go_back_to_seat() -> void:
	if _walking:
		_sit_down()


func _grab(prop: MovableProp) -> void:
	if prop == null or not prop.pickable:
		return
	_held = prop
	_held_basis = Basis(Vector3.UP, _walker.yaw).inverse() * prop.global_basis.orthonormalized()
	prop.add_collision_exception_with(_walker)
	_carry()
	Sfx.play("ui_click", -8.0)


## L'objet tenu suit le regard, a bout de bras (plus loin s'il est gros), en hauteur comme
## de cote : il monte quand on leve la tete et descend quand on la baisse.
func _carry() -> void:
	if _held == null:
		return
	if not is_instance_valid(_held):
		_held = null
		return
	var reach := hold_distance + _held_radius(_held)
	_held.hold_in_view(_camera.global_position, _walker.yaw, _pitch, reach, hold_drop,
			Basis(Vector3.UP, _walker.yaw) * _held_basis, _walker.global_position.y, hold_body_radius)


## Lache l'objet tenu a la vitesse `velocity` (un lancer s'il va vite).
func _drop(velocity: Vector3) -> void:
	if _held == null:
		return
	if is_instance_valid(_held):
		_held.release(velocity)
		var prop := _held
		# Le temps qu'il s'eloigne avant que le corps du joueur ne bute dessus.
		get_tree().create_timer(0.4).timeout.connect(func() -> void:
			if is_instance_valid(prop) and is_instance_valid(_walker):
				prop.remove_collision_exception_with(_walker))
	_held = null


# --- Enceinte : un MP3 joue chez tout le monde (salon prive) ----------------------

func _build_link_dialog() -> void:
	_link_dialog.theme = OS_THEME
	_link_dialog.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_link_dialog.custom_minimum_size = Vector2(620, 0)
	_link_dialog.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_link_dialog.grow_vertical = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_link_dialog.add_child(box)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(row)
	_link_stop.text = "Stop"
	_link_stop.pressed.connect(_stop_speaker)
	row.add_child(_link_stop)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.pressed.connect(_close_link_dialog)
	row.add_child(cancel)
	_mp3_button.text = tr("Choose an MP3 (%d MB max)") % roundi(Game.MAX_MP3_BYTES / 1_000_000.0)
	_mp3_button.theme_type_variation = &"PrimaryButton"
	_mp3_button.pressed.connect(_mp3_picker.popup_centered)
	row.add_child(_mp3_button)
	_mp3_picker.use_native_dialog = true
	_mp3_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_mp3_picker.access = FileDialog.ACCESS_FILESYSTEM
	_mp3_picker.filters = PackedStringArray(["*.mp3 ; MP3"])
	_mp3_picker.file_selected.connect(_play_mp3_file)
	_link_dialog.add_child(_mp3_picker)
	_link_dialog.hide()
	$UI.add_child(_link_dialog)


func _open_link_dialog() -> void:
	_link_stop.visible = _room.is_music_on()
	_link_dialog.show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.play("ui_click")


func _close_link_dialog() -> void:
	_link_dialog.hide()
	Input.mouse_mode = _grab_mode()


## L'enceinte sert seulement dans un salon prive (entre amis) : pas de son d'inconnus.
func _speaker_usable() -> bool:
	return _room.speaker != null and not Game.is_lobby_public()


func _aims_usable_speaker() -> bool:
	return _held == null and _speaker_usable() and _aimed_prop() == _room.speaker


## Fichier choisi (salon prive) : il joue ici tout de suite, chez les autres une fois recu.
func _play_mp3_file(path: String) -> void:
	var data := FileAccess.get_file_as_bytes(path)
	var stream := Game.mp3_stream(data)
	if stream == null:
		Sfx.play("ui_error")  # pas un MP3, ou trop gros
		return
	_room.set_music_mp3(stream)
	Game.send_speaker_mp3(data)
	Sfx.play("ui_click")
	_close_link_dialog()


## Coupe l'enceinte, ici et chez les autres.
func _stop_speaker() -> void:
	_room.stop_music()
	Game.send_speaker_stop()
	Sfx.play("ui_click")
	_close_link_dialog()


## Demi-taille de l'objet (sa boite de collision).
static func _held_radius(prop: MovableProp) -> float:
	for child in prop.get_children():
		var shape := child as CollisionShape3D
		if shape != null and shape.shape is BoxShape3D:
			return (shape.shape as BoxShape3D).size.length() / 2.0
	return 0.2


func _avatar_of(id: int) -> Avatar:
	return _station_avatar(Net.player_slot(id)) if Net.players.has(id) else null
