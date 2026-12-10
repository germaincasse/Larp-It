extends Control
## Affichage du mode "Larper + Accomplice" sur la scene TEDx (StagePhase), tout en code comme
## les autres cartes de la scene (HudCard, BigWhite) :
##   WRITE   une question a ecrire ;
##   ANSWERS la question tiree (cachee au larpeur) : on tape ses reponses (pastilles) ;
##   INTRO   son role et son sujet (une de ses reponses) ;
##   DEBATE  on marche dans le cercle : bandeau du haut (qui vient d'etre elimine), chrono et
##           sa vitesse, rappel de son sujet, viseur et consigne du buzzer.
## Le cercle, les pupitres et la camera sont geres par StagePhase. Les labels ne se traduisent
## pas seuls (tr() explicite) : ils affichent aussi des textes de joueurs.

const GOLD := Color(1, 0.85, 0.35)
const DIM := Color(1, 1, 1, 0.6)
const BANNER_ICON := preload("res://assets/icons/lucide/scan-eye.svg")
const BELL_ICON := preload("res://assets/icons/lucide/bell.svg")

var _card_box: CenterContainer
var _kicker: Label  ## petite ligne du haut de la carte (manche, role, question)
var _title: Label
var _subtitle: Label
var _big: Label  ## sujet, en gros
var _write_box: VBoxContainer
var _question_input: LineEdit
var _send: Button
var _answer_box: VBoxContainer
var _answer_input: LineEdit
var _chips: HFlowContainer
var _done: Button
var _footer: Label

var _debate_root: Control
var _banner: Label
var _speed: Label
## Bulles de droite pendant le debat : la question, puis son role et sa reponse.
var _question_kicker: Label
var _question_text: Label
var _role_kicker: Label
var _role_answer: Label
var _role_note: Label
var _buzz_hint: Label
var _can_buzz := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_card()
	_build_debate()
	Game.phase_changed.connect(_on_phase_changed)
	Game.brief_changed.connect(func() -> void: _on_phase_changed(Game.phase))
	Game.buzzers_changed.connect(_refresh_buzz)
	_on_phase_changed(Game.phase)


## (StagePhase) le joueur vise son buzzer et peut buzzer.
func set_can_buzz(on: bool) -> void:
	if on != _can_buzz:
		_can_buzz = on
		_refresh_buzz()


# --- Construction ----------------------------------------------------------------

func _label(parent: Control, size: int, color: Color, variation: StringName = &"BigWhite") -> Label:
	var made := Label.new()
	made.theme_type_variation = variation
	made.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	made.add_theme_font_size_override("font_size", size)
	made.add_theme_color_override("font_color", color)
	made.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(made)
	return made


func _field(parent: Control, placeholder: String) -> LineEdit:
	var field := LineEdit.new()
	field.max_length = Game.MAX_TOPIC_LENGTH
	field.custom_minimum_size = Vector2(0, 60)
	field.add_theme_font_size_override("font_size", 28)
	field.placeholder_text = placeholder
	parent.add_child(field)
	return field


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.theme_type_variation = &"PrimaryButton"
	button.custom_minimum_size = Vector2(320, 64)
	button.add_theme_font_size_override("font_size", 28)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _build_card() -> void:
	_card_box = CenterContainer.new()
	_card_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card_box)
	var card := PanelContainer.new()
	card.theme_type_variation = &"HudCard"
	card.custom_minimum_size = Vector2(860, 0)
	_card_box.add_child(card)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 16)
	card.add_child(rows)
	_kicker = _label(rows, 22, DIM)
	_title = _label(rows, 44, Color.WHITE)
	_subtitle = _label(rows, 26, GOLD)
	_big = _label(rows, 60, Color.WHITE)

	_write_box = VBoxContainer.new()
	_write_box.add_theme_constant_override("separation", 12)
	rows.add_child(_write_box)
	_question_input = _field(_write_box, "Question (e.g. Favorite Pokémon?)")
	_question_input.text_submitted.connect(func(_text: String) -> void: _send_question())
	_send = _button(_write_box, "Submit", _send_question)

	_answer_box = VBoxContainer.new()
	_answer_box.add_theme_constant_override("separation", 12)
	rows.add_child(_answer_box)
	_answer_input = _field(_answer_box, "Type an answer, then Enter")
	_answer_input.text_submitted.connect(_add_answer)
	_chips = HFlowContainer.new()
	_chips.alignment = FlowContainer.ALIGNMENT_CENTER
	_chips.add_theme_constant_override("h_separation", 8)
	_chips.add_theme_constant_override("v_separation", 8)
	_answer_box.add_child(_chips)
	_done = _button(_answer_box, "Done", _finish_answers)

	_footer = _label(rows, 24, DIM)


## Pastille de verre (HudPill, comme les rappels de touches de l'expose) centree dans une
## bande pleine largeur entre `top` et `bottom` (negatifs : depuis le bas), avec un texte.
func _pill(icon: Texture2D, top: float, bottom: float) -> Label:
	var strip := CenterContainer.new()
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if top >= 0.0 else Control.PRESET_BOTTOM_WIDE)
	strip.offset_top = top
	strip.offset_bottom = bottom
	_debate_root.add_child(strip)
	var pill := PanelContainer.new()
	pill.theme_type_variation = &"HudPill"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(pill)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	pill.add_child(row)
	var picture := TextureRect.new()
	picture.texture = icon
	picture.custom_minimum_size = Vector2(34, 34)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(picture)
	var text := _label(row, 24, Color.WHITE, &"HudLabel")
	text.autowrap_mode = TextServer.AUTOWRAP_OFF  # pastille a la taille du texte
	return text


## Meme habillage que le public d'un expose (TalkHud : direct, chat, viseur, rappels de touches,
## affiche aussi pendant le debat par StagePhase) ; ici seulement ce qui est propre au debat.
func _build_debate() -> void:
	_debate_root = Control.new()
	_debate_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_debate_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_debate_root)
	# Sous la barre du direct (LIVE, spectateurs, chrono).
	_banner = _pill(BANNER_ICON, 100.0, 160.0)

	# A droite (la colonne du chat est a gauche), sous le bouton Quitter et la pastille du
	# micro coupe (StreamOverlay/MicOff, jusqu'a 162 px) : le rappel de la question et du sujet.
	var right := VBoxContainer.new()
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right.offset_right = -36.0
	right.offset_top = 180.0
	right.add_theme_constant_override("separation", 12)
	_debate_root.add_child(right)
	# Deux bulles : la question de la manche, puis ce que le joueur doit savoir (son role, sa
	# reponse, la consigne ; pour le complice, qui couvrir).
	var question_rows := _reminder_card(right)
	_question_kicker = _label(question_rows, 13, DIM, &"HudLabel")
	_question_text = _label(question_rows, 18, Color.WHITE, &"HudLabel")
	var role_rows := _reminder_card(right)
	_role_kicker = _label(role_rows, 13, DIM, &"HudLabel")
	_role_answer = _label(role_rows, 21, GOLD, &"HudLabel")
	_role_note = _label(role_rows, 15, Color.WHITE, &"HudLabel")
	for label: Label in [_question_kicker, _question_text, _role_kicker, _role_answer, _role_note]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# Consigne du buzzer a la place des rappels de l'expose (TalkHud Prompts) : quand le
	# buzzer est vise, c'est la pastille Buzz de TalkHud qui s'affiche a cette place.
	_buzz_hint = _pill(BELL_ICON, -172.0, -112.0)

	# Juste au-dessus, au centre : vitesse du chrono quand le public a buzze.
	var speed_strip := CenterContainer.new()
	speed_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speed_strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	speed_strip.offset_top = -232.0
	speed_strip.offset_bottom = -180.0
	_debate_root.add_child(speed_strip)
	var speed_card := PanelContainer.new()
	speed_card.theme_type_variation = &"HudPill"
	speed_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speed_strip.add_child(speed_card)
	_speed = _label(speed_card, 24, GOLD, &"HudLabel")
	_speed.autowrap_mode = TextServer.AUTOWRAP_OFF


## Une bulle de rappel (HudCard) dans la colonne de droite ; rend la colonne de ses lignes.
func _reminder_card(column: Control) -> VBoxContainer:
	var card := PanelContainer.new()
	card.theme_type_variation = &"HudCard"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.custom_minimum_size = Vector2(270, 0)
	column.add_child(card)
	# Marges du HudCard trop larges pour une petite bulle : meme style, marges reduites.
	var style := card.get_theme_stylebox(&"panel").duplicate() as StyleBox
	style.content_margin_left = 24.0
	style.content_margin_right = 24.0
	style.content_margin_top = 14.0
	style.content_margin_bottom = 14.0
	card.add_theme_stylebox_override(&"panel", style)
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.custom_minimum_size = Vector2(240, 0)  # les labels a retour a la ligne ont une largeur
	rows.add_theme_constant_override("separation", 2)
	card.add_child(rows)
	return rows


# --- Phases ----------------------------------------------------------------------

func _process(_delta: float) -> void:
	if not visible:
		return
	var seconds := ceili(Game.time_left)
	var clock := "%d:%02d" % [seconds / 60, seconds % 60]
	_footer.text = clock
	var speed := Game.debate_speed()
	_speed.get_parent().visible = speed > 1.01  # sa pastille
	_speed.text = tr("Clock x%.1f") % speed


func _on_phase_changed(phase: Game.Phase) -> void:
	var shown := [Game.Phase.WRITE, Game.Phase.ANSWERS, Game.Phase.INTRO, Game.Phase.DEBATE]
	visible = Game.accomplice_round and phase in shown and not Game.is_spectating()
	if not visible:
		return
	_card_box.visible = phase != Game.Phase.DEBATE
	_debate_root.visible = phase == Game.Phase.DEBATE
	_write_box.visible = false
	_answer_box.visible = false
	_footer.visible = phase != Game.Phase.INTRO
	_kicker.text = tr("ROUND %d / %d") % [Game.round_index + 1, Game.rounds_total]
	_big.text = ""
	match phase:
		Game.Phase.WRITE:
			_fill_write()
		Game.Phase.ANSWERS:
			_fill_answers()
		Game.Phase.INTRO:
			_fill_role()
		Game.Phase.DEBATE:
			_fill_debate()
	for label: Label in [_kicker, _subtitle, _big]:
		label.visible = not label.text.is_empty()


func _fill_write() -> void:
	_title.text = tr("Ask a question")
	_subtitle.text = tr("Waiting for the others...") if Game.topic_sent \
		else tr("Everyone but the larper may have to answer it")
	_write_box.visible = true
	_question_input.clear()
	_set_write_locked(Game.topic_sent)
	if not Game.topic_sent:
		_question_input.grab_focus()


func _set_write_locked(locked: bool) -> void:
	_question_input.editable = not locked
	_send.disabled = locked
	_send.text = "Sent" if locked else "Submit"


func _send_question() -> void:
	if Game.topic_sent or Game.phase != Game.Phase.WRITE:
		return
	var question_text := _question_input.text.strip_edges()
	if question_text.is_empty():
		_question_input.grab_focus()
		return
	Game.submit_question(question_text)
	_set_write_locked(true)
	_subtitle.text = tr("Waiting for the others...")
	Sfx.play("ui_click")


func _fill_answers() -> void:
	if Game.is_larper:
		_kicker.text = tr("YOU ARE THE LARPER")
		_title.text = tr("The question is hidden from you")
		_subtitle.text = tr("The others are answering. You'll get one of their answers!")
		return
	_kicker.text = tr("THE QUESTION")
	_title.text = Game.question
	_subtitle.text = tr("Type as many answers as you can: +%d each") % Game.rules.answer_points
	_answer_box.visible = true
	_answer_input.clear()
	_refresh_answers()
	_answer_input.grab_focus()


func _add_answer(text: String) -> void:
	var answer := text.strip_edges()
	_answer_input.clear()
	if answer.is_empty() or Game.answers_sent or answer in Game.my_answers or Game.my_answers.size() >= Game.MAX_ANSWERS:
		return
	var answers := Game.my_answers.duplicate()
	answers.append(answer)
	Game.submit_answers(answers, false)
	Sfx.play("ui_click")
	_refresh_answers()


func _remove_answer(answer: String) -> void:
	if Game.answers_sent:
		return
	var answers := Game.my_answers.duplicate()
	answers.remove_at(answers.find(answer))
	Game.submit_answers(answers, false)
	_refresh_answers()


func _finish_answers() -> void:
	if Game.my_answers.is_empty() or Game.answers_sent:
		return
	Game.submit_answers(Game.my_answers, true)
	Sfx.play("ui_click")
	_refresh_answers()


## Une pastille par reponse (clic : la retirer), et l'etat du bouton Done.
func _refresh_answers() -> void:
	for child in _chips.get_children():
		_chips.remove_child(child)
		child.queue_free()
	for answer in Game.my_answers:
		var chip := Button.new()
		chip.text = answer if Game.answers_sent else answer + "  ×"
		chip.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		chip.focus_mode = Control.FOCUS_NONE
		chip.add_theme_font_size_override("font_size", 24)
		chip.disabled = Game.answers_sent
		chip.pressed.connect(_remove_answer.bind(answer))
		_chips.add_child(chip)
	_chips.visible = not Game.my_answers.is_empty()
	_answer_input.editable = not Game.answers_sent
	_done.disabled = Game.answers_sent or Game.my_answers.is_empty()
	_done.text = "Waiting for the others..." if Game.answers_sent else "Done"


func _fill_role() -> void:
	_big.text = Game.subject
	if Game.is_larper:
		_kicker.text = tr("The question is hidden from you")
		_title.text = tr("YOU ARE THE LARPER")
		_subtitle.text = tr("Guess the question from what the others say. Blend in!")
	elif Game.accomplice_of != 0:
		_kicker.text = Game.question
		_title.text = tr("YOU ARE THE ACCOMPLICE")
		_subtitle.text = _cover_line()
	else:
		_kicker.text = Game.question
		_title.text = tr("Your answer")
		_subtitle.text = tr("Defend it, and find the larper!")
	# Le telephone (F) le rappelle pendant le debat.
	var lines := PackedStringArray([_kicker.text, Game.subject])
	if Game.accomplice_of != 0:
		lines.append(_cover_line())
	if not Game.my_answers.is_empty():
		lines.append(", ".join(Game.my_answers))
	Game.notes = "\n\n".join(lines)


func _cover_line() -> String:
	return tr("Cover for %s, who got your answer: %s") % [Net.player_name(Game.accomplice_of), Game.larper_topic]


func _fill_debate() -> void:
	_banner.text = tr("%s was voted out. Not the larper!") % Net.player_name(Game.voted_out) \
		if Game.voted_out != 0 else tr("Debate! Who's the larper?")
	_question_kicker.text = tr("THE QUESTION")
	_question_text.text = tr("The question is hidden from you") if Game.is_larper else Game.question
	_role_answer.text = Game.subject
	if Game.is_larper:
		_role_kicker.text = tr("YOU ARE THE LARPER")
		_role_note.text = tr("Guess the question from what the others say. Blend in!")
	elif Game.accomplice_of != 0:
		_role_kicker.text = tr("YOU ARE THE ACCOMPLICE")
		_role_note.text = _cover_line()
	else:
		_role_kicker.text = tr("Your answer").to_upper()
		_role_note.text = tr("Defend it, and find the larper!")
	_refresh_buzz()


func _refresh_buzz() -> void:
	if Game.phase != Game.Phase.DEBATE:
		return
	var buzzed := Net.local_id() in Game.buzzed
	# Buzzer vise : la pastille Buzz de TalkHud (touche, cloche) prend la place de celle-ci.
	_buzz_hint.get_parent().get_parent().visible = buzzed or not _can_buzz
	_buzz_hint.text = tr("Buzzed! The clock runs faster") if buzzed \
		else tr("Buzz at your stand to speed up the clock")
