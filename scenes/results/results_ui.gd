extends Control
## Revelation de fin de manche, en cinq temps :
##   0. les exposes preferes du public, avec leur dessin et les points du vote ;
##   1. roulement de tambour : fenetre cachee, un projecteur cherche le larpeur sur scene ;
##   2. le larpeur sous le projecteur : tomates s'il est demasque, confettis sinon. Ces deux
##      temps sont joues par la salle (StagePhase._on_results_step) ;
##   3. qui l'a accuse (AccusationBoard) : il rit des mauvaises accusations, tremble a chaque bonne ;
##   4. les points de la manche, source par source (ScoreBoard), puis le classement.
## Un clic ou une touche termine l'animation en cours, ou passe au temps suivant.
## L'hote peut passer a la manche suivante avec "Continuer", sinon ca avance tout seul.

## Un temps commence, pour `seconds` secondes (0 : le dernier, jusqu'a la fin de la phase).
signal step_shown(step: Step, seconds: float)
## Clic pendant que le larpeur demasque est sous le projecteur.
signal tomato_wanted

## Duree de chaque temps quand la phase dure au moins `full_pace_time` secondes.
@export var talks_time: float = 6.0
@export var drumroll_time: float = 2.6
@export var show_time: float = 6.0
@export var reveal_time: float = 9.0
## En dessous de cette duree de phase, la revelation est acceleree d'autant.
@export var full_pace_time: float = 46.0

enum Step { TALKS, DRUMROLL, SHOW, REVEAL, SCORES }

var _step := -1
## 1 a duree normale, moins quand la phase est courte (--fast, reglage results_time).
var _pace := 1.0
var _auto: Tween  ## passage automatique au temps suivant
var _step_tween: Tween  ## animation propre au temps en cours (hors tableaux)
var _laughed := false

var _window: OfficeWindow
var _note: Label
## Legende par-dessus la salle (DRUMROLL, SHOW) : le suspense, puis le nom du larpeur et son sort.
var _caption: Label
var _caption_note: Label
@onready var _title: Label = %ResultsTitle
@onready var _talk_rows: VBoxContainer = %TalkRows
@onready var _reveal: VBoxContainer = %Reveal
@onready var _badge: Control = %BadgeFrame
@onready var _portrait: AvatarDot = %Portrait
@onready var _laugh: TextureRect = %Laugh
@onready var _larper_name: Label = %LarperName
@onready var _larper_subject: Label = %LarperSubject
## Rappel du larpeur pendant les points (retour du test du 2026-12-06 : un clic passait la
## revelation, et on ne savait plus qui c'etait).
@onready var _larper_tag: Control = %LarperTag
@onready var _larper_tag_name: Label = %LarperTagName
@onready var _accusations: AccusationBoard = %Accusations
@onready var _tally: Control = %Tally
@onready var _right_count: Label = %RightCount
@onready var _wrong_count: Label = %WrongCount
@onready var _escaped: Control = %Escaped
@onready var _board: ScoreBoard = %ScoreBoard
@onready var _continue: Button = %ContinueButton


func _ready() -> void:
	_build_window()
	_caption = TalkHud.outlined_label("", 92, Color.WHITE)
	_caption_note = TalkHud.outlined_label("", 44, Color.WHITE)
	var captions := Office.vbox(4)
	captions.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	captions.offset_top = 170.0
	captions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	captions.add_child(_caption)
	captions.add_child(_caption_note)
	add_child(captions)
	Game.phase_changed.connect(_on_phase_changed)
	_continue.pressed.connect(Game.host_continue)
	_accusations.verdict_shown.connect(_on_verdict_shown)
	_accusations.finished.connect(_show_tally.bind(true))
	_on_phase_changed(Game.phase)


## Fenetre Office (maquettes BC-Results, B-Reveal) autour des tableaux de la scene : titre de
## la manche, contenu sur le theme du jeu (os_theme, pour les tableaux), pied avec le bareme
## et Next. Le temps restant est dans le bandeau du haut (StagePhase).
func _build_window() -> void:
	_window = OfficeWindow.new("", Office.RED, false, preload("res://assets/icons/lucide/clipboard-list.svg"))
	_window.custom_minimum_size.x = 1350
	_window.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_window.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_window.offset_top = 180
	add_child(_window)
	var pad := Office.margin(36, 24)
	_window.body.add_child(pad)
	var column := Office.vbox(18)
	column.theme = theme
	pad.add_child(column)
	# Nom du larpeur en Inter gras, comme les autres fenetres (plus le titre dessine du jeu).
	_larper_name.theme_type_variation = &""
	_larper_name.add_theme_font_override("font", Office.font(700))
	for node: Control in [_title, _larper_tag, _talk_rows, _reveal, _board]:
		node.reparent(column, false)
	var foot := _window.footer()
	_note = Office.label("", 20, 400, Office.MUTED)
	_note.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(_note)
	_continue.reparent(foot, false)
	_continue.theme_type_variation = &"Primary"
	_continue.custom_minimum_size = Vector2(240, 66)
	_continue.add_theme_font_size_override("font_size", 22)
	$Center.queue_free()  # l'ancienne carte, vide (le compte a rebours part avec elle)


func _process(_delta: float) -> void:
	if Game.phase != Game.Phase.RESULTS:
		return
	# Petit ecran ou huit accusations : la carte retrecit pour tenir, marge comprise.
	var fit := minf(1.0, (size.y - _window.offset_top - 40.0) / maxf(_window.size.y, 1.0))
	_window.pivot_offset = Vector2(_window.size.x / 2.0, 0.0)
	_window.scale = Vector2(fit, fit)


## Clic ou touche : finit l'animation en cours, sinon passe au temps suivant. Larpeur demasque
## sous le projecteur : le clic lance une tomate, une touche passe.
func _input(event: InputEvent) -> void:
	if Game.phase != Game.Phase.RESULTS or _step < 0 or not is_visible_in_tree():
		return
	if not ScoreBoard.is_skip_input(event, [_continue]):
		return
	if _step == Step.SHOW and event is InputEventMouseButton and not bool(Game.results.get("survived", false)):
		tomato_wanted.emit()
	else:
		_skip()


func _on_phase_changed(phase: Game.Phase) -> void:
	_stop_all()
	_step = -1
	if phase != Game.Phase.RESULTS or Game.results.is_empty():
		return
	_continue.visible = Net.is_host()
	_window.title_label.text = tr("Larp Poll — results") if Game.results.has("accomplice") \
		else tr("Round %d results") % (Game.round_index + 1)
	_laughed = false
	_fill_talks()
	_fill_reveal()
	_fill_scores()
	_pace = clampf(Game.time_left / full_pace_time, 0.2, 1.0)
	# Mode complice : pas d'exposes a classer, on passe directement a la revelation.
	_go(Step.DRUMROLL if Game.results.has("accomplice") else Step.TALKS)


## Vitesse des animations : une fin de manche raccourcie les accelere, sans exces.
func _speed() -> float:
	return 1.0 / maxf(_pace, 0.4)


func _go(step: Step) -> void:
	_step = -1  # les tableaux finis de force ne relancent rien de l'ancien temps (_show_tally)
	_finish_step()
	if _auto != null:
		_auto.kill()
	_step = step
	_show_step(step)
	var durations := [talks_time, drumroll_time, show_time, reveal_time, 0.0]
	var seconds := float(durations[step]) * _pace
	# Differe : au premier temps, la salle n'a pas encore installe la phase.
	step_shown.emit.call_deferred(step, seconds)
	if step < Step.SCORES:
		_auto = create_tween()
		_auto.tween_interval(seconds)
		_auto.tween_callback(_go.bind(step + 1))


func _skip() -> void:
	if _is_animating():
		_finish_step()
	elif _step < Step.SCORES:
		_go((_step + 1) as Step)


func _is_animating() -> bool:
	match _step:
		Step.REVEAL:
			return (_step_tween != null and _step_tween.is_running()) or _accusations.is_playing()
		Step.SCORES:
			return _board.is_playing()
	return _step_tween != null and _step_tween.is_running()


## Etat final du temps en cours, sans son ni animation.
func _finish_step() -> void:
	if _step_tween != null and _step_tween.is_running():
		_step_tween.custom_step(60.0)  # rattrape la fin : etats finaux et lancement des tableaux
		_step_tween.kill()
	_accusations.skip()
	_board.skip()
	_badge.scale = Vector2.ONE
	_portrait.rotation = 0.0


func _stop_all() -> void:
	for tween: Tween in [_auto, _step_tween]:
		if tween != null:
			tween.kill()
	_accusations.stop()
	_board.stop()


func _show_step(step: Step) -> void:
	var on_stage := step == Step.DRUMROLL or step == Step.SHOW
	_window.visible = not on_stage
	$Dim.visible = not on_stage
	_caption.visible = on_stage
	_caption_note.visible = step == Step.SHOW
	_talk_rows.visible = step == Step.TALKS
	if Game.results.has("accomplice"):
		_note.text = tr("Scores come next.") if step < Step.SCORES else ""
	else:
		_note.text = tr("Caught +%d · Fooled +%d per player fooled · Escaped +%d when under half caught them") \
			% [Game.rules.found_larper_points, Game.rules.larper_fooled_points, Game.rules.larper_survive_bonus]
	_reveal.visible = step == Step.REVEAL
	_board.visible = step == Step.SCORES
	_larper_tag.visible = step == Step.SCORES and Net.players.has(int(Game.results.get("larper", 0)))
	var revealed := step == Step.REVEAL
	_larper_name.visible = revealed
	_larper_subject.visible = revealed
	_accusations.visible = revealed
	_tally.visible = false
	_laugh.visible = false
	_badge.pivot_offset = _badge.custom_minimum_size / 2.0
	match step:
		Step.TALKS:
			_title.text = "Best talks"
			_cascade(_talk_rows.get_children())
		Step.DRUMROLL:
			_set_caption(tr("The larper was..."), Color.WHITE)
			Sfx.play("drumroll")
		Step.SHOW:
			var larper := int(Game.results.get("larper", 0))
			_set_caption(Net.player_name(larper), Net.player_color(larper))
			_caption_note.text = "Escaped!" if bool(Game.results.get("survived", false)) else "Caught! Click to throw tomatoes"
			ScoreRow.pop(_caption, 1.4)
			Sfx.play("reveal_sting")
		Step.REVEAL:
			_title.text = "The larper was..."
			_reveal_larper()
		Step.SCORES:
			_title.text = "Scores"
			_board.play(_speed())


## Texte deja traduit (ou pseudo).
func _set_caption(text: String, color: Color) -> void:
	_caption.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_caption.text = text
	_caption.add_theme_color_override("font_color", color)


## Lignes qui apparaissent l'une apres l'autre.
func _cascade(nodes: Array) -> void:
	_step_tween = create_tween().set_parallel(true)
	_step_tween.set_speed_scale(_speed())
	var shown := 0
	for node: Node in nodes:
		var control := node as Control
		if control == null or not control.visible:
			continue
		control.modulate.a = 0.0
		_step_tween.tween_property(control, "modulate:a", 1.0, 0.25).set_delay(shown * 0.08)
		shown += 1
	if shown == 0:
		_step_tween.kill()


## Portrait qui jaillit, nom et sujet, puis la cascade des accusations.
func _reveal_larper() -> void:
	var larper := int(Game.results.get("larper", 0))
	_portrait.set_player(larper)
	_accusations.conceal()
	_badge.scale = Vector2.ONE * 0.2
	_step_tween = create_tween()
	_step_tween.set_speed_scale(_speed())
	_step_tween.tween_property(_badge, "scale", Vector2.ONE, 0.7) \
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	for label: Label in [_larper_name, _larper_subject]:
		label.modulate.a = 0.0
		_step_tween.parallel().tween_property(label, "modulate:a", 1.0, 0.35).set_delay(0.15)
	_step_tween.tween_interval(0.3)
	_step_tween.tween_callback(_accusations.play.bind(_speed()))


## Le larpeur reagit a chaque verdict : il rit d'une mauvaise accusation, tremble a une bonne.
func _on_verdict_shown(verdict: AvatarDot.Mark) -> void:
	if verdict == AvatarDot.Mark.UNKNOWN:
		return
	_portrait.pivot_offset = _portrait.size / 2.0
	var tween := _portrait.create_tween().set_trans(Tween.TRANS_SINE)
	match verdict:
		AvatarDot.Mark.WRONG:
			# Rire : un seul eclat sonore par manche (le son dure plus de deux secondes).
			Sfx.play("laugh" if not _laughed else "captcha_fail", -6.0 if not _laughed else -12.0)
			_laughed = true
			_laugh.visible = true
			_laugh.pivot_offset = _laugh.size / 2.0
			var bubble := _laugh.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			bubble.tween_property(_laugh, "scale", Vector2.ONE, 0.3).from(Vector2.ONE * 0.3)
			tween.tween_property(_portrait, "rotation", 0.22, 0.08)
			tween.tween_property(_portrait, "rotation", -0.16, 0.12)
			tween.tween_property(_portrait, "rotation", 0.08, 0.1)
			tween.tween_property(_portrait, "rotation", 0.0, 0.1)
		AvatarDot.Mark.RIGHT:
			Sfx.play("captcha_ok", -10.0)
			for offset: float in [-0.06, 0.06, -0.04, 0.0]:
				tween.tween_property(_portrait, "rotation", offset, 0.05)


func _show_tally(animate: bool) -> void:
	if _step != Step.REVEAL:
		return
	_right_count.text = str(_accusations.count(AvatarDot.Mark.RIGHT))
	_wrong_count.text = str(_accusations.count(AvatarDot.Mark.WRONG))
	_escaped.visible = bool(Game.results.get("survived", false))
	_tally.visible = true
	if animate:
		ScoreRow.pop(_tally, 1.3)
		Sfx.play("popup", -10.0)


func _fill_talks() -> void:
	var parts: Dictionary = Game.results.get("parts", {})
	var subjects: Dictionary = Game.results.get("subjects", {})
	var ids := Net.player_ids().filter(func(id: int) -> bool: return parts.has(id))
	# Le classement du public : les points du vote seuls (le reste vient au tableau des scores).
	var votes := func(id: int) -> int: return int((parts[id] as Dictionary).get("votes", 0))
	ids.sort_custom(func(a: int, b: int) -> bool: return votes.call(a) > votes.call(b))
	var rows := _talk_rows.get_children()
	for i in rows.size():
		var row := rows[i] as PlayerRow
		if i < ids.size():
			row.set_player(ids[i], str(subjects.get(ids[i], "")), "+%d" % int(votes.call(ids[i])))
			var drawing := Whiteboard.thumbnail(ids[i], 72.0)
			if drawing != null:
				row.add_child(drawing)
				row.move_child(drawing, -2)  # juste avant les points
		else:
			row.visible = false


func _fill_reveal() -> void:
	var larper := int(Game.results.get("larper", 0))
	var subjects: Dictionary = Game.results.get("subjects", {})
	_larper_name.text = Net.player_name(larper)
	_larper_name.add_theme_color_override("font_color", Net.player_text_color(larper))
	_larper_tag_name.text = Net.player_name(larper)
	_larper_tag_name.add_theme_color_override("font_color", Net.player_color(larper))
	_larper_subject.text = str(subjects.get(larper, ""))
	var accomplice := int(Game.results.get("accomplice", 0))
	if accomplice != 0:
		_larper_subject.text += "\n" + tr("Accomplice: %s") % Net.player_name(accomplice)
	var question_text := Game.clean_text(str(Game.results.get("question", "")))  # ecrite par un joueur
	if not question_text.is_empty():
		_larper_subject.text = question_text + "\n" + _larper_subject.text
	_accusations.setup(larper, Game.results.get("suspect_votes", {}))


## Lignes dans l'ordre du classement d'avant la manche : le reclassement final se voit.
func _fill_scores() -> void:
	var parts: Dictionary = Game.results.get("parts", {})
	var gains: Dictionary = Game.results.get("gains", {})
	var ids := Net.player_ids()
	var before := func(id: int) -> int: return Game.score_of(id) - int(gains.get(id, 0))
	ids.sort_custom(func(a: int, b: int) -> bool: return before.call(a) > before.call(b))
	var entries: Array = []
	for id in ids:
		entries.append({"id": id, "start": before.call(id), "parts": parts.get(id, {})})
	_board.setup(entries, int(Game.results.get("multiplier", 1)))
