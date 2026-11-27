extends Control
## Revelation de fin de manche, en trois temps :
##   1. les exposes preferes du public, avec les points gagnes ;
##   2. roulement de tambour, puis le nom du larpeur et qui l'a demasque ;
##   3. le classement general.
## L'hote peut passer a la suite avec "Continuer", sinon ca avance tout seul.

## Duree de chaque temps quand la phase dure au moins `full_pace_time` secondes.
@export var talks_time: float = 7.0
@export var drumroll_time: float = 3.0
@export var reveal_time: float = 7.0
## En dessous de cette duree de phase, la revelation est acceleree d'autant.
@export var full_pace_time: float = 40.0

var _sequence: Tween

@onready var _title: Label = %ResultsTitle
@onready var _talk_rows: VBoxContainer = %TalkRows
@onready var _reveal: VBoxContainer = %Reveal
@onready var _larper_name: Label = %LarperName
@onready var _larper_subject: Label = %LarperSubject
@onready var _finders: Label = %FindersLabel
@onready var _score_rows: VBoxContainer = %ScoreRows
@onready var _countdown: Label = %ResultsCountdown
@onready var _continue: Button = %ContinueButton


func _ready() -> void:
	Game.phase_changed.connect(_on_phase_changed)
	_continue.pressed.connect(Game.host_continue)
	_on_phase_changed(Game.phase)


func _process(_delta: float) -> void:
	if Game.phase == Game.Phase.RESULTS:
		_countdown.text = "%d s" % ceili(Game.time_left)


func _on_phase_changed(phase: Game.Phase) -> void:
	if _sequence != null:
		_sequence.kill()
	if phase != Game.Phase.RESULTS or Game.results.is_empty():
		return
	_continue.visible = Net.is_host()
	_fill_talks()
	_fill_reveal()
	_fill_scores()
	_show_step(0)
	var pace := clampf(Game.time_left / full_pace_time, 0.2, 1.0)
	_sequence = create_tween()
	_sequence.tween_interval(talks_time * pace)
	_sequence.tween_callback(_show_step.bind(1))
	_sequence.tween_interval(drumroll_time * pace)
	_sequence.tween_callback(_show_step.bind(2))
	_sequence.tween_interval(reveal_time * pace)
	_sequence.tween_callback(_show_step.bind(3))


## 0 : exposes, 1 : suspense, 2 : larpeur revele, 3 : classement.
func _show_step(step: int) -> void:
	_talk_rows.visible = step == 0
	_reveal.visible = step == 1 or step == 2
	_score_rows.visible = step == 3
	_larper_name.visible = step == 2
	_larper_subject.visible = step == 2
	_finders.visible = step == 2
	match step:
		0:
			_title.text = "Best talks"
		1:
			_title.text = "The larper was..."
			Sfx.play("drumroll")
		2:
			Sfx.play("reveal_sting")
		3:
			_title.text = "Scores"
			Sfx.play("score_tick")


func _fill_talks() -> void:
	var points: Dictionary = Game.results.get("talk_points", {})
	var subjects: Dictionary = Game.results.get("subjects", {})
	var ids := Net.player_ids().filter(func(id: int) -> bool: return points.has(id))
	ids.sort_custom(func(a: int, b: int) -> bool: return int(points[a]) > int(points[b]))
	_fill_rows(_talk_rows, ids, func(id: int) -> Array:
		return [str(subjects.get(id, "")), "+%d" % int(points[id])])


func _fill_reveal() -> void:
	var larper := int(Game.results.get("larper", 0))
	var subjects: Dictionary = Game.results.get("subjects", {})
	_larper_name.text = Net.player_name(larper)
	_larper_name.add_theme_color_override("font_color", Net.player_color(larper))
	_larper_subject.text = str(subjects.get(larper, ""))
	var names: PackedStringArray = []
	for finder: int in Game.results.get("finders", []):
		names.append(Net.player_name(finder))
	if names.is_empty():
		_finders.text = "Nobody caught the larper"
	else:
		_finders.text = tr("Caught by %s") % ", ".join(names)


func _fill_scores() -> void:
	var gains: Dictionary = Game.results.get("gains", {})
	_fill_rows(_score_rows, Game.ranking(), func(id: int) -> Array:
		return ["+%d" % int(gains.get(id, 0)), str(Game.score_of(id))])


## Remplit des PlayerRow deja presentes dans la scene. `describe` renvoie [mention, valeur].
func _fill_rows(container: VBoxContainer, ids: Array[int], describe: Callable) -> void:
	var rows := container.get_children()
	for i in rows.size():
		var row := rows[i] as PlayerRow
		if i < ids.size():
			var texts: Array = describe.call(ids[i])
			row.set_player(ids[i], str(texts[0]), str(texts[1]))
		else:
			row.visible = false
