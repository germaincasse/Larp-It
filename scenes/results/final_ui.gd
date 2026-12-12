extends Control
## Fin de partie, en trois temps :
##   0. le larpeur de chaque manche (LarperChip), et qui l'avait demasque ;
##   1. les etoiles bonus (BonusStars, Game.bonuses), une par une ;
##   2. le podium, puis les dessins et les stats de la partie (EndingScreen). On y reste ; le
##      bouton Scores montre les points de toute la partie par source (ScoreBoard, etoiles comprises).
## Un clic ou une touche termine l'animation en cours, ou passe au temps suivant (sauf le podium).
## Le joueur local gagne Cosmetics.PLAY_XP plus son score : Game la donne a la reception
## de FINAL (Game.last_reward), cet ecran ne fait que l'afficher.

## Temps entre deux etoiles revelees, et pause apres la derniere, en secondes.
const BONUS_DELAY := 1.6
## Marge gardee autour de la carte quand elle doit retrecir pour tenir a l'ecran, en pixels.
const FIT_MARGIN := 40.0

enum Step { LARPERS, STARS, PODIUM }

var _step := -1
var _step_tween: Tween
var _auto: Tween
var _bonus_lines: Array[BonusLine] = []

var _window: OfficeWindow
@onready var _ending := EndingScreen.new()
@onready var _scores := Office.button("Scores")
@onready var _winner: Label = %WinnerLabel
@onready var _larpers: HFlowContainer = %Larpers
@onready var _bonus_box: VBoxContainer = %BonusBox
@onready var _board: ScoreBoard = %FinalBoard
@onready var _reward: Control = $Center/Card/VBox/RewardPanel
@onready var _reward_caption: Label = %RewardCaption
@onready var _reward_name: Label = %RewardName
@onready var _reward_hint: Label = %RewardHint
@onready var _wait: Label = %FinalWait
@onready var _lobby: Button = %LobbyButton


func _ready() -> void:
	_build_window()
	Game.phase_changed.connect(_on_phase_changed)
	_lobby.pressed.connect(Game.host_continue)
	_scores.toggled.connect(_show_scores)
	_ending.crowned.connect(_crown_winner)
	_on_phase_changed(Game.phase)


## Fenetre Office "Performance review" (maquette BC-Final) autour des tableaux de la scene (sur le
## theme du jeu, os_theme) ; en pied, l'attente de l'hote et Back to lobby.
func _build_window() -> void:
	_window = OfficeWindow.new("Performance review", Office.GREEN, false, preload("res://assets/icons/lucide/trophy.svg"))
	_window.custom_minimum_size.x = 1350
	_window.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_window.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_window.offset_top = 96
	add_child(_window)
	var pad := Office.margin(36, 24)
	_window.body.add_child(pad)
	var column := Office.vbox(18)
	column.theme = theme
	pad.add_child(column)
	for node: Control in [_winner, _larpers, _bonus_box, _board, _reward]:
		node.reparent(column, false)
	column.add_child(_ending)
	# Titre de chaque temps en Inter gras, comme les autres fenetres (plus le titre dessine du jeu).
	_winner.theme_type_variation = &""
	_winner.add_theme_font_override("font", Office.font(700))
	_winner.add_theme_font_size_override("font_size", 66)
	var foot := _window.footer()
	_wait.reparent(foot, false)
	_wait.theme = theme
	_wait.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scores.toggle_mode = true
	_scores.visible = false
	_scores.custom_minimum_size = Vector2(200, 66)
	_scores.add_theme_font_size_override("font_size", 22)
	foot.add_child(_scores)
	_lobby.reparent(foot, false)
	_lobby.theme_type_variation = &"Primary"
	_lobby.custom_minimum_size = Vector2(270, 66)
	_lobby.add_theme_font_size_override("font_size", 22)
	$Center.queue_free()  # l'ancienne carte, avec son titre (passe dans la barre de la fenetre)


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	# 8 joueurs, plusieurs manches et la recompense : plus haut que l'ecran, on reduit la carte.
	var fit := minf(1.0, (size.y - _window.offset_top - FIT_MARGIN) / maxf(_window.size.y, 1.0))
	_window.pivot_offset = Vector2(_window.size.x / 2.0, 0.0)
	_window.scale = Vector2(fit, fit)


func _input(event: InputEvent) -> void:
	if Game.phase != Game.Phase.FINAL or _step < 0 or not is_visible_in_tree():
		return
	if ScoreBoard.is_skip_input(event, [_lobby, _scores]):
		_skip()


func _on_phase_changed(phase: Game.Phase) -> void:
	for tween: Tween in [_step_tween, _auto]:
		if tween != null:
			tween.kill()
	_board.stop()
	_ending.stop()
	_step = -1
	if phase != Game.Phase.FINAL:
		return
	var order := Game.ranking()
	if order.is_empty():
		return
	_lobby.visible = Net.is_host()
	_wait.text = "" if Net.is_host() else "Waiting for the host"
	_show_reward(Game.last_reward)
	_fill_larpers()
	_fill_bonuses()
	_fill_board()
	_ending.setup(order, _ordinal)
	_go(Step.LARPERS)


func _go(step: Step) -> void:
	_step = -1
	_finish_step()
	if _auto != null:
		_auto.kill()
	if step == Step.STARS and _bonus_lines.is_empty():
		step = Step.PODIUM
	_step = step
	_bonus_box.visible = step == Step.STARS
	_board.visible = false
	_ending.visible = step == Step.PODIUM
	_winner.add_theme_color_override("font_color", Office.INK)
	match step:
		Step.LARPERS:
			_winner.text = tr("Larpers")
			_play_larpers()
		Step.STARS:
			_winner.text = tr("Bonus awards")
			_play_bonuses()
		Step.PODIUM:
			_winner.text = tr("Performance review")
			_larpers.visible = false
			_reward.reparent(_ending.left, false)
			_ending.play()


func _skip() -> void:
	if _is_animating():
		_finish_step()
	elif _step < Step.PODIUM:
		_go((_step + 1) as Step)


func _is_animating() -> bool:
	if _step == Step.PODIUM:
		return _board.is_playing()
	return _step_tween != null and _step_tween.is_running()


## Etat final du temps en cours, sans attendre. Les etoiles restantes s'affichent d'un coup.
func _finish_step() -> void:
	if _step_tween != null and _step_tween.is_running():
		_step_tween.kill()
	for chip: Node in _larpers.get_children():
		if (chip as Control).visible:
			(chip as LarperChip).show_now()
	for line in _bonus_lines:
		line.visible = true
	_board.skip()


## Les cartes des larpeurs arrivent en cascade, puis on passe aux etoiles.
func _play_larpers() -> void:
	_step_tween = create_tween()
	var delay := 0.0
	for chip: Node in _larpers.get_children():
		if (chip as Control).visible:
			(chip as LarperChip).play_in(_step_tween, delay)
			delay += 0.35
	if delay > 0.0:
		Sfx.play("reveal_sting", -6.0)
	else:
		_step_tween.tween_interval(0.01)
	_auto = create_tween()
	_auto.tween_interval(delay + 2.2)
	_auto.tween_callback(_go.bind(Step.STARS))


## Une etoile toutes les BONUS_DELAY secondes, puis le podium.
func _play_bonuses() -> void:
	for line in _bonus_lines:
		line.visible = false
	_step_tween = create_tween()
	for line in _bonus_lines:
		_step_tween.tween_interval(BONUS_DELAY)
		_step_tween.tween_callback(func() -> void:
			line.visible = true
			ScoreRow.pop(line, 1.08)
			Sfx.play("notify"))
	_auto = create_tween()
	_auto.tween_interval(BONUS_DELAY * (_bonus_lines.size() + 2))
	_auto.tween_callback(_go.bind(Step.PODIUM))


## Le premier du podium est revele : son nom en grand, et le detail des points a portee de clic.
func _crown_winner() -> void:
	var order := Game.ranking()
	if _step != Step.PODIUM or order.is_empty():
		return
	_scores.visible = true
	_winner.text = tr("%s wins!") % Net.player_name(order[0])
	_winner.add_theme_color_override("font_color", Net.player_text_color(order[0]))
	ScoreRow.pop(_winner, 1.2)
	Sfx.play("win_fanfare")


## Bouton Scores : le tableau des points a la place du podium, et retour.
func _show_scores(on: bool) -> void:
	_ending.visible = not on
	_board.visible = on
	if on:
		_board.play()
	else:
		_board.stop()


func _fill_larpers() -> void:
	var history := Game.larper_history
	var chips := _larpers.get_children()
	for i in chips.size():
		var chip := chips[i] as LarperChip
		if i < history.size() and history[i] is Dictionary:
			chip.setup(i + 1, history.size(), history[i])
		else:
			chip.visible = false
	_larpers.visible = not history.is_empty()


func _fill_bonuses() -> void:
	_bonus_lines.clear()
	var lines := _bonus_box.get_children()
	for i in lines.size():
		var line := lines[i] as BonusLine
		if i < Game.bonuses.size():
			line.setup(Game.bonuses[i])
			_bonus_lines.append(line)
		else:
			line.visible = false


## Toute la partie : lignes dans l'ordre des joueurs, reclassees a la fin du devoilement.
func _fill_board() -> void:
	var entries: Array = []
	for id in Net.player_ids():
		entries.append({"id": id, "start": 0, "parts": Game.game_parts.get(id, {})})
	_board.setup(entries, 1, _ordinal)


## "1st", "2nd", "3rd", "4th"... (en francais par la traduction : "1er", "2e"...).
func _ordinal(place: int) -> String:
	match place:
		1:
			return tr("1st")
		2:
			return tr("2nd")
		3:
			return tr("3rd")
	return tr("%dth") % place


## XP gagnee (Game.last_reward), niveau et chapeaux debloques.
func _show_reward(reward: Dictionary) -> void:
	if reward.is_empty():
		return
	var gained := int(reward["gained"])
	var before := int(reward["level_before"])
	var unlocked: Array[String] = []
	unlocked.assign(reward["unlocked"])
	var level := Profile.level()
	var progress := tr("Level %d") % level
	var next := Cosmetics.next_level_xp(level)
	progress += "  ·  " + (tr("%d XP to the next level") % (next - Profile.xp) if next >= 0 else tr("Max level"))
	_reward_hint.visible = true
	if not unlocked.is_empty():
		_reward_caption.text = tr("HAT UNLOCKED")
		var names: Array[String] = []
		for hat_id in unlocked:
			names.append(tr(Cosmetics.hat_name(hat_id)))
		_reward_name.text = ", ".join(names)
		var rarity := Cosmetics.hat_rarity(unlocked[-1])
		_reward_name.add_theme_color_override("font_color", (Cosmetics.RARITY_COLORS[rarity] as Color).lightened(0.25))
	else:
		_reward_caption.text = tr("LEVEL UP") if level > before else tr("EXPERIENCE")
		_reward_name.text = tr("+%d XP") % gained
		_reward_name.remove_theme_color_override("font_color")
	_reward_hint.text = (tr("+%d XP") % gained + "  ·  " if not unlocked.is_empty() else "") + progress
