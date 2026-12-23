class_name GameSettingsWindow
extends OfficeWindow
## Reglages de partie de l'hote, maquette B-LobbySettings : interrupteurs (Expert Mode, notes
## sur le telephone, filtre, salon public) en cartes, carte "Timers" filtree par mode
## (Classic / Larper + Accomplice) a pas -/+, volets "Hack cooldowns" et "Themes", pied
## Clear bans / Reset to defaults / Saved as you go / Done. Chaque changement est applique et
## enregistre tout de suite (Game.set_rule, set_hack_cooldown, set_topic_enabled...).

const RULES_PATH := "res://data/game_rules.tres"
## Durees listees par mode : [regle, libelle].
const CLASSIC_TIMERS := [["write_time", "Writing topics"], ["intro_time", "Theme announcement"],
	["research_time", "Research"], ["larper_window", "Larper gets Edgelord"],
	["talk_intro_time", "Next speaker announcement"], ["talk_time", "Talk"],
	["judge_time", "Challenge judging"], ["vote_time", "Vote"], ["results_time", "Results"]]
const ACCOMPLICE_TIMERS := [["write_time", "Writing questions"], ["answers_time", "Answers"],
	["debate_time", "Debate"], ["vote_time", "Vote"], ["results_time", "Results"]]

var _defaults := load(RULES_PATH) as GameRules
var _expert_mode: CheckButton
var _phone_notes: CheckButton
var _profanity_filter: CheckButton
var _public_lobby: CheckButton
var _public_card: Control
var _mode_buttons: Array[Button] = []
var _timer_grid: GridContainer
var _accomplice_view := false
var _hack_fold: Button
var _hack_box: Control
var _hack_grid: GridContainer
var _theme_fold: Button
var _tree: Tree
var _clear_bans: Button


func _init() -> void:
	super("Game settings", Office.SLATE, true)


func _ready() -> void:
	visible = false
	close_requested.connect(close)
	var note := Office.label("Only you, the host, can change these. Everyone sees them.", 18, 400, Office.MUTED)
	note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	title_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING  # sinon largeur minimale nulle : titre invisible
	title_bar.add_child(note)
	title_bar.move_child(note, 2)
	var push := Office.spacer()
	title_bar.add_child(push)
	title_bar.move_child(push, 3)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	var pad := Office.margin(30, 21)
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(pad)
	var column := Office.vbox(21)
	pad.add_child(column)

	var switches := _grid(2, 12, 12)
	column.add_child(switches)
	_expert_mode = _switch_card(switches, "Expert Mode", "Topics are drawn from the themes below instead of written by the players.",
		func(on: bool) -> void: Game.set_player_topics(not on))
	_phone_notes = _switch_card(switches, "Phone notes", "Speakers see their notes on the phone during talks.",
		func(on: bool) -> void: Game.set_phone_notes(on))
	_profanity_filter = _switch_card(switches, "Profanity filter", "Hides swear words and slurs in player names, topics, notes and chat.",
		func(on: bool) -> void: Game.set_profanity_filter(on))
	# Un salon public est ouvert a des inconnus : le filtre s'active avec (decochable ensuite).
	_public_lobby = _switch_card(switches, "Public lobby", "Players looking for a match can join. Otherwise only your Steam friends and players with the lobby code can.",
		func(on: bool) -> void:
			Game.set_lobby_public(on)
			if on and not _profanity_filter.button_pressed:
				_profanity_filter.set_pressed_no_signal(true)
				Game.set_profanity_filter(true, false))
	_public_card = _public_lobby.get_parent().get_parent()

	column.add_child(_build_timers())

	var folds := _grid(2, 12, 12)
	column.add_child(folds)
	_hack_fold = _fold_button(folds, "Hack cooldowns", tr("%d hacks, one cooldown each") % Game.catalog.hacks.filter(func(h: Variant) -> bool: return h != null).size())
	_theme_fold = _fold_button(folds, "Themes", tr("used by Expert Mode"))
	_hack_box = _build_hacks()
	column.add_child(_hack_box)
	_tree = _build_tree()
	column.add_child(_tree)
	_hack_fold.toggled.connect(func(open: bool) -> void:
		_hack_box.visible = open
		_set_fold_arrow(_hack_fold, open))
	_theme_fold.toggled.connect(func(open: bool) -> void:
		_tree.visible = open
		_set_fold_arrow(_theme_fold, open))

	var foot := footer()
	_clear_bans = Office.button("")
	_clear_bans.tooltip_text = "Banned players can't join your games again. Kick and ban from the player list."
	_clear_bans.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		Net.clear_bans()
		_fill_bans())
	foot.add_child(_clear_bans)
	var reset := Office.button("Reset to defaults")
	reset.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		Game.reset_settings()
		_fill())
	foot.add_child(reset)
	foot.add_child(Office.spacer())
	var saved := Office.label("Saved as you go", 20, 400, Office.MUTED)
	saved.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(saved)
	var done := Office.button("Done", "Primary")
	done.custom_minimum_size.x = 150
	done.pressed.connect(func() -> void:
		Sfx.play("ui_click")
		close())
	foot.add_child(done)


func open() -> void:
	_accomplice_view = Game.accomplice_mode_on()
	_fill()
	visible = true


func close() -> void:
	visible = false


## Relit tous les reglages depuis Game (themes de la langue du moment compris).
func _fill() -> void:
	_expert_mode.set_pressed_no_signal(not Game.rules.player_topics)
	_phone_notes.set_pressed_no_signal(Game.rules.phone_notes)
	_profanity_filter.set_pressed_no_signal(Game.rules.profanity_filter)
	_public_lobby.set_pressed_no_signal(SteamService.lobby_public)
	_public_lobby.disabled = Net.transport != Net.Transport.STEAM
	_public_card.modulate.a = 0.5 if _public_lobby.disabled else 1.0
	# Pas de hacks en mode complice : leur volet disparait.
	_hack_fold.visible = not Game.accomplice_mode_on()
	_hack_box.visible = _hack_fold.visible and _hack_fold.button_pressed
	_fill_timers()
	_fill_hacks()
	_fill_topics()
	_fill_bans()


func _grid(columns: int, h: int, v: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", h)
	grid.add_theme_constant_override("v_separation", v)
	return grid


## Carte blanche : titre, aide grise, interrupteur a droite. Renvoie l'interrupteur.
func _switch_card(grid: GridContainer, text: String, help: String, on_toggled: Callable) -> CheckButton:
	var card := Office.panel(Office.box(Office.WHITE, 15, Office.RULE, 2, Vector2(18, 15)))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := Office.hbox(18)
	card.add_child(row)
	var texts := Office.vbox(3)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_child(Office.label(text, 22, 600))
	var help_label := Office.label(help, 18, 400, Office.MUTED)
	help_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help_label.custom_minimum_size.x = 380
	texts.add_child(help_label)
	row.add_child(texts)
	var toggle := CheckButton.new()
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	toggle.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	toggle.toggled.connect(on_toggled)
	row.add_child(toggle)
	grid.add_child(card)
	return toggle


func _build_timers() -> Control:
	var card := Office.panel(Office.box(Office.WHITE, 15, Office.RULE, 2))
	var column := Office.vbox(0)
	card.add_child(column)
	var head_style := Office.box(Color.TRANSPARENT, 0, Office.RULE_LIGHT, 0, Vector2(21, 12))
	head_style.border_width_bottom = 2
	var head := Office.panel(head_style)
	column.add_child(head)
	var row := Office.hbox(18)
	head.add_child(row)
	var title := Office.label("Timers", 22, 700)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(title)
	var word := Office.label("for", 18, 400, Office.MUTED)
	word.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(word)
	# Selecteur a deux segments : ne change que la liste affichee, pas le mode du salon.
	var segments := Office.panel(Office.box(Color("EEF0F3"), 12, Color.TRANSPARENT, 0, Vector2(4, 4)))
	segments.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var pair := Office.hbox(0)
	segments.add_child(pair)
	var group := ButtonGroup.new()
	for i in 2:
		var segment := Office.button(["Classic", "Larper + Accomplice"][i], "Flat")
		segment.toggle_mode = true
		segment.button_group = group
		segment.add_theme_font_size_override("font_size", 20)
		var on := Office.box(Office.WHITE, 9, Office.BORDER, 1, Vector2(18, 6))
		var off := Office.box(Color.TRANSPARENT, 9, Color.TRANSPARENT, 0, Vector2(18, 6))
		segment.add_theme_stylebox_override("normal", off)
		segment.add_theme_stylebox_override("hover", off)
		segment.add_theme_stylebox_override("pressed", on)
		segment.add_theme_stylebox_override("hover_pressed", on)
		segment.pressed.connect(func() -> void:
			Sfx.play("ui_click")
			_accomplice_view = i == 1
			_fill_timers())
		pair.add_child(segment)
		_mode_buttons.append(segment)
	row.add_child(segments)
	row.add_child(Office.spacer())
	var hint := Office.label("Only this mode's steps are listed", 18, 400, Office.MUTED)
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(hint)
	var list_pad := Office.margin(21, 9, 21, 15)
	column.add_child(list_pad)
	_timer_grid = _grid(2, 30, 0)
	list_pad.add_child(_timer_grid)
	return card


func _fill_timers() -> void:
	for i in _mode_buttons.size():
		_mode_buttons[i].set_pressed_no_signal(i == int(_accomplice_view))
	for child in _timer_grid.get_children():
		child.queue_free()
	for entry in (ACCOMPLICE_TIMERS if _accomplice_view else CLASSIC_TIMERS):
		var rule: String = entry[0]
		_timer_grid.add_child(_stepper(entry[1], float(Game.rules.get(rule)), float(_defaults.get(rule)),
			Game.rule_minimum(rule), func(value: float) -> void: Game.set_rule(rule, value)))


func _build_hacks() -> Control:
	var card := Office.panel(Office.box(Office.WHITE, 15, Office.RULE, 2, Vector2(21, 9)))
	card.visible = false
	_hack_grid = _grid(2, 30, 0)
	card.add_child(_hack_grid)
	return card


func _fill_hacks() -> void:
	for child in _hack_grid.get_children():
		child.queue_free()
	_hack_grid.add_child(_stepper("Between any two hacks", Game.rules.hack_global_cooldown, _defaults.hack_global_cooldown,
		Game.rule_minimum("hack_global_cooldown"), func(value: float) -> void: Game.set_rule("hack_global_cooldown", value)))
	for hack in Game.catalog.hacks:
		if hack == null:
			continue
		var hack_id: StringName = hack.id
		_hack_grid.add_child(_stepper(hack.display_name, hack.cooldown, hack.cooldown, 0.0,
			func(value: float) -> void: Game.set_hack_cooldown(hack_id, value)))


## Ligne de duree : libelle, -, valeur (verte si changee), +. Pas de 15 s au-dela d'une
## minute, 5 s au-dela de 20 s, sinon 0.5 s.
func _stepper(text: String, value: float, default: float, minimum: float, on_change: Callable) -> Control:
	var line_style := Office.box(Color.TRANSPARENT, 0, Color("F0F1F3"), 0, Vector2(0, 0))
	line_style.border_width_bottom = 2
	var line := Office.panel(line_style)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.custom_minimum_size.y = 51
	var row := Office.hbox(15)
	line.add_child(row)
	var label := Office.label(text, 21)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.clip_text = true
	row.add_child(label)
	var less := _step_button("−")
	row.add_child(less)
	var shown := Office.label("", 21, 700)
	shown.add_theme_font_override("font", Office.font(700, true))
	shown.custom_minimum_size.x = 78
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shown.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(shown)
	var more := _step_button("+")
	row.add_child(more)
	var current := [value]
	var show := func() -> void:
		shown.text = format_seconds(current[0])
		shown.add_theme_color_override("font_color", Office.GREEN_TEXT if not is_equal_approx(current[0], default) else Office.INK)
		less.disabled = current[0] <= minimum
	var change := func(direction: int) -> void:
		Sfx.play("ui_click")
		var step := step_for(current[0] - 0.01 if direction < 0 else current[0])
		current[0] = maxf(minimum, current[0] + step * direction)
		on_change.call(current[0])
		show.call()
	less.pressed.connect(change.bind(-1))
	more.pressed.connect(change.bind(1))
	show.call()
	return line


func _step_button(text: String) -> Button:
	var button := Office.button(text)
	button.custom_minimum_size = Vector2(44, 44)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 22)
	button.add_theme_font_override("font", Office.font(700))
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style: StyleBoxFlat = Office.theme().get_stylebox(state, &"Button").duplicate()  # pas encore dans l'arbre
		style.set_content_margin_all(0)
		style.border_color = Office.RULE
		style.set_corner_radius_all(9)
		button.add_theme_stylebox_override(state, style)
	return button


static func step_for(seconds: float) -> float:
	return 15.0 if seconds >= 60.0 else 5.0 if seconds >= 20.0 else 0.5


## "1:30" a partir d'une minute, sinon "45 s" / "7.5 s".
static func format_seconds(seconds: float) -> String:
	if seconds >= 60.0:
		return "%d:%02d" % [floori(seconds / 60.0), roundi(fmod(seconds, 60.0))]
	return "%s s" % ("%.1f" % seconds).trim_suffix(".0")


func _fold_button(grid: GridContainer, text: String, summary: String) -> Button:
	var button := Office.button("", "")
	button.toggle_mode = true
	button.custom_minimum_size.y = 69
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var style: StyleBoxFlat = Office.theme().get_stylebox(state, &"Button").duplicate()  # pas encore dans l'arbre
		style.border_color = Office.RULE
		style.set_corner_radius_all(15)
		button.add_theme_stylebox_override(state, style)
	var row := Office.hbox(15)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 21
	var arrow := Office.label("▶", 18, 400, Office.MUTED)
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(arrow)
	var title := Office.label(text, 22, 700)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(title)
	var detail := Office.label(summary, 20, 400, Office.MUTED)
	detail.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	detail.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(detail)
	button.add_child(row)
	button.set_meta("arrow", arrow)
	grid.add_child(button)
	return button


func _set_fold_arrow(button: Button, open: bool) -> void:
	Sfx.play("ui_click")
	(button.get_meta("arrow") as Label).text = "▼" if open else "▶"


func _build_tree() -> Tree:
	var tree := Tree.new()
	tree.visible = false
	tree.hide_root = true
	tree.custom_minimum_size.y = 420
	tree.tooltip_text = "Unchecked themes and subjects are never drawn. A theme needs at least one subject per player."
	tree.add_theme_stylebox_override("panel", Office.box(Office.WHITE, 15, Office.RULE, 2, Vector2(12, 12)))
	tree.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	tree.add_theme_stylebox_override("selected", Office.box(Office.GREEN_SOFT, 6))
	tree.add_theme_stylebox_override("selected_focus", Office.box(Office.GREEN_SOFT, 6))
	tree.add_theme_stylebox_override("hovered", Office.box(Office.PANEL, 6))
	for color in ["font_color", "font_hovered_color", "font_selected_color", "font_hovered_selected_color"]:
		tree.add_theme_color_override(color, Office.INK)
	tree.add_theme_color_override("guide_color", Office.RULE_LIGHT)
	tree.add_theme_color_override("children_hl_line_color", Office.RULE_LIGHT)
	tree.add_theme_font_size_override("font_size", 20)
	tree.item_edited.connect(func() -> void:
		var item := tree.get_edited()
		Game.set_topic_enabled(str(item.get_metadata(0)), item.is_checked(0)))
	return tree


func _fill_topics() -> void:
	_tree.clear()
	var root := _tree.create_item()
	for entry: Dictionary in Game.topic_entries():
		var theme_id := str(entry.get("id", ""))
		var theme_item := _tree.create_item(root)
		_check_item(theme_item, str(entry.get("name", theme_id)), Game.topic_key(theme_id))
		theme_item.collapsed = true
		for subject: Dictionary in entry.get("subjects", []):
			_check_item(_tree.create_item(theme_item), str(subject["name"]), Game.topic_key(theme_id, str(subject["name"])))


func _check_item(item: TreeItem, text: String, key: String) -> void:
	item.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
	item.set_editable(0, true)
	# noms deja dans la langue des sujets : pas de traduction de l'interface
	item.set_auto_translate_mode(0, Node.AUTO_TRANSLATE_MODE_DISABLED)
	item.set_text(0, text)
	item.set_checked(0, Game.is_topic_enabled(key))
	item.set_metadata(0, key)


func _fill_bans() -> void:
	_clear_bans.text = tr("Clear bans (%d)") % Net.ban_count()
	_clear_bans.disabled = Net.ban_count() == 0
