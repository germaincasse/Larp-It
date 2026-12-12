extends Control
## Ecran de vote, fenetre "Larp Poll" (maquettes BC-Vote, B-Vote). Chaque joueur classe les
## autres exposes (pas le sien) : 1er, 2e, 3e, et designe le larpeur, qui compte comme la
## derniere place (Game.vote_picks places selon le nombre de joueurs). Le larpeur ne designe
## personne. Un expose n'a qu'une place. Vote du mode complice (Game.debate) : une carte par
## joueur et un bouton Accuse, sans classement.
##
## Les places forment une file : cliquer une place deja prise ne fait perdre son choix a
## personne, ceux qui etaient la se decalent d'un cran (voir _assign). Le vote part quand
## le joueur valide, ou tout seul a la fin du chrono avec ce qui est coche.

const ORDINALS: Array[String] = ["1st", "2nd", "3rd"]

## Places attribuees, dans l'ordre 1er, 2e..., la derniere etant celle du larpeur.
## 0 = place libre, sinon l'id du joueur.
var _slots: Array[int] = []
var _sent := false
## Le larpeur ne designe personne (retour du test du 2026-12-06) : il n'a que des places.
var _has_suspect := true
var _guess_accomplice := false
## Mode Twitch : le chat designe le larpeur en tapant le numero d'un joueur (1, 2...), le
## dernier numero d'un spectateur compte. Compte par cette machine, pour l'affichage
## seulement : n'entre pas dans les points. "chaine/pseudo" -> index dans Game.talks.
var _chat_votes: Dictionary = {}

## Fenetre et carte du chat, l'une sous l'autre, reduites ensemble si l'ecran est trop petit.
var _stack: VBoxContainer
var _window: OfficeWindow
var _heading: Label
var _hint: Label
var _content: VBoxContainer  ## tableau ou cartes, refait a chaque vote
var _status: Label
var _submit: Button
## Une entree par expose : { "id", "panel", "ranks": Array[Button], "suspect": Button }.
var _rows: Array[Dictionary] = []
var _chat_card: PanelContainer
var _chat_rows: HBoxContainer
var _chat_total: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = Office.theme()
	_build()
	Game.phase_changed.connect(_on_phase_changed)
	Twitch.message_received.connect(_on_chat_message)
	Game.player_returned.connect(_on_player_returned)
	_on_phase_changed(Game.phase)


func _build() -> void:
	_stack = Office.vbox(18)
	_stack.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_stack.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_stack.offset_top = 180
	add_child(_stack)
	_window = OfficeWindow.new("Larp Poll", Office.RED, false, preload("res://assets/icons/lucide/clipboard-list.svg"))
	_stack.add_child(_window)
	var pad := Office.margin(30, 21, 30, 21)
	_window.body.add_child(pad)
	var column := Office.vbox(15)
	pad.add_child(column)
	var head := Office.hbox(21)
	_heading = Office.label("", 30, 700)
	_heading.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(_heading)
	_hint = Office.label("", 20, 400, Office.MUTED)
	_hint.size_flags_vertical = Control.SIZE_SHRINK_END
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_hint)
	column.add_child(head)
	_content = Office.vbox(6)
	column.add_child(_content)

	var foot := _window.footer()
	_status = Office.label("", 20, 400, Office.MUTED)
	_status.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(_status)
	_submit = Office.button("Submit vote", "Primary")
	_submit.custom_minimum_size = Vector2(240, 66)
	_submit.add_theme_font_size_override("font_size", 22)
	_submit.pressed.connect(_send)
	foot.add_child(_submit)

	# Mode Twitch : ce que vote le chat, sous la fenetre.
	var style := Office.floating()
	style.content_margin_left = 30
	style.content_margin_right = 30
	style.content_margin_top = 15
	style.content_margin_bottom = 18
	_chat_card = Office.panel(style)
	_stack.add_child(_chat_card)
	var chat := Office.vbox(9)
	_chat_card.add_child(chat)
	var chat_head := Office.hbox(15)
	var chat_title := Office.caption("Chat vote: type a number", Office.TWITCH, 16)
	chat_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_head.add_child(chat_title)
	_chat_total = Office.label("", 18, 600, Office.MUTED)
	_chat_total.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	chat_head.add_child(_chat_total)
	chat.add_child(chat_head)
	_chat_rows = Office.hbox(12)
	chat.add_child(_chat_rows)


func _process(_delta: float) -> void:
	if Game.phase != Game.Phase.VOTE:
		return
	# 8 joueurs + vote du chat : plus haut que l'ecran, on reduit le tout pour qu'il tienne.
	var fit := minf(1.0, (size.y - _stack.offset_top - 120.0) / maxf(_stack.size.y, 1.0))
	_stack.pivot_offset = Vector2(_stack.size.x / 2.0, 0.0)
	_stack.scale = Vector2(fit, fit)
	if not _sent and Game.time_left < 0.7:
		_send()


func _on_phase_changed(phase: Game.Phase) -> void:
	if phase != Game.Phase.VOTE:
		return
	_sent = false
	# Game.vote_picks places de classement, plus celle du larpeur (sauf pour le larpeur).
	# Vote du mode complice : pas de classement, et le larpeur designe son complice.
	_has_suspect = not Game.is_larper or Game.debate
	_guess_accomplice = Game.debate and Game.is_larper
	_slots.clear()
	_slots.resize(Game.vote_picks + (1 if _has_suspect else 0))
	_slots.fill(0)
	_chat_votes.clear()
	_fill_rows()


## Un joueur deconnecte est revenu avec un nouvel id : les choix deja faits le suivent, et il
## retrouve sa ligne s'il n'etait pas la au debut du vote.
func _on_player_returned(old_id: int, new_id: int) -> void:
	if Game.phase != Game.Phase.VOTE:
		return
	for i in _slots.size():
		if _slots[i] == old_id:
			_slots[i] = new_id
	await Net.players_changed  # son nom et sa couleur arrivent juste apres
	if is_inside_tree() and Game.phase == Game.Phase.VOTE:
		_fill_rows()


## Une ligne (ou une carte) par expose des autres, puis le vote du chat.
func _fill_rows() -> void:
	var others: Array = Game.talks.filter(func(talk: Dictionary) -> bool: return int(talk["id"]) != Net.local_id())
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	_rows.clear()
	if Game.debate:
		_build_cards(others)
	else:
		_build_table(others)
	_refresh()
	_setup_chat_vote()


# --- Mode classique : tableau des places -----------------------------------------

func _build_table(others: Array) -> void:
	_window.title_label.text = tr("Larp Poll — rank the talks")
	_window.custom_minimum_size.x = 1500
	_heading.text = tr("Best talk first, and who was larping?") if _has_suspect else tr("Best talk first")
	_hint.text = tr("Clicking a taken place pushes the others down one.")
	var head := Office.hbox(9)
	var talk := Office.caption("Talk", Office.MUTED, 16)
	talk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	talk.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(talk)
	for rank in Game.vote_picks:
		head.add_child(_column_head(ORDINALS[rank], "+%d" % Game.rules.rank_points[rank], 93))
	if _has_suspect:
		head.add_child(_column_head("Larper?", tr("+%d if right") % Game.rules.found_larper_points, 174))
	var head_pad := Office.margin(12, 0, 12, 0)
	head_pad.add_child(head)
	_content.add_child(head_pad)
	for talk_data: Dictionary in others:
		var id := int(talk_data["id"])
		var panel := Office.panel(Office.box(Color("FAFAFB"), 12, Office.RULE_LIGHT, 2, Vector2(12, 0)))
		panel.custom_minimum_size.y = 63
		var row := Office.hbox(9)
		panel.add_child(row)
		var who := Office.hbox(15)
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var dot := Office.dot(Net.player_color(id), 33)
		PlayerPicture.put(dot, id)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		who.add_child(dot)
		var nick := Office.label(Net.player_name(id), 22, 600)
		nick.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		nick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		who.add_child(nick)
		var subject := Office.label("· " + str(talk_data["subject"]), 20, 400, Office.MUTED)
		subject.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		subject.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		subject.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		subject.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		subject.custom_minimum_size.x = 40
		subject.visible = not str(talk_data["subject"]).is_empty()
		who.add_child(subject)
		var drawing := Whiteboard.thumbnail(id, 72.0)
		if drawing != null:
			who.add_child(drawing)
		row.add_child(who)
		var ranks: Array[Button] = []
		for rank in Game.vote_picks:
			var button := _choice_button(ORDINALS[rank], 93, false)
			button.pressed.connect(func() -> void:
				Sfx.play("ui_click")
				_assign(id, rank)
				_refresh())
			row.add_child(button)
			ranks.append(button)
		var suspect := _choice_button("", 174, true)
		suspect.visible = _has_suspect
		suspect.pressed.connect(_on_suspect_pressed.bind(id))
		row.add_child(suspect)
		_content.add_child(panel)
		_rows.append({"id": id, "panel": panel, "ranks": ranks, "suspect": suspect})


func _column_head(text: String, points: String, width: int) -> Control:
	var column := Office.vbox(0)
	column.custom_minimum_size.x = width
	var title := Office.caption(text, Office.MUTED, 16)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var value := Office.label(points, 16, 500, Office.GREEN_TEXT)
	value.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(value)
	return column


## Bouton de place (vert enfonce) ou d'accusation (rouge enfonce).
func _choice_button(text: String, width: int, accuse: bool) -> Button:
	var button := Office.button(text)
	button.toggle_mode = true
	button.custom_minimum_size = Vector2(width, 48)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 19)
	var normal := Office.box(Office.WHITE, 9, Office.RED_LINE if accuse else Office.RULE, 2)
	var pressed := Office.box(Office.RED if accuse else Office.GREEN, 9, Office.RED if accuse else Office.GREEN, 2)
	for state in ["normal", "hover", "disabled"]:
		button.add_theme_stylebox_override(state, normal)
	for state in ["pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, pressed)
	var text_color := Office.RED_TEXT if accuse else Office.INK
	var on_color := Office.WHITE if accuse else Office.GREEN_INK
	button.add_theme_color_override("font_color", text_color)
	button.add_theme_color_override("font_hover_color", text_color)
	button.add_theme_color_override("font_pressed_color", on_color)
	button.add_theme_color_override("font_hover_pressed_color", on_color)
	button.add_theme_color_override("font_disabled_color", Office.SUBTLE)
	return button


# --- Mode complice : une carte par joueur ----------------------------------------

func _build_cards(others: Array) -> void:
	_window.title_label.text = tr("Larp Poll")
	_window.custom_minimum_size.x = 1050
	_heading.text = tr("Who's your accomplice?") if _guess_accomplice else tr("Who's the larper?")
	_hint.text = ""
	var compact := others.size() > 4
	var grid := GridContainer.new()
	grid.columns = 4 if compact else maxi(others.size(), 2)
	grid.add_theme_constant_override("h_separation", 15)
	grid.add_theme_constant_override("v_separation", 15)
	_content.add_child(grid)
	var note := Office.label("Most votes is out for the round. Under each name: their answer in the debate.", 20, 400, Office.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(note)
	_content.move_child(note, 0)
	for talk_data: Dictionary in others:
		var id := int(talk_data["id"])
		var card := Office.panel(Office.box(Office.WHITE, 15, Office.RULE, 2, Vector2(15, 15)))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size.y = 165 if compact else 300
		var inside := Office.vbox(12)
		inside.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(inside)
		var top: BoxContainer = Office.hbox(12) if compact else Office.vbox(12)
		if not compact:
			top.alignment = BoxContainer.ALIGNMENT_CENTER
		var avatar := Office.dot(Net.player_color(id), 51 if compact else 90)
		PlayerPicture.put(avatar, id)
		avatar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(avatar)
		var texts := Office.vbox(3)
		texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var nick := Office.label(Net.player_name(id), 22 if compact else 25, 700)
		nick.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		nick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nick.custom_minimum_size.x = 60
		nick.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if compact else HORIZONTAL_ALIGNMENT_CENTER
		texts.add_child(nick)
		var said := str(talk_data["subject"])
		if not said.is_empty():
			var answer := Office.label(tr("said “%s”") % said, 17, 400, Office.MUTED)
			answer.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			answer.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			answer.custom_minimum_size.x = 60
			answer.horizontal_alignment = nick.horizontal_alignment
			texts.add_child(answer)
		top.add_child(texts)
		inside.add_child(top)
		var accuse := _choice_button("", 0, true)
		accuse.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		accuse.custom_minimum_size.y = 63 if not compact else 57
		accuse.pressed.connect(_on_suspect_pressed.bind(id))
		inside.add_child(accuse)
		grid.add_child(card)
		var no_ranks: Array[Button] = []
		_rows.append({"id": id, "panel": card, "ranks": no_ranks, "suspect": accuse})
	if compact:
		var self_cell := Office.label("You can't vote for yourself", 19, 400, Office.GREY)
		self_cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		self_cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		self_cell.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		self_cell.add_theme_stylebox_override("normal", Office.box(Color.TRANSPARENT, 15, Office.SWITCH_OFF, 2, Vector2(12, 12)))
		self_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(self_cell)


# --- Vote du chat (mode Twitch) ----------------------------------------------------

## Une case par expose (le joueur local compris : le chat n'est pas un joueur), numerotee.
func _setup_chat_vote() -> void:
	_chat_card.visible = Profile.twitch_mode
	for child in _chat_rows.get_children():
		_chat_rows.remove_child(child)
		child.queue_free()
	for talk: Dictionary in Game.talks:
		var label := Office.label("", 22, 600, Net.player_text_color(int(talk["id"])))
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS  # long pseudo : la carte ne s'elargit pas
		label.custom_minimum_size.x = 60
		_chat_rows.add_child(label)
	_refresh_chat()


func _on_chat_message(author: String, text: String, _color: Color, _emotes: Dictionary, channel: String) -> void:
	if Game.phase != Game.Phase.VOTE or not _chat_card.visible:
		return
	var number := text.strip_edges()
	if not number.is_valid_int():
		return
	var index := number.to_int() - 1
	if index < 0 or index >= Game.talks.size():
		return
	_chat_votes[channel + "/" + author] = index
	_refresh_chat()


func _refresh_chat() -> void:
	var counts: Array[int] = []
	counts.resize(Game.talks.size())
	counts.fill(0)
	for index: int in _chat_votes.values():
		counts[index] += 1
	var total := _chat_votes.size()
	_chat_total.text = tr("%d votes") % total
	var labels := _chat_rows.get_children()
	for i in mini(labels.size(), counts.size()):
		(labels[i] as Label).text = "%d · %s\n%d%%" % [i + 1, Net.player_name(int(Game.talks[i]["id"])),
			roundi(100.0 * counts[i] / maxi(total, 1))]


# --- Choix -----------------------------------------------------------------------

func _on_suspect_pressed(player_id: int) -> void:
	Sfx.play("ui_click")
	# Deuxieme clic sur l'accuse : on retire l'accusation.
	if _has_suspect and _slots[_suspect_slot()] == player_id:
		_slots[_suspect_slot()] = 0
	else:
		_assign(player_id, _suspect_slot())
	_refresh()


## La place du larpeur, apres celles du classement (hors de _slots pour le larpeur lui-meme).
func _suspect_slot() -> int:
	return _slots.size() - 1 if _has_suspect else _slots.size()


## Donne la place `slot` a ce joueur. Celui qui l'occupait n'est pas efface : il se
## decale d'un cran, et pousse a son tour le suivant, jusqu'a la premiere place libre.
## Le decalage va vers la place que le joueur vient de quitter (s'il montait, les autres
## descendent, et inversement) ; s'il n'avait pas de place, tout le monde descend, et
## seul celui qui etait en bout de file perd la sienne. L'accusation est hors de la file :
## un decalage du classement n'accuse personne, et changer d'accuse ne reclasse personne.
func _assign(player_id: int, slot: int) -> void:
	if slot < 0 or slot >= _slots.size():
		return
	var from := _slots.find(player_id)
	if from == slot:
		return
	if from >= 0:
		_slots[from] = 0
	if slot == _suspect_slot():
		_slots[slot] = player_id
		return
	var step := -1 if (from >= 0 and from < slot) else 1
	var carried := player_id
	var index := slot
	while carried != 0 and index >= 0 and index < _suspect_slot():
		var occupant := _slots[index]
		_slots[index] = carried
		carried = occupant
		index += step


func _refresh() -> void:
	var suspect_word := "Accomplice" if _guess_accomplice else "Larper"
	for row in _rows:
		var id: int = row.id
		var slot := _slots.find(id)
		var rank := slot if slot < _suspect_slot() else -1
		var accused := slot == _suspect_slot() and slot >= 0
		var ranks: Array[Button] = row.ranks
		for i in ranks.size():
			ranks[i].set_pressed_no_signal(i == rank)
			ranks[i].disabled = _sent
			# Place deja donnee a un autre expose : grisee (on peut la prendre quand meme).
			var taken := _slots[i] != 0 and i != rank
			ranks[i].add_theme_color_override("font_color", Office.SUBTLE if taken else Office.INK)
		var suspect: Button = row.suspect
		suspect.set_pressed_no_signal(accused)
		suspect.disabled = _sent
		if Game.debate:
			suspect.text = tr("Accused") if accused else tr("Accuse")
		else:
			suspect.text = tr(suspect_word + ("!" if accused else "?"))
		var bg := Office.RED_SOFT if accused else Office.WHITE if rank >= 0 or Game.debate else Color("FAFAFB")
		var line := Office.RED if accused and Game.debate else Office.RED_LINE if accused else Office.RULE if Game.debate else Office.RULE_LIGHT
		(row.panel as PanelContainer).add_theme_stylebox_override("panel",
			Office.box(bg, 15 if Game.debate else 12, line, 2, Vector2(15, 15) if Game.debate else Vector2(12, 0)))
	# Complet : le larpeur est designe, et toutes les places possibles sont donnees.
	var ranked := 0
	for slot in _suspect_slot():
		if _slots[slot] != 0:
			ranked += 1
	var needed := mini(_suspect_slot(), _rows.size() - (1 if _has_suspect else 0))
	var suspect_id := _slots[_suspect_slot()] if _has_suspect and not _slots.is_empty() else 0
	var complete := not _slots.is_empty() and (not _has_suspect or suspect_id != 0) and ranked >= needed
	_submit.disabled = _sent or not complete
	_submit.text = tr("Vote sent ✓") if _sent else tr("Submit vote")
	_submit.theme_type_variation = &"Danger" if Game.debate else &"Primary"
	if _sent:
		_status.text = tr("Vote sent.")
	elif Game.debate:
		_status.text = tr("You accuse %s.") % Net.player_name(suspect_id) if suspect_id != 0 \
			else tr("Pick one colleague. You can't vote for yourself.")
	elif complete:
		_status.text = tr("All set. The talk you call the larper counts as last place.") if _has_suspect else tr("All set.")
	else:
		var missing := maxi(needed - ranked, 0)
		var parts := PackedStringArray()
		if missing > 0:
			parts.append(tr("Rank %d more") % missing)
		if _has_suspect and suspect_id == 0:
			parts.append(tr("pick a larper"))
		var line := ", ".join(parts)
		_status.text = line.left(1).to_upper() + line.substr(1) + ". " + tr("Sent as is when time runs out.")


func _send() -> void:
	if _sent:
		return
	_sent = true
	var ranking: Array = []
	for slot in _suspect_slot():
		if _slots[slot] != 0:
			ranking.append(_slots[slot])
	Game.submit_vote(ranking, _slots[_suspect_slot()] if _has_suspect and not _slots.is_empty() else 0)
	Sfx.play("vote_cast")
	_refresh()
