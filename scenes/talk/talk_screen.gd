extends Control
## Contenu de l'ecran geant de la scene (affiche dans le SubViewport de ted_stage.tscn).
## Pendant un expose : a gauche une colonne avec l'orateur, son sujet, l'image du sujet et
## le chrono ; tout le reste est blanc, pour ecrire. Le tableau blanc couvre tout l'ecran,
## par-dessus la colonne et le bandeau des buzzers : on dessine aussi sur l'image du sujet.
## L'image prend toute la place libre de la colonne (elle etait trop petite, retour du
## 2026-12-01) : colonne elargie, chrono et logo cote a cote en bas pour lui laisser la hauteur.
## Entre les exposes : un ecran d'attente.

@onready var _speaker: Label = %SpeakerLabel
@onready var _subject: Label = %SubjectLabel
@onready var _timer: Label = %TimerLabel
@onready var _image: TextureRect = %SubjectImage
@onready var _no_image: Label = %NoImageLabel
@onready var _whiteboard: Whiteboard = %Whiteboard
@onready var _idle: Control = %IdleScreen
@onready var _idle_label: Label = %IdleLabel

## Buzzers, dans un bandeau en bas de l'ecran qui prolonge la colonne (meme style) : un
## visage et un nom par spectateur, barre d'un X rouge quand il a buzze. Tout le monde la
## voit sur l'ecran geant.
const BUZZ_FACE_SIZE := 72.0
const BUZZ_CARD_WIDTH := 110.0
const BUZZ_COLUMNS := Net.MAX_PLAYERS
const BUZZ_BAR_HEIGHT := 150.0
var _buzz_strip: Control
var _buzz_row: GridContainer
## Diapositives de l'orateur (application Pointless) dans la partie blanche, sous le tableau
## blanc : il dessine par-dessus. Leurs images, decodees une fois par expose.
const SLIDE_MARGIN := 28.0
var _slide_view := SlideView.new()
## La diapositive garde sa forme (SlideDeck.ASPECT), au milieu de la partie blanche.
var _slide_frame := AspectRatioContainer.new()
## Par diapositive, l'image de chaque zone (null pour du texte).
var _slide_textures: Array[Array] = []
## Diapositive affichee (-1 : aucune) : un clic sur la meme ne rejoue pas sa transition.
var _shown_slide := -1


func _ready() -> void:
	_build_buzz_row()
	_slide_frame.ratio = SlideDeck.ASPECT
	_slide_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slide_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_slide_frame.offset_left = ($Side as Control).offset_right + SLIDE_MARGIN
	_slide_frame.offset_top = SLIDE_MARGIN
	_slide_frame.offset_right = -SLIDE_MARGIN
	_slide_frame.offset_bottom = -BUZZ_BAR_HEIGHT - SLIDE_MARGIN
	_slide_frame.add_child(_slide_view)
	add_child(_slide_frame)
	move_child(_slide_frame, _whiteboard.get_index())
	Game.talk_slides_changed.connect(_on_talk_slides)
	Game.talk_slide_changed.connect(_show_slide.bind(true))
	_on_talk_slides()
	Game.phase_changed.connect(_on_phase_changed)
	Game.buzzers_changed.connect(_refresh_buzzers)
	Net.players_changed.connect(_refresh_buzzers)
	_on_phase_changed(Game.phase)


func _process(_delta: float) -> void:
	if Game.phase == Game.Phase.TALK:
		var seconds := ceili(Game.time_left)
		_timer.text = "%d:%02d" % [seconds / 60, seconds % 60]
		_timer.modulate = Color(1.0, 0.3, 0.25) if seconds <= 10 else Color.WHITE
		if Game.asker != 0:
			# Main levee : le chrono attend, ambre et clignotant (comme OfficeBand.pause).
			_timer.modulate = Color(Office.AMBER, 0.65 + 0.35 * cos(Time.get_ticks_msec() * 0.006))


func _on_phase_changed(phase: Game.Phase) -> void:
	_refresh_buzzers()
	_show_slide(false)
	match phase:
		Game.Phase.TALK_INTRO:
			_whiteboard.clear()
			_show_speaker()
			_timer.text = ""
		Game.Phase.TALK, Game.Phase.JUDGE:
			_show_speaker()  # aussi ici : l'ecran peut naitre en plein expose (partie de test)
			# JUDGE : le dessin de l'expose reste au mur pendant que le public juge le defi.
		Game.Phase.VOTE:
			_show_idle("Vote")
		Game.Phase.RESULTS:
			_show_idle("Results")
		Game.Phase.FINAL:
			_show_idle("")
		_:
			_show_idle("")


func _show_speaker() -> void:
	_idle.visible = false
	_speaker.text = "???" if TalkEvents.active(TalkEvents.VPN) else Net.player_name(Game.speaker_id)
	_subject.text = Game.speaker_subject
	_image.texture = Game.speaker_image
	_no_image.visible = Game.speaker_image == null


## Bandeau colle a la colonne, tout le long du bas de l'ecran, avec le fond de la colonne :
## les deux forment un L. Il passe sous le tableau blanc, comme la colonne : l'orateur dessine
## sur tout l'ecran et ses traits restent par-dessus (retour du 2026-12-01).
func _build_buzz_row() -> void:
	var side := $Side as PanelContainer
	var bar := PanelContainer.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("panel", side.get_theme_stylebox("panel"))
	bar.anchor_right = 1.0
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.offset_left = side.offset_right
	bar.offset_top = -BUZZ_BAR_HEIGHT
	add_child(bar)
	move_child(bar, _whiteboard.get_index())
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(center)
	_buzz_row = GridContainer.new()
	_buzz_row.columns = BUZZ_COLUMNS
	_buzz_row.add_theme_constant_override("h_separation", 12)
	_buzz_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_buzz_row)
	_buzz_strip = bar


## Refait la rangee pour l'expose en cours. VPN ON : visages et noms caches, couleurs melangees.
func _refresh_buzzers() -> void:
	var talking := Game.phase == Game.Phase.TALK_INTRO or Game.phase == Game.Phase.TALK
	var audience := Game.audience()
	_buzz_strip.visible = talking and not audience.is_empty()
	for child in _buzz_row.get_children():
		child.queue_free()
	if not _buzz_strip.visible:
		return
	var vpn := TalkEvents.active(TalkEvents.VPN)
	var colors := TalkEvents.vpn_colors(Net.player_ids(), Game.round_index) if vpn else {}
	for id in audience:
		_buzz_row.add_child(_buzz_card(id, vpn, colors.get(id, Net.player_color(id))))


func _buzz_card(id: int, hidden: bool, color: Color) -> Control:
	var buzzed := id in Game.buzzed
	var card := VBoxContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_constant_override("separation", 4)
	var face := TextureRect.new()
	face.custom_minimum_size = Vector2.ONE * BUZZ_FACE_SIZE
	face.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if not hidden:
		FaceIcon.put(face, Net.player_emoji(id), color)
	face.self_modulate.a = 0.45 if buzzed else 1.0
	card.add_child(face)
	if hidden:
		var unknown := TalkHud.outlined_label("?", int(BUZZ_FACE_SIZE * 0.8), color)
		face.add_child(unknown)
		unknown.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if buzzed:
		# Deux traits plutot qu'une lettre : pile au centre du visage, quelle que soit la police.
		var cross := Control.new()
		cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.add_child(cross)
		cross.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cross.draw.connect(func() -> void:
			var inset := cross.size * 0.22
			for pass_width: float in [11.0, 6.0]:
				var tint := Color(0.07, 0.07, 0.11) if pass_width > 6.0 else Color("#ff3b30")
				cross.draw_line(inset, cross.size - inset, tint, pass_width, true)
				cross.draw_line(Vector2(cross.size.x - inset.x, inset.y), Vector2(inset.x, cross.size.y - inset.y), tint, pass_width, true))
	var name_label := Label.new()
	name_label.text = "???" if hidden else Net.player_name(id)
	name_label.theme_type_variation = &"MediumWhite"
	name_label.add_theme_font_size_override("font_size", 22)
	name_label.add_theme_color_override("font_color", color)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.custom_minimum_size.x = BUZZ_CARD_WIDTH
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.clip_text = true
	name_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # un joueur nomme "Host" reste "Host"
	card.add_child(name_label)
	return card


func _show_idle(text: String) -> void:
	_idle.visible = true
	_idle_label.text = text


func _on_talk_slides() -> void:
	_slide_textures.clear()
	for slide: Dictionary in Game.talk_slides:
		var textures: Array = []
		for zone: Dictionary in slide["zones"]:
			var jpg: PackedByteArray = zone.get("jpg", PackedByteArray())
			var image := Image.new()
			var readable := Game.is_safe_jpg(jpg) and image.load_jpg_from_buffer(jpg) == OK
			textures.append(ImageTexture.create_from_image(image) if readable else null)
		_slide_textures.append(textures)
	_shown_slide = -1
	_show_slide(true)


## Diapositive en cours de l'orateur, s'il en a, avec les zones de ses clics deja faits.
## `animate` : une nouvelle diapositive entre avec sa transition ; sur la meme, les zones qui
## arrivent jouent leur entree.
func _show_slide(animate: bool) -> void:
	var talking := Game.phase in [Game.Phase.TALK_INTRO, Game.Phase.TALK, Game.Phase.JUDGE]
	var was_visible := _slide_frame.visible
	_slide_frame.visible = talking and Game.talk_slide < _slide_textures.size()
	if not _slide_frame.visible:
		_shown_slide = -1
	elif was_visible and _shown_slide == Game.talk_slide:
		_slide_view.set_build(Game.talk_build, animate)
	else:
		_shown_slide = Game.talk_slide
		_slide_view.show_slide(Game.talk_slides[Game.talk_slide], _slide_textures[Game.talk_slide], animate, Game.talk_build)
