extends Control
## Ecran de vote. Chaque joueur classe les autres exposes (pas le sien) : 1er, 2e, 3e...,
## et designe le larpeur, qui compte comme la derniere place (Game.vote_picks places selon le
## nombre de joueurs). Le larpeur ne designe personne. Un expose n'a qu'une place.
##
## Les places forment une file : cliquer une place deja prise ne fait perdre son choix a
## personne, ceux qui etaient la se decalent d'un cran (voir _assign). Le vote part quand
## le joueur valide, ou tout seul a la fin du chrono avec ce qui est coche.

## Places attribuees, dans l'ordre 1er, 2e..., la derniere etant celle du larpeur.
## 0 = place libre, sinon l'id du joueur.
var _slots: Array[int] = []
var _sent := false
## Le larpeur ne designe personne (retour du test du 2026-12-06) : il n'a que des places.
var _has_suspect := true
## Mode Twitch : le chat designe le larpeur en tapant le numero d'un joueur (1, 2...), le
## dernier numero d'un spectateur compte. Compte par cette machine, pour l'affichage
## seulement : n'entre pas dans les points. "chaine/pseudo" -> index dans Game.talks.
var _chat_votes: Dictionary = {}

@onready var _rows: GridContainer = %VoteRows
@onready var _timer: Label = %VoteTimer
@onready var _submit: Button = %SubmitButton
@onready var _progress: Label = %VoteProgress
@onready var _stack: Control = $Center/Stack
@onready var _title: Label = $DebateTitle
@onready var _card_title: Label = $Center/Stack/Card/VBox/Header/Title
@onready var _center: Control = $Center
@onready var _chat_card: Control = %ChatCard
@onready var _chat_rows: HBoxContainer = %ChatVoteRows
@onready var _chat_total: Label = %ChatVoteTotal


func _ready() -> void:
	Game.phase_changed.connect(_on_phase_changed)
	Twitch.message_received.connect(_on_chat_message)
	Game.vote_progress_changed.connect(func(done: int, total: int) -> void:
		_progress.text = "%d / %d" % [done, total])
	_submit.pressed.connect(_send)
	for row: VoteRow in _rows.get_children():
		row.rank_pressed.connect(_on_rank_pressed)
		row.suspect_pressed.connect(_on_suspect_pressed)
	_on_phase_changed(Game.phase)


func _process(_delta: float) -> void:
	if Game.phase != Game.Phase.VOTE:
		return
	_timer.text = "%d s" % ceili(Game.time_left)
	# 8 joueurs + vote du chat : plus haut que l'ecran, on reduit le tout pour qu'il tienne.
	var fit := minf(1.0, (size.y - 40.0) / maxf(_stack.size.y, 1.0))
	_stack.pivot_offset = _stack.size / 2.0
	_stack.scale = Vector2(fit, fit)
	if not _sent and Game.time_left < 0.7:
		_send()


func _on_phase_changed(phase: Game.Phase) -> void:
	if phase != Game.Phase.VOTE:
		return
	_sent = false
	_progress.text = ""
	var others: Array = Game.talks.filter(func(talk: Dictionary) -> bool: return int(talk["id"]) != Net.local_id())
	# Game.vote_picks places de classement, plus celle du larpeur (sauf pour le larpeur).
	# Vote du mode complice : pas de classement, et le larpeur designe son complice.
	_has_suspect = not Game.is_larper or Game.debate
	var guess_accomplice := Game.debate and Game.is_larper
	_title.text = "Who's your accomplice?" if guess_accomplice else "Who's the larper?"
	# Mode complice : une ligne courte par joueur (ni sujet ni places), sur deux colonnes, la
	# question dans l'en-tete de la carte, et la carte remontee : rien ne deborde de l'ecran.
	_title.visible = not Game.debate
	_card_title.text = _title.text if Game.debate else "Vote"
	_rows.columns = 2 if Game.debate and others.size() > 3 else 1
	_center.anchor_top = 0.12 if Game.debate else 0.34
	_slots.clear()
	_slots.resize(Game.vote_picks + (1 if _has_suspect else 0))
	_slots.fill(0)
	var rows := _rows.get_children()
	for i in rows.size():
		var row := rows[i] as VoteRow
		if i < others.size():
			row.setup(int(others[i]["id"]), str(others[i]["subject"]), Game.vote_picks)
			row.set_suspect_visible(_has_suspect)
			row.set_suspect_text("Accomplice?" if guess_accomplice else "Larper?")
			row.size_flags_horizontal = Control.SIZE_EXPAND_FILL  # colonnes de meme largeur
		else:
			row.visible = false
	_refresh()
	_setup_chat_vote()


## Une case par expose (le joueur local compris : le chat n'est pas un joueur), numerotee.
func _setup_chat_vote() -> void:
	_chat_votes.clear()
	_chat_card.visible = Profile.twitch_mode
	for child in _chat_rows.get_children():
		_chat_rows.remove_child(child)
		child.queue_free()
	for talk: Dictionary in Game.talks:
		var label := Label.new()
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS  # long pseudo : la carte ne s'elargit pas
		label.add_theme_color_override("font_color", Net.player_color(int(talk["id"])))
		label.add_theme_font_size_override("font_size", 26)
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


func _on_rank_pressed(player_id: int, rank: int) -> void:
	Sfx.play("ui_click")
	_assign(player_id, rank)
	_refresh()


func _on_suspect_pressed(player_id: int) -> void:
	Sfx.play("ui_click")
	_assign(player_id, _suspect_slot())
	_refresh()


## La place du larpeur est la derniere de la file (hors file pour le larpeur lui-meme).
func _suspect_slot() -> int:
	return _slots.size() - 1 if _has_suspect else _slots.size()


## Donne la place `slot` a ce joueur. Celui qui l'occupait n'est pas efface : il se
## decale d'un cran, et pousse a son tour le suivant, jusqu'a la premiere place libre.
## Le decalage va vers la place que le joueur vient de quitter (s'il montait, les autres
## descendent, et inversement) ; s'il n'avait pas de place, tout le monde descend, et
## seul celui qui etait en bout de file perd la sienne.
func _assign(player_id: int, slot: int) -> void:
	if slot < 0 or slot >= _slots.size():
		return
	var from := _slots.find(player_id)
	if from == slot:
		return
	if from >= 0:
		_slots[from] = 0
	var step := -1 if (from >= 0 and from < slot) else 1
	var carried := player_id
	var index := slot
	while carried != 0 and index >= 0 and index < _slots.size():
		var occupant := _slots[index]
		_slots[index] = carried
		carried = occupant
		index += step


func _refresh() -> void:
	var shown := 0
	for row: VoteRow in _rows.get_children():
		if not row.visible:
			continue
		shown += 1
		var slot := _slots.find(row.player_id)
		row.show_choice(slot if slot < _suspect_slot() else -1, slot == _suspect_slot() and slot >= 0)
		row.set_locked(_sent)
	# Complet : le larpeur est designe, et toutes les places possibles sont donnees.
	var filled := _slots.filter(func(id: int) -> bool: return id != 0).size()
	var suspect_named := not _has_suspect or (not _slots.is_empty() and _slots[_suspect_slot()] != 0)
	var complete := not _slots.is_empty() and suspect_named and filled >= mini(_slots.size(), shown)
	_submit.disabled = _sent or not complete
	_submit.text = "Sent" if _sent else "Submit"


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
