extends CanvasLayer
## Scene de test des buzzers (F10 > dev/buzzer_test). "Start talk" lance une partie de test
## (MockGame : hote local + bots) jusqu'a un expose, puis ce panneau fait buzzer les bots a
## la demande. Le panneau reste par-dessus la salle de conference.
##   F5 : fait buzzer le prochain bot    F6 : fait buzzer tous les bots
##   F7 : relance un expose              Echap : libere la souris pour cliquer
## "Hold talk" gele le chrono et empeche un bot orateur de rendre l'antenne : l'expose ne
## finit que quand tout le public a buzze (ou quand on le termine soi-meme, orateur).

var _me_speaker: CheckBox
var _bots: SpinBox
var _hold: CheckBox
var _status: Label
var _buttons: VBoxContainer
var _frozen := 0.0


func _ready() -> void:
	layer = 120
	_build_ui()
	Game.buzzers_changed.connect(_refresh)
	Net.players_changed.connect(_refresh)
	Game.phase_changed.connect(func(_phase: Game.Phase) -> void:
		_frozen = Game.time_left
		_refresh())
	_refresh()


func _exit_tree() -> void:
	Game.debug_hold_talk = false


func _process(_delta: float) -> void:
	var holding := _hold.button_pressed and Net.is_host()
	Game.debug_hold_talk = holding
	if holding and Game.phase == Game.Phase.TALK:
		Game.time_left = _frozen
	var talking := Game.phase == Game.Phase.TALK
	_status.text = "Phase: %s\nSpeaker: %s%s\nBuzzed: %d / %d\nSpeaker buzz points: %d" % [
		Game.Phase.keys()[Game.phase],
		Net.player_name(Game.speaker_id) if talking else "-",
		" (me)" if talking and Game.is_local_speaker() else "",
		Game.buzzed.size(), Game.audience().size() if talking else 0,
		Game.buzz_points(Game.speaker_id)]


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_F5:
			var waiting := _bots_waiting()
			if not waiting.is_empty():
				Game.debug_buzz(waiting[0])
		KEY_F6:
			for id in _bots_waiting():
				Game.debug_buzz(id)
		KEY_F7:
			_start()
		_:
			return
	get_viewport().set_input_as_handled()


func _start() -> void:
	# MockGame remplace la scene courante par le jeu : ce panneau se detache pour rester.
	if get_tree().current_scene == self:
		get_tree().current_scene = null
	_status.text = "Starting..."
	var speaker := MockGame.Speaker.ME if _me_speaker.button_pressed else MockGame.Speaker.OTHER
	var error: String = await MockGame.start(Game.Phase.TALK, speaker, int(_bots.value), Game.TestRole.RANDOM)
	if not error.is_empty():
		push_warning("Buzzer test: " + error)
	_frozen = Game.time_left
	_refresh()


## Les spectateurs qui n'ont pas encore buzze, sauf soi (on buzze soi-meme avec E).
func _bots_waiting() -> Array[int]:
	var ids: Array[int] = []
	ids.assign(Game.unbuzzed().filter(func(id: int) -> bool: return id != Net.local_id()))
	return ids


## Un bouton par spectateur, grise une fois qu'il a buzze.
func _refresh() -> void:
	for child in _buttons.get_children():
		child.queue_free()
	if Game.phase != Game.Phase.TALK:
		return
	for id in Game.audience():
		var button := Button.new()
		var me := id == Net.local_id()
		button.text = "%s%s" % [Net.player_name(id), " (me: press E)" if me else ""]
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		button.disabled = me or id in Game.buzzed or not Net.is_host()
		if id in Game.buzzed:
			button.text += "  - buzzed"
		button.pressed.connect(Game.debug_buzz.bind(id))
		_buttons.add_child(button)


func _build_ui() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_left = -300.0
	panel.offset_top = 12.0
	panel.offset_right = -12.0
	add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var title := Label.new()
	title.text = "Buzzer test"
	box.add_child(title)
	_me_speaker = CheckBox.new()
	_me_speaker.text = "I am the speaker"
	box.add_child(_me_speaker)
	var bots_row := HBoxContainer.new()
	var bots_label := Label.new()
	bots_label.text = "Bots"
	bots_row.add_child(bots_label)
	_bots = SpinBox.new()
	_bots.min_value = 1
	_bots.max_value = Net.MAX_PLAYERS - 1
	_bots.value = 4
	bots_row.add_child(_bots)
	box.add_child(bots_row)
	_hold = CheckBox.new()
	_hold.text = "Hold talk (freeze timer)"
	_hold.button_pressed = true
	box.add_child(_hold)
	var start := Button.new()
	start.text = "Start talk (F7)"
	start.pressed.connect(_start)
	box.add_child(start)
	var all := Button.new()
	all.text = "Buzz all bots (F6)"
	all.pressed.connect(func() -> void:
		for id in _bots_waiting():
			Game.debug_buzz(id))
	box.add_child(all)
	_status = Label.new()
	box.add_child(_status)
	_buttons = VBoxContainer.new()
	box.add_child(_buttons)
	for node: Control in [title, _me_speaker, bots_label, _hold, start, all, _status]:
		node.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
