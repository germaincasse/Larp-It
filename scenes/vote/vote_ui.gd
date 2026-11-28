extends Control
## Ecran de vote. Chaque joueur attribue trois places aux autres exposes (pas le sien) :
## 1er, 2e, et le larpeur, qui compte comme le 3e. Un expose n'a qu'une place.
##
## Les places forment une file : cliquer une place deja prise ne fait perdre son choix a
## personne, ceux qui etaient la se decalent d'un cran (voir _assign). Le vote part quand
## le joueur valide, ou tout seul a la fin du chrono avec ce qui est coche.

## Places attribuees, dans l'ordre 1er, 2e..., la derniere etant celle du larpeur.
## 0 = place libre, sinon l'id du joueur.
var _slots: Array[int] = []
var _sent := false

@onready var _rows: VBoxContainer = %VoteRows
@onready var _timer: Label = %VoteTimer
@onready var _submit: Button = %SubmitButton
@onready var _progress: Label = %VoteProgress


func _ready() -> void:
	Game.phase_changed.connect(_on_phase_changed)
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
	if not _sent and Game.time_left < 0.7:
		_send()


func _on_phase_changed(phase: Game.Phase) -> void:
	if phase != Game.Phase.VOTE:
		return
	_sent = false
	_progress.text = ""
	var others: Array = Game.talks.filter(func(talk: Dictionary) -> bool: return int(talk["id"]) != Net.local_id())
	# Game.vote_picks places de classement, plus celle du larpeur.
	_slots.clear()
	_slots.resize(Game.vote_picks + 1)
	_slots.fill(0)
	var rows := _rows.get_children()
	for i in rows.size():
		var row := rows[i] as VoteRow
		if i < others.size():
			row.setup(int(others[i]["id"]), str(others[i]["subject"]), Game.vote_picks)
		else:
			row.visible = false
	_refresh()


func _on_rank_pressed(player_id: int, rank: int) -> void:
	Sfx.play("ui_click")
	_assign(player_id, rank)
	_refresh()


func _on_suspect_pressed(player_id: int) -> void:
	Sfx.play("ui_click")
	_assign(player_id, _suspect_slot())
	_refresh()


## La place du larpeur est la derniere de la file.
func _suspect_slot() -> int:
	return _slots.size() - 1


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
	var complete := not _slots.is_empty() and _slots[_suspect_slot()] != 0 and filled >= mini(_slots.size(), shown)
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
	Game.submit_vote(ranking, _slots[_suspect_slot()] if not _slots.is_empty() else 0)
	Sfx.play("vote_cast")
	_refresh()
