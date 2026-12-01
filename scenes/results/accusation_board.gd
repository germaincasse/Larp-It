class_name AccusationBoard
extends GridContainer
## "Qui pense quoi" sous le larpeur revele : une pastille par votant (le larpeur exclu), qui
## arrive en cascade, puis son verdict (juste, faux, personne). verdict_shown previent
## l'ecran a chaque verdict, pour faire reagir le portrait du larpeur.

signal verdict_shown(verdict: AvatarDot.Mark)
signal finished

## Temps entre deux pastilles, et entre une pastille et son verdict, en secondes.
@export var stagger: float = 0.32
@export var verdict_delay: float = 0.22

var _pills: Array[AccusationPill] = []
var _tween: Tween


## `suspect_votes` : id du votant -> id designe (Game.results["suspect_votes"]). Les joueurs
## partis sont ignores.
func setup(larper: int, suspect_votes: Dictionary) -> void:
	stop()
	_pills.clear()
	var voters: Array[int] = []
	for voter: int in suspect_votes:
		if voter != larper and Net.players.has(voter):
			voters.append(voter)
	voters.sort()
	var pills := get_children()
	for i in pills.size():
		var pill := pills[i] as AccusationPill
		if i < voters.size():
			pill.setup(voters[i], int(suspect_votes[voters[i]]), larper)
			_pills.append(pill)
		else:
			pill.visible = false
	# Une seule pastille : une colonne, centree.
	columns = 2 if _pills.size() > 1 else 1


func count(verdict: AvatarDot.Mark) -> int:
	return _pills.filter(func(pill: AccusationPill) -> bool: return pill.verdict == verdict).size()


## Etat avant la cascade : rien n'est encore visible.
func conceal() -> void:
	stop()
	for pill in _pills:
		pill.modulate.a = 0.0
		pill.hide_verdict()


func play(speed: float = 1.0) -> void:
	conceal()
	_tween = create_tween()
	_tween.set_speed_scale(speed)
	for i in _pills.size():
		var pill := _pills[i]
		_tween.tween_callback(_pop_in.bind(pill))
		_tween.tween_property(pill, "modulate:a", 1.0, 0.18)
		_tween.tween_interval(verdict_delay)
		_tween.tween_callback(_reveal.bind(pill, true))
		_tween.tween_interval(maxf(stagger - verdict_delay, 0.05))
	_tween.tween_interval(0.3)
	_tween.tween_callback(finished.emit)


func is_playing() -> bool:
	return _tween != null and _tween.is_running()


func skip() -> void:
	if not is_playing():
		return
	stop()
	for pill in _pills:
		pill.modulate.a = 1.0
		pill.scale = Vector2.ONE
		pill.show_verdict(false)
	finished.emit()


func stop() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null


func _pop_in(pill: AccusationPill) -> void:
	pill.pivot_offset = pill.size / 2.0
	var tween := pill.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(pill, "scale", Vector2.ONE, 0.3).from(Vector2.ONE * 0.8)


func _reveal(pill: AccusationPill, animate: bool) -> void:
	pill.show_verdict(animate)
	verdict_shown.emit(pill.verdict)
