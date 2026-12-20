extends Control
## Mode "Larper + Accomplice" sur la scene TEDx (StagePhase), maquettes B-Question, B-Answers,
## B-YourAnswer, en code avec le kit Office. Un bandeau en haut a chaque etape, et :
##   WRITE   fenetre "New question" : une question a ecrire ;
##   ANSWERS fenetre "Brainstorm" : la question tiree (cachee au larpeur), ses reponses en pastilles ;
##   INTRO   fenetre "Your answer" : son role et son sujet (une de ses reponses) ;
##   DEBATE  on marche dans le cercle : qui vient d'etre elimine, rappels a gauche (la question,
##           son role), consigne du buzzer et vitesse du chrono en bas.
## Le cercle, les pupitres, la camera et la barre du haut sont geres par StagePhase. Les labels
## ne se traduisent pas seuls (tr() explicite) : ils affichent aussi des textes de joueurs.

const ICONS := "res://assets/icons/lucide/%s.svg"

var _band: OfficeBand
var _clock: Label
var _tally: Label  ## ANSWERS : nombre de reponses et points
var _dock: OfficeDock
var _mic_hint: PanelContainer

var _write: OfficeWindow
var _from: Label
var _question_input: LineEdit
var _question_count: Label
var _send: Button

var _answers: OfficeWindow
var _answers_kicker: Label
var _answers_title: Label
var _answers_note: Label
var _answer_row: Control
var _answer_input: LineEdit
var _chips_box: Control
var _chips: HFlowContainer
var _done: Button

var _role: OfficeWindow
var _role_question: Label
var _role_kicker: Label
var _role_answer: Label
var _role_note: Label

var _debate_root: Control
var _banner: Label
var _speed: Label
var _debate_question: Label
var _debate_role_kicker: Label
var _debate_answer: Label
var _debate_note: Label
var _buzz_hint: Label
var _can_buzz := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band = OfficeBand.new()
	_band.offset_top = OfficeBand.TOP_WITHOUT_BAR  # pas de barre LARP_OS sur la scene
	add_child(_band)
	_build_write()
	_build_answers()
	_build_role()
	_build_debate()
	_dock = OfficeDock.new()
	add_child(_dock)
	Game.phase_changed.connect(_on_phase_changed)
	Game.brief_changed.connect(func() -> void: _on_phase_changed(Game.phase))
	Game.buzzers_changed.connect(_refresh_buzz)
	Voice.mute_changed.connect(_refresh_mic)
	Profile.bindings_changed.connect(func() -> void: _on_phase_changed(Game.phase))
	_on_phase_changed(Game.phase)


## (StagePhase) le joueur vise son buzzer et peut buzzer.
func set_can_buzz(on: bool) -> void:
	if on != _can_buzz:
		_can_buzz = on
		_refresh_buzz()


# --- Construction ----------------------------------------------------------------

func _window(title: String, color: Color, width: int, glyph: String) -> OfficeWindow:
	var window := OfficeWindow.new(title, color, false, load("res://assets/icons/lucide/%s.svg" % glyph))
	window.set_anchors_preset(Control.PRESET_CENTER_TOP)
	window.grow_horizontal = Control.GROW_DIRECTION_BOTH
	window.offset_left = -width / 2
	window.offset_right = width / 2
	window.offset_top = 210
	add_child(window)
	return window


func _text(text: String, size: int, weight := 400, color := Office.INK) -> Label:
	var label := Office.label(text, size, weight, color)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## Champ a liseré vert de la maquette.
func _field(placeholder: String, height: int, font_size: int) -> LineEdit:
	var field := LineEdit.new()
	field.max_length = Game.MAX_TOPIC_LENGTH
	field.placeholder_text = placeholder
	field.custom_minimum_size.y = height
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.add_theme_font_size_override("font_size", font_size)
	field.add_theme_font_override("font", Office.font(600))
	var style := Office.box(Office.WHITE, 12, Office.GREEN, 3, Vector2(21, 0))
	field.add_theme_stylebox_override("normal", style)
	field.add_theme_stylebox_override("focus", style)
	field.add_theme_stylebox_override("read_only", Office.box(Office.PANEL, 12, Office.RULE, 2, Vector2(21, 0)))
	return field


## Ligne "From / To / Question" du message : libelle gris a gauche, contenu a droite.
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


func _build_write() -> void:
	_write = _window("New question", Office.BLUE, 1050, "circle-help")
	var sheet := Office.panel(Office.box(Office.WHITE, 0, Color.TRANSPARENT, 0, Vector2(30, 0)))
	_write.body.add_child(sheet)
	var rows := Office.vbox(0)
	sheet.add_child(rows)
	var from := _text(Net.player_name(Net.local_id()), 21, 600)
	from.size_flags_horizontal = Control.SIZE_EXPAND_FILL  # texte a retour a la ligne : sans largeur, une lettre par ligne
	_mail_row(rows, "From", from, 66)
	var to := Office.label("Everyone but the larper", 21, 600)
	to.add_theme_stylebox_override("normal", Office.box(Color("EEF0F3"), 30, Color.TRANSPARENT, 0, Vector2(18, 4)))
	var to_row := _mail_row(rows, "To", to, 66)
	var why := Office.label("· they may have to answer it", 21, 400, Office.MUTED)
	why.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	to_row.add_child(why)
	_question_input = _field("Favorite Pokémon?", 78, 33)
	_question_input.text_submitted.connect(func(_text: String) -> void: _send_question())
	_question_input.text_changed.connect(func(text: String) -> void:
		_refresh_write_count(text)
		Game.send_draft(text))  # pas besoin d'Entree : l'hote la prend a la fin du chrono
	_mail_row(rows, "Question", _question_input, 114, true)
	_from = from

	var foot := _write.footer()
	var hint := Office.label("Open questions with lots of possible answers work best.", 20, 400, Office.MUTED)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(hint)
	_question_count = Office.label("", 18, 400, Office.MUTED)
	_question_count.add_theme_font_override("font", Office.font(400, true))
	_question_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(_question_count)
	_send = Office.button("Send question", "Primary")
	_send.custom_minimum_size.y = 66
	_send.add_theme_font_size_override("font_size", 22)
	_send.pressed.connect(_send_question)
	foot.add_child(_send)


func _build_answers() -> void:
	_answers = _window("Brainstorm", Office.AMBER, 1050, "lightbulb")
	_answers.custom_minimum_size.y = 660
	var pad := Office.margin(30, 24, 30, 21)
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_answers.body.add_child(pad)
	var column := Office.vbox(12)
	pad.add_child(column)
	_answers_kicker = Office.caption("", Office.MUTED, 16)
	_answers_kicker.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	column.add_child(_answers_kicker)
	_answers_title = _text("", 39, 700)
	column.add_child(_answers_title)
	_answers_note = _text("", 21, 400, Office.MUTED)
	column.add_child(_answers_note)

	_answer_row = Office.hbox(12)
	column.add_child(_answer_row)
	_answer_input = _field("Type an answer, then Enter", 72, 27)
	_answer_input.text_submitted.connect(_add_answer)
	# Entree ajoute la reponse et laisse le curseur dans le champ pour la suivante (playtest du 2026-12-18).
	_answer_input.keep_editing_on_text_submit = true
	# La reponse en cours, pas encore ajoutee, compte a la fin du chrono.
	_answer_input.text_changed.connect(func(text: String) -> void: Game.send_draft(text))
	_answer_row.add_child(_answer_input)
	var add := Office.button("Add", "Primary")
	add.custom_minimum_size = Vector2(120, 72)
	add.add_theme_font_size_override("font_size", 22)
	add.pressed.connect(func() -> void: _add_answer(_answer_input.text))
	_answer_row.add_child(add)

	_chips_box = Office.panel(Office.box(Office.WHITE, 15, Office.RULE, 2, Vector2(15, 15)))
	_chips_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_chips_box)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_chips_box.add_child(scroll)
	_chips = HFlowContainer.new()
	_chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chips.add_theme_constant_override("h_separation", 12)
	_chips.add_theme_constant_override("v_separation", 12)
	scroll.add_child(_chips)

	var foot := _answers.footer()
	var hint := Office.label("Ends early when everyone presses Done.", 20, 400, Office.MUTED)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(hint)
	_done = Office.button("Done")
	_done.custom_minimum_size = Vector2(180, 66)
	_done.add_theme_font_size_override("font_size", 22)
	_done.pressed.connect(_finish_answers)
	foot.add_child(_done)


func _build_role() -> void:
	_role = _window("Your answer", Office.GREEN, 1140, "notebook-pen")
	var only := Office.label("Only you see this", 18, 600, Office.MUTED)
	only.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_role.title_bar.add_child(only)
	var pad := Office.margin(36, 27, 36, 33)
	_role.body.add_child(pad)
	var column := Office.vbox(21)
	pad.add_child(column)
	var question := Office.vbox(3)
	question.add_child(Office.caption("The question", Office.MUTED, 16))
	_role_question = _text("", 30, 600)
	question.add_child(_role_question)
	column.add_child(question)
	# La reponse : boite de hauteur fixe, le texte rapetisse avec sa longueur (deux lignes au plus).
	var answer_box := Office.panel(Office.box(Office.WHITE, 15, Office.GREEN, 3, Vector2(30, 24)))
	answer_box.custom_minimum_size.y = 252
	column.add_child(answer_box)
	var answer := Office.vbox(6)
	answer.alignment = BoxContainer.ALIGNMENT_CENTER
	answer_box.add_child(answer)
	_role_kicker = Office.caption("", Office.GREEN_TEXT, 16)
	_role_kicker.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	answer.add_child(_role_kicker)
	_role_answer = _text("", 66, 700)
	_role_answer.max_lines_visible = 2
	_role_answer.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	answer.add_child(_role_answer)
	var strip := Office.panel(Office.box(Office.STRIP, 15, Color.TRANSPARENT, 0, Vector2(27, 21)))
	column.add_child(strip)
	var line := Office.hbox(18)
	strip.add_child(line)
	var icon := TextureRect.new()
	icon.texture = load(ICONS % "search")
	icon.modulate = Office.GREEN
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(33, 33)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(icon)
	_role_note = _text("", 25, 600, Office.ON_COLOR)
	_role_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(_role_note)


## Petite carte flottante centree dans une bande pleine largeur entre `top` et `bottom`
## (negatifs : depuis le bas), avec une icone et un texte.
func _pill(icon: Texture2D, top: float, bottom: float) -> Label:
	var strip := CenterContainer.new()
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if top >= 0.0 else Control.PRESET_BOTTOM_WIDE)
	strip.offset_top = top
	strip.offset_bottom = bottom
	_debate_root.add_child(strip)
	var pill := Office.panel(_card_style(Vector2(24, 9), 15))
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(pill)
	var row := Office.hbox(12)
	pill.add_child(row)
	if icon != null:
		var picture := TextureRect.new()
		picture.texture = icon
		picture.modulate = Office.INK
		picture.custom_minimum_size = Vector2(30, 30)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(picture)
	var text := _text("", 22, 600)
	text.autowrap_mode = TextServer.AUTOWRAP_OFF  # carte a la taille du texte
	row.add_child(text)
	return text


static func _card_style(pad: Vector2, radius := 18) -> StyleBoxFlat:
	var style := Office.floating(Office.PANEL, radius)
	style.content_margin_left = pad.x
	style.content_margin_right = pad.x
	style.content_margin_top = pad.y
	style.content_margin_bottom = pad.y
	return style


## Meme habillage que le public d'un expose (TalkHud : chat, viseur, rappels de touches,
## affiche aussi pendant le debat par StagePhase) ; ici seulement ce qui est propre au debat.
func _build_debate() -> void:
	_debate_root = Control.new()
	_debate_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_debate_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_debate_root)
	# Sous le bandeau du haut.
	_banner = _pill(load(ICONS % "scan-eye"), 186.0, 246.0)

	# A gauche (le chat est a droite), sous la pastille du micro coupe (StreamOverlay/MicOff) :
	# la question de la manche, puis son role et sa reponse (pour le complice, qui couvrir).
	var left := Office.vbox(12)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.position = Vector2(24, 150)
	left.custom_minimum_size.x = 405
	_debate_root.add_child(left)
	var question_card := Office.panel(_card_style(Vector2(24, 15)))
	left.add_child(question_card)
	var question_rows := Office.vbox(3)
	question_card.add_child(question_rows)
	question_rows.add_child(Office.caption("The question", Office.MUTED, 15))
	_debate_question = _text("", 22, 600)
	question_rows.add_child(_debate_question)
	var role_card := Office.panel(_card_style(Vector2(24, 15)))
	left.add_child(role_card)
	var role_rows := Office.vbox(3)
	role_card.add_child(role_rows)
	_debate_role_kicker = Office.caption("", Office.GREEN_TEXT, 15)
	_debate_role_kicker.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	role_rows.add_child(_debate_role_kicker)
	_debate_answer = _text("", 27, 700)
	role_rows.add_child(_debate_answer)
	_debate_note = _text("", 19, 400, Office.MUTED)
	role_rows.add_child(_debate_note)

	# Consigne du buzzer a la place des rappels de l'expose (TalkHud Prompts) : quand le
	# buzzer est vise, c'est la pastille Buzz de TalkHud qui s'affiche a cette place.
	_buzz_hint = _pill(load(ICONS % "bell"), -172.0, -112.0)
	# Juste au-dessus, au centre : vitesse du chrono quand le public a buzze.
	_speed = _pill(null, -232.0, -180.0)
	_speed.add_theme_color_override("font_color", Office.AMBER_TEXT)


# --- Phases ----------------------------------------------------------------------

func _process(_delta: float) -> void:
	if not visible:
		return
	if _clock != null:
		var seconds := ceili(Game.time_left)
		_clock.text = "%d:%02d" % [seconds / 60, seconds % 60]
		OfficeBand.warn(_clock, seconds <= 10)
	var speed := Game.debate_speed()
	_speed.get_parent().get_parent().visible = speed > 1.01  # sa carte
	_speed.text = tr("Clock x%.1f") % speed


func _on_phase_changed(phase: Game.Phase) -> void:
	var shown := [Game.Phase.WRITE, Game.Phase.ANSWERS, Game.Phase.INTRO, Game.Phase.DEBATE]
	visible = Game.accomplice_round and phase in shown and not Game.is_spectating()
	if not visible:
		return
	_write.visible = phase == Game.Phase.WRITE
	_answers.visible = phase == Game.Phase.ANSWERS
	_role.visible = phase == Game.Phase.INTRO
	_debate_root.visible = phase == Game.Phase.DEBATE
	_dock.visible = phase != Game.Phase.DEBATE  # au debat, les rappels de l'expose (TalkHud)
	_band.clear()
	_band.add_cell("Round", "%d / %d" % [Game.round_index + 1, Game.rounds_total])
	_tally = null
	_dock.clear()
	match phase:
		Game.Phase.WRITE:
			_band.add_cell("Step", "Ask a question")
			_clock = _band.add_dark_cell("Left")
			if not Gamepad.active:  # a la manette, Entree est sur le clavier de Steam
				_dock.add_hint("Enter", tr("Send"))
			_fill_write()
		Game.Phase.ANSWERS:
			if not Game.is_larper:
				_tally = _band.add_cell("Your answers")
			_clock = _band.add_dark_cell("Left")
			if not Game.is_larper and not Gamepad.active:  # le larpeur ne tape rien
				_dock.add_hint("Enter", tr("Add answer"))
			_fill_answers()
		Game.Phase.INTRO:
			_band.add_cell("Next", "Debate")
			_clock = _band.add_dark_cell("Starts in")
			_dock.add_hint(TalkHud.key_label(&"chat_open"), tr("Chat"))
			_dock.add_hint(TalkHud.key_label(&"talk_phone"), tr("Notes"))
			_fill_role()
		Game.Phase.DEBATE:
			_clock = _band.add_dark_cell("Left")
			_fill_debate()
	_mic_hint = _dock.add_hint(TalkHud.key_label(&"toggle_mute"), "")
	_refresh_mic()


func _refresh_mic() -> void:
	if _mic_hint == null or not is_instance_valid(_mic_hint):
		return
	var muted := Voice.is_mic_off()
	OfficeDock.set_alert(_mic_hint, muted, tr("Mic muted") if muted else tr("Mic on"))


func _fill_write() -> void:
	_from.text = Net.player_name(Net.local_id())
	_question_input.clear()
	_refresh_write_count("")
	_set_write_locked(Game.topic_sent)
	if not Game.topic_sent:
		_question_input.grab_focus()


func _refresh_write_count(text: String) -> void:
	_question_count.text = "%d / %d" % [text.length(), Game.MAX_TOPIC_LENGTH]


func _set_write_locked(locked: bool) -> void:
	_question_input.editable = not locked
	_send.disabled = locked
	_send.text = tr("Sent ✓") if locked else tr("Send question")


func _send_question() -> void:
	if Game.topic_sent or Game.phase != Game.Phase.WRITE:
		return
	var question_text := _question_input.text.strip_edges()
	if question_text.is_empty():
		_question_input.grab_focus()
		return
	Game.submit_question(question_text)
	_set_write_locked(true)
	Sfx.play("ui_click")


func _fill_answers() -> void:
	var larper := Game.is_larper
	_answer_row.visible = not larper
	_chips_box.visible = not larper
	_done.get_parent().get_parent().visible = not larper  # le pied de la fenetre
	_answers.custom_minimum_size.y = 0 if larper else 660  # sans saisie, la fenetre se resserre sur le texte
	_answers.offset_bottom = _answers.offset_top  # la hauteur suit le contenu, la largeur (offsets) reste
	if larper:
		_answers_kicker.text = tr("YOU ARE THE LARPER")
		_answers_title.text = tr("The question is hidden from you")
		_answers_note.text = tr("The others are answering. You'll get one of their answers!")
		return
	_answers_kicker.text = tr("THE QUESTION")
	_answers_title.text = Game.question
	_answers_note.text = tr("Type as many answers as you can: +%d each") % Game.rules.answer_points
	_answer_input.clear()
	_refresh_answers()
	_answer_input.grab_focus()


func _add_answer(text: String) -> void:
	var answer := text.strip_edges()
	_answer_input.clear()
	Game.send_draft("")
	_answer_input.grab_focus.call_deferred()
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


## Une pastille verte par reponse (clic : la retirer), le compte du bandeau, le bouton Done.
func _refresh_answers() -> void:
	for child in _chips.get_children():
		_chips.remove_child(child)
		child.queue_free()
	var points: int = Game.rules.answer_points
	for answer in Game.my_answers:
		var chip := Office.button("", "Flat")
		chip.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		chip.text = answer if Game.answers_sent else answer + "  ×"
		chip.tooltip_text = "" if Game.answers_sent else tr("Remove")
		chip.add_theme_font_size_override("font_size", 21)
		var style := Office.box(Office.GREEN_SOFT, 30, Color("A7E8BD"), 2, Vector2(18, 6))
		for state in ["normal", "hover", "pressed", "disabled"]:
			chip.add_theme_stylebox_override(state, style)
		chip.add_theme_color_override("font_disabled_color", Office.INK)
		chip.disabled = Game.answers_sent
		chip.pressed.connect(_remove_answer.bind(answer))
		_chips.add_child(chip)
	if _tally != null:
		_tally.text = "%d · +%d" % [Game.my_answers.size(), Game.my_answers.size() * points]
	_answer_input.editable = not Game.answers_sent
	_done.disabled = Game.answers_sent or Game.my_answers.is_empty()
	_done.text = tr("Done ✓") if Game.answers_sent else tr("Done")


func _fill_role() -> void:
	_role_question.text = tr("The question is hidden from you") if Game.is_larper else Game.question
	_role_answer.text = Game.subject
	var length := Game.subject.length()
	_role_answer.add_theme_font_size_override("font_size", 96 if length <= 16 else 66 if length <= 32 else 48)
	if Game.is_larper:
		_role_kicker.text = tr("YOU ARE THE LARPER")
		_role_note.text = tr("Guess the question from what the others say. Blend in!")
	elif Game.accomplice_of != 0:
		_role_kicker.text = tr("YOU ARE THE ACCOMPLICE")
		_role_note.text = _cover_line()
	else:
		_role_kicker.text = tr("YOU ANSWERED")
		_role_note.text = tr("Defend it, and find the larper!")
	_write_notes()


## Le telephone (F) rappelle son role pendant le debat.
func _write_notes() -> void:
	var lines := PackedStringArray([tr("The question is hidden from you") if Game.is_larper else Game.question, Game.subject])
	if Game.accomplice_of != 0:
		lines.append(_cover_line())
	if not Game.my_answers.is_empty():
		lines.append(", ".join(Game.my_answers))
	Game.notes = "\n\n".join(lines)


func _cover_line() -> String:
	return tr("Cover for %s, who got your answer: %s") % [Net.player_name(Game.accomplice_of), Game.larper_topic]


func _fill_debate() -> void:
	if Game.notes.is_empty():
		_write_notes()  # revenu en plein debat, sans passer par l'annonce de son role
	_banner.text = tr("%s was voted out. Not the larper!") % Net.player_name(Game.voted_out) \
		if Game.voted_out != 0 else tr("Debate! Who's the larper?")
	_debate_question.text = tr("The question is hidden from you") if Game.is_larper else Game.question
	_debate_answer.text = Game.subject
	if Game.is_larper:
		_debate_role_kicker.text = tr("YOU ARE THE LARPER")
		_debate_note.text = tr("Guess the question from what the others say. Blend in!")
	elif Game.accomplice_of != 0:
		_debate_role_kicker.text = tr("YOU ARE THE ACCOMPLICE")
		_debate_note.text = _cover_line()
	else:
		_debate_role_kicker.text = tr("YOU ANSWERED")
		_debate_note.text = tr("Defend it, and find the larper!")
	_refresh_buzz()


func _refresh_buzz() -> void:
	if Game.phase != Game.Phase.DEBATE:
		return
	var buzzed := Net.local_id() in Game.buzzed
	# Buzzer vise : la pastille Buzz de TalkHud (touche, cloche) prend la place de celle-ci.
	_buzz_hint.get_parent().get_parent().get_parent().visible = buzzed or not _can_buzz
	_buzz_hint.text = tr("Buzzed! The clock runs faster") if buzzed \
		else tr("Buzz at your stand to speed up the clock")
