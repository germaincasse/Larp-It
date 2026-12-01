class_name ScoreBoard
extends VBoxContainer
## Tableau des scores par source de points (Game.SCORE_PARTS), commun a la fin de manche et
## a la fin de partie. Les sources se devoilent une colonne apres l'autre, pour tous les
## joueurs a la fois : la case compte jusqu'a sa valeur et le total suit. Puis les lignes se
## reclassent. skip() montre tout de suite l'etat final (clic ou touche du joueur).
## Une colonne qui ne rapporte rien a personne n'est pas affichee.

signal finished

## Temps de comptage d'une colonne, et pause avant la suivante, en secondes.
@export var count_time: float = 0.6
@export var column_gap: float = 0.2
## Decalage entre l'apparition de deux lignes, en secondes.
@export var row_stagger: float = 0.05
## Un tick de compteur au plus toutes les TICK_MSEC ms, quel que soit le nombre de lignes
## qui comptent en meme temps : un bip par image ferait une rafale.
const TICK_MSEC := 85

var _tween: Tween
var _rows_used: Array[ScoreRow] = []
var _shown_parts: Array[String] = []
var _ordinal: Callable
var _last_tick := 0
var _landed_count := 0

@onready var _header: HBoxContainer = %Header
@onready var _header_cells: HBoxContainer = %Cells
@onready var _rank_space: Control = %RankSpace
@onready var _multiplier: Control = %Multiplier
@onready var _multiplier_value: Label = %Value
@onready var _rows: VBoxContainer = %Rows


## `entries` : [{ "id", "start", "parts" }] dans l'ordre de depart des lignes. `ordinal` :
## si valide, place -> texte ("1st"...) affiche devant chaque ligne une fois reclassee.
func setup(entries: Array, multiplier: int = 1, ordinal: Callable = Callable()) -> void:
	stop()
	_ordinal = ordinal
	_shown_parts.clear()
	for part: String in Game.SCORE_PARTS:
		if entries.any(func(entry: Dictionary) -> bool: return int(entry["parts"].get(part, 0)) != 0):
			_shown_parts.append(part)
	_rows_used.clear()
	var rows := _rows.get_children()
	for i in rows.size():
		var row := rows[i] as ScoreRow
		row.modulate.a = 1.0
		if i < entries.size():
			var entry: Dictionary = entries[i]
			row.setup(int(entry["id"]), int(entry["start"]), entry["parts"])
			row.show_parts(_shown_parts)
			row.show_rank(ordinal.is_valid())
			_rows_used.append(row)
		else:
			row.visible = false
	for part: String in Game.SCORE_PARTS:
		var head := _header_cells.get_node_or_null(NodePath(part.capitalize())) as Control
		if head != null:
			head.visible = part in _shown_parts
			head.modulate.a = 1.0
	_rank_space.visible = _ordinal.is_valid()
	_multiplier.visible = multiplier > 1
	_multiplier_value.text = "x%d" % multiplier
	_landed_count = 0


## Lance le devoilement. `speed` > 1 l'accelere (fin de manche raccourcie).
func play(speed: float = 1.0) -> void:
	stop()
	_tween = create_tween()
	_tween.set_speed_scale(speed)
	# Les lignes arrivent en cascade, les en-tetes des colonnes restent en attente (grises).
	for head: Control in _header_cells.get_children():
		head.modulate.a = 0.25
	for i in _rows_used.size():
		var row := _rows_used[i]
		row.modulate.a = 0.0
		_tween.parallel().tween_property(row, "modulate:a", 1.0, 0.25).set_delay(i * row_stagger)
	_tween.tween_interval(0.25)
	for column in _shown_parts.size():
		var part := _shown_parts[column]
		_tween.tween_callback(_open_column.bind(part))
		for row in _rows_used:
			if row.value_of(part) != 0:
				_tween.parallel().tween_method(_count.bind(row, part, column), 0.0, 1.0, count_time) \
					.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_tween.tween_callback(_land_column.bind(part, true))
		_tween.tween_interval(column_gap)
	_tween.tween_callback(_reorder.bind(true))
	_tween.tween_interval(0.5)
	_tween.tween_callback(finished.emit)


## Vrai pour un clic ou une touche qui doit accelerer les ecrans de resultats. Echap, Tab
## (classement) et les touches de modification gardent leur role ; un clic sur un des
## `buttons` aussi.
static func is_skip_input(event: InputEvent, buttons: Array) -> bool:
	var key := event as InputEventKey
	if key != null:
		return key.pressed and not key.echo and not event.is_action(&"leaderboard") \
			and key.keycode not in [KEY_ESCAPE, KEY_TAB, KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return false
	for button: Control in buttons:
		if button.is_visible_in_tree() and button.get_global_rect().has_point(click.position):
			return false
	return true


func is_playing() -> bool:
	return _tween != null and _tween.is_running()


## Etat final tout de suite, sans son : toutes les colonnes remplies, lignes reclassees.
func skip() -> void:
	if not is_playing():
		return
	stop()
	for head: Control in _header_cells.get_children():
		head.modulate.a = 1.0
	for row in _rows_used:
		row.modulate.a = 1.0
	while _landed_count < _shown_parts.size():
		_land_column(_shown_parts[_landed_count], false)
	_reorder(false)
	finished.emit()


func stop() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null


func _open_column(part: String) -> void:
	var head := _header_cells.get_node_or_null(NodePath(part.capitalize())) as Control
	if head == null:
		return
	head.modulate.a = 1.0
	ScoreRow.pop(head, 1.25)


func _count(progress: float, row: ScoreRow, part: String, column: int) -> void:
	row.count(progress, part)
	var now := Time.get_ticks_msec()
	if progress < 1.0 and now - _last_tick >= TICK_MSEC:
		_last_tick = now
		# Chaque colonne un peu plus aigue : on sent la manche monter.
		Sfx.play("score_tick", -9.0, 1.0 + 0.07 * column)


func _land_column(part: String, animate: bool) -> void:
	_landed_count += 1
	for row in _rows_used:
		row.land(part, animate)


## Classe les lignes par total final. Une ligne qui change de place glisse de l'ancienne a la
## nouvelle (apres le tri du conteneur, voir _slide).
func _reorder(animate: bool) -> void:
	var before: Dictionary = {}
	for row in _rows_used:
		before[row] = row.position.y
	var sorted := _rows_used.duplicate()
	sorted.sort_custom(func(a: ScoreRow, b: ScoreRow) -> bool: return a.final_total() > b.final_total())
	var moved := false
	for i in sorted.size():
		var row := sorted[i] as ScoreRow
		if row.get_index() != i:
			moved = true
		_rows.move_child(row, i)
		if _ordinal.is_valid():
			row.set_rank(str(_ordinal.call(i + 1)))
	_rows_used.assign(sorted)
	if animate:
		if moved:
			_slide.call_deferred(before)
		Sfx.play("popup", -10.0)


## Appele apres le tri du conteneur (queue_sort passe en differe avant nous).
func _slide(before: Dictionary) -> void:
	for row in _rows_used:
		var target := row.position.y
		var from: float = before.get(row, target)
		if is_equal_approx(from, target):
			continue
		row.position.y = from
		var tween := row.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(row, "position:y", target, 0.45)
