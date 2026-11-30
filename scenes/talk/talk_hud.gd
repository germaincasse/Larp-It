class_name TalkHud
extends Control
## Affichage tete haute pendant un expose.
##   - l'orateur a son sujet, son chrono, ses feutres et le rappel de ses touches ;
##   - le public voit la scene habillee comme un direct (StreamOverlay), avec les objets
##     qu'il peut lancer ;
##   - tout le monde peut sortir son telephone (Phone) pour relire ses notes ;
##   - une tomate en pleine tete barbouille l'ecran (FaceSplat).

## Secondes restantes a partir desquelles le chrono passe au rouge.
@export var panic_seconds: int = 10
## Taille de la pastille du feutre choisi, et des autres, en pixels.
@export var marker_size_selected: float = 38.0
@export var marker_size_idle: float = 24.0
## Duree de l'effacement de la tache sur l'ecran, en secondes.
@export var splat_fade_time: float = 0.9
## Opacite de la tache : elle gene, mais on doit encore deviner la salle derriere.
@export_range(0.1, 1.0) var splat_opacity: float = 0.82
## La tache tombe au hasard autour du centre de l'ecran, dans ce rayon en pixels.
@export var splat_spread: float = 260.0
## Rappel de la touche pour buzzer : hauteur au-dessus du bas de l'ecran, en pixels.
@export var buzz_hint_margin: float = 150.0

@onready var _speaker_hud: Control = %SpeakerHud
@onready var _overlay: StreamOverlay = %StreamOverlay
@onready var _subject: Label = %HudSubject
@onready var _timer: Label = %HudTimer
@onready var _markers: HBoxContainer = %Markers
@onready var _face_splat: TextureRect = %FaceSplat

var _last_beep_second := -1
var _splat_tween: Tween
## Rappel de la touche pour buzzer (la rangee des buzzers est sur l'ecran geant).
var _buzz_hint: Label
var _buzz_text := ""
var _can_buzz := false
var _logo_text := ""


func _ready() -> void:
	_buzz_text = tr("%s: buzz to stop the talk") % key_label(&"interact")
	_buzz_hint = outlined_label(_buzz_text, 24, Color.WHITE)
	_buzz_hint.hide()
	add_child(_buzz_hint)
	_buzz_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	_buzz_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_buzz_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_buzz_hint.offset_top -= buzz_hint_margin
	_buzz_hint.offset_bottom -= buzz_hint_margin
	Game.phase_changed.connect(func(_phase: Game.Phase) -> void: _refresh())
	var discs := _markers.get_children()
	for i in mini(discs.size(), Whiteboard.MARKER_COLORS.size()):
		(discs[i] as ColorRect).color = Whiteboard.MARKER_COLORS[i]
	($SpeakerHud/Tools/Move/HBox/Key/Label as Label).text = move_keys_label()
	_refresh()


## Lettres des touches de deplacement sur le clavier du joueur : "WASD" en QWERTY,
## "ZQSD" en AZERTY (les actions sont liees a la position des touches, pas a leur lettre).
static func move_keys_label() -> String:
	var text := ""
	for action: StringName in [&"move_forward", &"move_left", &"move_back", &"move_right"]:
		for event in InputMap.action_get_events(action):
			var key := event as InputEventKey
			if key != null and key.physical_keycode != KEY_NONE:
				# Sans ecran (bots lances sans fenetre), pas de clavier a interroger.
				var label := key.physical_keycode
				if DisplayServer.get_name() != "headless":
					label = DisplayServer.keyboard_get_label_from_physical(key.physical_keycode)
				text += OS.get_keycode_string(label)
				break
	return text


func _process(_delta: float) -> void:
	if Game.phase != Game.Phase.TALK:
		return
	var seconds := ceili(Game.time_left)
	_timer.text = "%d:%02d" % [seconds / 60, seconds % 60]
	_timer.modulate = Color(1.0, 0.4, 0.38) if seconds <= panic_seconds else Color.WHITE
	if seconds <= 5 and seconds > 0 and seconds != _last_beep_second:
		_last_beep_second = seconds
		Sfx.play("countdown_final", -10.0)


func _refresh() -> void:
	var speaking := Game.is_local_speaker()
	_speaker_hud.visible = speaking
	# L'orateur garde le chat du direct (et celui de Twitch) pour reagir a la salle.
	_overlay.set_chat_only(speaking)
	_subject.text = Game.speaker_subject
	_last_beep_second = -1
	_face_splat.visible = false
	set_marker_color(0)


## Lettre de la touche d'une action sur le clavier du joueur ("E" pour interact en QWERTY).
static func key_label(action: StringName) -> String:
	for event in InputMap.action_get_events(action):
		var key := event as InputEventKey
		if key != null and key.physical_keycode != KEY_NONE:
			var label := key.physical_keycode
			if DisplayServer.get_name() != "headless":
				label = DisplayServer.keyboard_get_label_from_physical(key.physical_keycode)
			return OS.get_keycode_string(label)
	return ""


## Montre (ou cache) le rappel de la touche pour buzzer.
func set_can_buzz(possible: bool) -> void:
	_can_buzz = possible
	_update_hint()


## Rappel pour le logo LARP IT : vise (le prendre) ou tenu (le lacher / le lancer).
func set_logo_hint(aimed: bool, holding: bool) -> void:
	var key := key_label(&"interact")
	_logo_text = tr("%s: drop the logo, click: throw it") % key if holding else (tr("%s: grab the logo") % key if aimed else "")
	_update_hint()


func _update_hint() -> void:
	_buzz_hint.text = _logo_text if _logo_text != "" else _buzz_text
	_buzz_hint.visible = _logo_text != "" or _can_buzz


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


## Met en avant le feutre choisi (appele par la scene de conference).
func set_marker_color(index: int) -> void:
	var discs := _markers.get_children()
	for i in discs.size():
		var disc := discs[i] as ColorRect
		var side := marker_size_selected if i == index else marker_size_idle
		disc.custom_minimum_size = Vector2(side, side)
		disc.modulate.a = 1.0 if i == index else 0.55


## Met en avant l'objet que le spectateur va lancer.
func set_item(index: int) -> void:
	_overlay.set_item(index)


## Montre (ou cache) le rappel de la touche pour se rasseoir.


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
