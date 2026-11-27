extends Control
## Ecran de vote. Chaque joueur classe les meilleurs exposes (pas le sien) et
## designe celui qu'il pense etre le larpeur. Le vote part quand il valide,
## ou tout seul a la fin du chrono avec ce qui est coche.

var _ranks: Dictionary = {}  ## place (0 = premier) -> id du joueur
var _suspect := 0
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
	_ranks.clear()
	_suspect = 0
	_sent = false
	_progress.text = ""
	var others: Array = Game.talks.filter(func(talk: Dictionary) -> bool: return int(talk["id"]) != Net.local_id())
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
	var already_here: bool = _ranks.get(rank, 0) == player_id
	# Un expose n'occupe qu'une place a la fois.
	for other_rank: int in _ranks.keys():
		if _ranks[other_rank] == player_id:
			_ranks.erase(other_rank)
	if not already_here:
		_ranks[rank] = player_id
	_refresh()


func _on_suspect_pressed(player_id: int) -> void:
	Sfx.play("ui_click")
	_suspect = 0 if _suspect == player_id else player_id
	_refresh()


func _refresh() -> void:
	var shown := 0
	for row: VoteRow in _rows.get_children():
		if not row.visible:
			continue
		shown += 1
		var rank := -1
		for candidate: int in _ranks:
			if _ranks[candidate] == row.player_id:
				rank = candidate
		row.show_choice(rank, row.player_id == _suspect)
		row.set_locked(_sent)
	var complete := _ranks.size() >= mini(Game.vote_picks, shown) and _suspect != 0
	_submit.disabled = _sent or not complete
	_submit.text = "Sent" if _sent else "Submit"


func _send() -> void:
	if _sent:
		return
	_sent = true
	var ranking: Array = []
	for rank in Game.vote_picks:
		if _ranks.has(rank):
			ranking.append(_ranks[rank])
	Game.submit_vote(ranking, _suspect)
	Sfx.play("vote_cast")
	_refresh()
