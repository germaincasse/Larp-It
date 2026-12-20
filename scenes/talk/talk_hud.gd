class_name TalkHud
extends Control
## Affichage tete haute pendant un expose.
##   - l'orateur a son sujet, son chrono, ses feutres et le rappel de ses touches ;
##   - le public voit la scene habillee comme un direct (StreamOverlay), avec les objets
##     qu'il peut lancer ;
##   - tout le monde peut sortir son telephone (Phone) pour relire ses notes ;
##   - chaque rappel de touche est une pastille touche + icone + un mot (Prompts pour les
##     actions du moment : buzzer, prendre le logo...) ;
##   - une tomate en pleine tete barbouille l'ecran (FaceSplat).

## Icones des boutons de la souris dans les rappels de touches (show_binding).
const MOUSE_LEFT_ICON := preload("res://assets/icons/lucide/mouse-left.svg")
const MOUSE_RIGHT_ICON := preload("res://assets/icons/lucide/mouse-right.svg")
const MOUSE_ICON := preload("res://assets/icons/lucide/mouse.svg")
const HAND_ICON := preload("res://assets/icons/lucide/hand.svg")
const SLIDES_ICON := preload("res://assets/icons/lucide/presentation.svg")

## Taille de la pastille du feutre choisi, et des autres, en pixels.
@export var marker_size_selected: float = 38.0
@export var marker_size_idle: float = 24.0
## Duree de l'effacement de la tache sur l'ecran, en secondes.
@export var splat_fade_time: float = 0.9
## Opacite de la tache : elle gene, mais on doit encore deviner la salle derriere.
@export_range(0.1, 1.0) var splat_opacity: float = 0.82
## La tache tombe au hasard autour du centre de l'ecran, dans ce rayon en pixels.
@export var splat_spread: float = 260.0
## Opacite de la pastille Draw de la barre quand l'orateur ne vise pas l'ecran geant.
@export_range(0.0, 1.0) var idle_tool_alpha: float = 0.5

@onready var _speaker_hud: Control = %SpeakerHud
@onready var _overlay: StreamOverlay = %StreamOverlay
@onready var _markers: HBoxContainer = %Markers
@onready var _face_splat: TextureRect = %FaceSplat
## Actions du moment, au-dessus de la barre des touches (touche, icone, un mot) : buzzer a
## son pupitre, prendre le logo, le lacher ou le lancer.
@onready var _buzz_pill: Control = %BuzzPill
@onready var _grab_pill: Control = %GrabPill
@onready var _drop_pill: Control = %DropPill
@onready var _logo_throw_pill: Control = %LogoThrowPill
## Public : lever la main (Game.ask_question), avec le temps de question qui lui reste.
@onready var _question_pill: Control = %QuestionPill
@onready var _question_action: Label = %QuestionPill.get_node("HBox/Action")
## Crayon a cote du viseur : l'orateur vise l'ecran geant, il peut dessiner.
@onready var _draw_cursor: Control = %DrawCursor
@onready var _draw_tool: Control = $SpeakerHud/Tools/Draw
## Crayons teintes de la couleur du feutre choisi (set_marker_color).
@onready var _pencils: Array[CanvasItem] = [%DrawCursor.get_node("Icon"), _draw_tool.get_node("HBox/Pencil")]

var _last_beep_second := -1
var _splat_tween: Tween
var _can_buzz := false
var _logo_aimed := false
var _logo_held := false
## En haut de l'ecran, pour tous : pastille de verre (HudPill, comme les rappels de touches)
## avec la main qui s'agite, le visage de qui pose une question, et son temps restant.
@onready var _question_banner: Control = %QuestionBanner
@onready var _question_hand: Control = %QuestionBanner.get_node("Pill/HBox/Hand")
@onready var _question_face: TextureRect = %QuestionBanner.get_node("Pill/HBox/Face")
@onready var _question_text: Label = %QuestionBanner.get_node("Pill/HBox/Text")
@onready var _question_clock: Label = %QuestionBanner.get_node("Pill/HBox/Clock")
## Joueur montre dans le bandeau (0 : bandeau cache) et main qui s'agite. Le bandeau saute
## tout seul en apparaissant (UiMotion, panneau de verre HudPill).
var _banner_asker := 0
var _wave_tween: Tween
## Orateur avec des diapositives (application Pointless) : touches precedente et suivante, "Slide 2/5".
var _slides_pill: Control


func _ready() -> void:
	_build_slides_pill()
	Game.phase_changed.connect(func(_phase: Game.Phase) -> void: _refresh())
	var discs := _markers.get_children()
	for i in mini(discs.size(), Whiteboard.MARKER_COLORS.size()):
		(discs[i] as ColorRect).color = Whiteboard.MARKER_COLORS[i]
	_refresh_keys()
	# Touches reattribuees dans les parametres (menu Echap) : les rappels suivent.
	Profile.bindings_changed.connect(_refresh_keys)
	_refresh()


func _refresh_keys() -> void:
	# Clic gauche par defaut (grab) : prendre, lacher, buzzer ; clic droit (throw) : lancer.
	for pill: Control in [_buzz_pill, _grab_pill, _drop_pill]:
		show_binding(&"grab", pill.get_node("HBox/Key"), pill.get_node("HBox/Mouse"))
	show_binding(&"throw", _logo_throw_pill.get_node("HBox/Key"), _logo_throw_pill.get_node("HBox/Mouse"))
	show_binding(&"talk_question", _question_pill.get_node("HBox/Key"), _question_pill.get_node("HBox/Mouse"))
	# Pas de rappel pour marcher, sauter ou liberer la souris : commandes classiques, la
	# barre ne garde que ce qui est propre a la conference (retour du 2026-12-01).
	($SpeakerHud/Tools/Clear/HBox/Key/Label as Label).text = key_label(&"talk_clear")
	show_binding(&"talk_draw", $SpeakerHud/Tools/Draw/HBox/Key, $SpeakerHud/Tools/Draw/HBox/Mouse)
	($SpeakerHud/Tools/MarkersChip/HBox/Key/Label as Label).text = "← →" if Gamepad.active else "1-8"
	var slide_keys := _slides_pill.get_node(^"HBox")
	(slide_keys.get_child(0).get_child(0) as Label).text = key_label(&"talk_prev_slide")
	(slide_keys.get_child(1).get_child(0) as Label).text = key_label(&"talk_next_slide")
	# Finir l'expose : a cote du chrono, en haut. Le telephone porte son propre rappel (Phone).
	($SpeakerHud/Top/End/HBox/Key/Label as Label).text = key_label(&"talk_end")
	_update_hint()


## Lettres des touches de deplacement sur le clavier du joueur : "WASD" en QWERTY,
## "ZQSD" en AZERTY (les actions sont liees a la position des touches, pas a leur lettre).
## Une touche reattribuee qui ne tient pas en une lettre (Up, Space) est separee par "/".
static func move_keys_label() -> String:
	var names: PackedStringArray = []
	var short := true
	for action: StringName in [&"move_forward", &"move_left", &"move_back", &"move_right"]:
		var text := key_label(action)
		names.append(text)
		short = short and text.length() == 1
	return "".join(names) if short else "/".join(names)


## Nom d'une touche physique sur le clavier du joueur ("Z" pour KEY_W en AZERTY).
static func key_name(physical: Key) -> String:
	if physical == KEY_NONE:
		return ""
	# Sans ecran (bots lances sans fenetre), pas de clavier a interroger.
	var label := physical
	if DisplayServer.get_name() != "headless":
		label = DisplayServer.keyboard_get_label_from_physical(physical)
	return OS.get_keycode_string(label if label != KEY_NONE else physical)


func _process(_delta: float) -> void:
	_update_question()
	if Game.phase != Game.Phase.TALK:
		return
	var seconds := ceili(Game.time_left)
	if seconds <= 5 and seconds > 0 and seconds != _last_beep_second:
		_last_beep_second = seconds
		Sfx.play("countdown_final", -10.0)


func _refresh() -> void:
	var speaking := Game.is_local_speaker()
	_speaker_hud.visible = speaking
	# L'orateur garde le chat du direct (et celui de Twitch) pour reagir a la salle.
	_overlay.set_chat_only(speaking)
	_last_beep_second = -1
	_face_splat.visible = false
	set_marker_color(0)
	set_draw_aim(false)
	_can_buzz = false
	_logo_aimed = false
	_logo_held = false
	_update_hint()


## Lettre de la touche d'une action sur le clavier du joueur ("C" pour talk_sit en QWERTY).
static func key_label(action: StringName) -> String:
	var pad := Gamepad.label(action)
	if pad != "":
		return pad
	for event in InputMap.action_get_events(action):
		var key := event as InputEventKey
		if key != null and key.physical_keycode != KEY_NONE:
			return key_name(key.physical_keycode)
		if key != null and key.keycode != KEY_NONE:  # chat_open, toggle_mute : liees par keycode
			return OS.get_keycode_string(key.keycode)
	return ""


## Icone d'un bouton de souris pour un code de Profile.event_code (-1 gauche, -2 droit,
## -3 milieu), null pour une touche du clavier ou un bouton lateral (ecrit "M4", "M5").
static func mouse_icon(code: int) -> Texture2D:
	match code:
		-MOUSE_BUTTON_LEFT:
			return MOUSE_LEFT_ICON
		-MOUSE_BUTTON_RIGHT:
			return MOUSE_RIGHT_ICON
		-MOUSE_BUTTON_MIDDLE:
			return MOUSE_ICON
	return null


## Nom court d'un code de Profile.event_code : la touche du clavier du joueur, ou "M4", "M5"
## pour les boutons lateraux de la souris (sans icone, voir mouse_icon), comme dans la plupart
## des jeux (Godot les numerote 8 et 9, apres la molette).
static func code_name(code: int) -> String:
	if code > 0:
		return key_name(code as Key)
	match -code:
		MOUSE_BUTTON_XBUTTON1:
			return "M4"
		MOUSE_BUTTON_XBUTTON2:
			return "M5"
	return "M%d" % -code if code < 0 else ""


## Rappel d'une action dans une pastille, d'apres sa touche principale (le premier evenement
## de l'action, celui que le joueur choisit) : la touche dans `key` (un panneau dont le
## premier enfant est le Label), ou l'icone `mouse` pour le clic gauche, droit ou du milieu.
static func show_binding(action: StringName, key: Control, mouse: TextureRect) -> void:
	var events := InputMap.action_get_events(action)
	var code := Profile.event_code(events[0]) if not events.is_empty() else 0
	var pad := Gamepad.label(action)
	var icon := mouse_icon(code) if pad == "" else null
	mouse.visible = icon != null
	key.visible = icon == null
	if icon != null:
		mouse.texture = icon
	else:
		(key.get_child(0) as Label).text = pad if pad != "" else code_name(code)


## Montre (ou cache) le rappel de la touche pour buzzer.
func set_can_buzz(possible: bool) -> void:
	if possible == _can_buzz:
		return
	_can_buzz = possible
	_update_hint()


## Rappel pour le logo LARP IT : vise (le prendre) ou tenu (le lacher / le lancer).
func set_logo_hint(aimed: bool, holding: bool) -> void:
	if aimed == _logo_aimed and holding == _logo_held:
		return
	_logo_aimed = aimed
	_logo_held = holding
	_update_hint()


## L'orateur vise (ou non) l'ecran geant : crayon a cote du viseur, pastille Draw allumee.
func set_draw_aim(on: bool) -> void:
	_draw_cursor.visible = on
	_draw_tool.modulate.a = 1.0 if on else idle_tool_alpha


func _update_hint() -> void:
	_grab_pill.visible = _logo_aimed and not _logo_held
	_drop_pill.visible = _logo_held
	_logo_throw_pill.visible = _logo_held
	_overlay.set_throw_available(not _logo_held)
	# Meme bouton que le logo (grab) : le logo passe avant, comme dans stage_phase.
	_buzz_pill.visible = _can_buzz and not _logo_aimed and not _logo_held


## Question (Game.asker) : bandeau pour tous ; rappel de la touche pour le public a qui il
## reste du temps, quand personne d'autre n'a la main levee.
func _update_question() -> void:
	var talking := Game.phase == Game.Phase.TALK and not Game.is_spectating()
	var me := Net.local_id()
	var left := ceili(Game.question_time_left(Game.asker if Game.asker != 0 else me))
	var clock := "%d:%02d" % [left / 60, left % 60]
	_show_banner(Game.asker if talking else 0)
	if _banner_asker != 0:
		_question_clock.text = clock
	_question_pill.visible = talking and not Game.is_local_speaker() and left > 0 \
		and (Game.asker == 0 or Game.asker == me)
	if Game.asker == me:
		_question_action.text = tr("Lower hand") + " (" + clock + ")"
		_question_pill.modulate.a = 1.0
	else:
		# Main tout juste baissee : un temps avant de la relever (Game.QUESTION_COOLDOWN).
		var wait := ceili(Game.question_cooldown_left(me))
		_question_action.text = tr("Raise hand") + " (" + (str(wait) if wait > 0 else clock) + ")"
		_question_pill.modulate.a = 0.5 if wait > 0 else 1.0


## Bandeau du haut pour `asker` (0 : cache). La main s'agite tant que la question dure : on
## voit tout de suite qui leve la main (retour du playtest 2026-12).
func _show_banner(asker: int) -> void:
	if asker == _banner_asker:
		return
	_banner_asker = asker
	_question_banner.visible = asker != 0
	if _wave_tween != null:
		_wave_tween.kill()
		_wave_tween = null
	_question_hand.rotation = 0.0
	if asker == 0:
		return
	_question_text.text = tr("%s has a question") % Net.player_name(asker)
	_question_text.add_theme_color_override("font_color", Net.player_text_color(asker))
	FaceIcon.put_player(_question_face, asker)
	_wave_tween = create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_wave_tween.tween_property(_question_hand, "rotation", 0.32, 0.22)
	_wave_tween.tween_property(_question_hand, "rotation", -0.32, 0.22)


## Texte centre, contour noir : lisible sur n'importe quel fond (aussi sur l'ecran geant).
static func outlined_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", maxi(font_size / 6, 4))
	return label


## Met en avant le feutre choisi (appele par la scene de conference) et teinte les crayons
## de sa couleur (verre clair : meme le feutre noir s'y voit).
func set_marker_color(index: int) -> void:
	var discs := _markers.get_children()
	for i in discs.size():
		var disc := discs[i] as ColorRect
		var side := marker_size_selected if i == index else marker_size_idle
		disc.custom_minimum_size = Vector2(side, side)
		disc.modulate.a = 1.0 if i == index else 0.55
	var tint := Whiteboard.MARKER_COLORS[posmod(index, Whiteboard.MARKER_COLORS.size())]
	for pencil in _pencils:
		pencil.self_modulate = tint


## Met en avant l'objet que le spectateur va lancer.
func set_item(index: int) -> void:
	_overlay.set_item(index)


## Recharge du lancer du joueur local, sur l'objet choisi de la barre des touches.
func set_throw_cooldown(ready_at: int, duration_ms: int) -> void:
	_overlay.set_cooldown(ready_at, duration_ms)


## Barbouille l'ecran du joueur pendant `seconds` secondes, puis la tache s'efface.
func show_face_splat(color: Color, seconds: float) -> void:
	if _splat_tween != null:
		_splat_tween.kill()
	_face_splat.modulate = Color(color, splat_opacity)
	_face_splat.rotation = randf() * TAU
	# offset_transform : deplace l'image sans toucher a la mise en page.
	_face_splat.offset_transform_enabled = true
	_face_splat.offset_transform_position = Vector2(randf_range(-1.0, 1.0), randf_range(-0.6, 0.6)) * splat_spread
	_face_splat.visible = true
	_splat_tween = create_tween()
	_splat_tween.tween_interval(seconds)
	_splat_tween.tween_property(_face_splat, "modulate:a", 0.0, splat_fade_time)
	_splat_tween.tween_callback(_face_splat.hide)


## Pastille des diapositives, copiee sur celle d'Effacer (une touche de plus) : cachee sans diaporama.
func _build_slides_pill() -> void:
	_slides_pill = ($SpeakerHud/Tools/Clear as Control).duplicate()
	var key := _slides_pill.get_node(^"HBox/Key")
	key.add_sibling(key.duplicate())
	(_slides_pill.get_node(^"HBox/Icon") as TextureRect).texture = SLIDES_ICON
	(_slides_pill.get_node(^"HBox/Action") as Label).auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	$SpeakerHud/Tools.add_child(_slides_pill)
	Game.talk_slides_changed.connect(_refresh_slides)
	Game.talk_slide_changed.connect(_refresh_slides)
	_refresh_slides()


func _refresh_slides() -> void:
	_slides_pill.visible = not Game.talk_slides.is_empty()
	(_slides_pill.get_node(^"HBox/Action") as Label).text = tr("Slide %d/%d") % [Game.talk_slide + 1, Game.talk_slides.size()]
