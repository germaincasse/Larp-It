extends Control
## Classement final de la partie, XP gagnee et chapeaux debloques. Les etoiles bonus
## (BonusStars, Game.bonuses) sont revelees une par une avant le classement.
## Le joueur local gagne Cosmetics.PLAY_XP plus son score : Game la donne a la reception
## de FINAL (Game.last_reward), cet ecran ne fait que l'afficher.

const STAR_ICON := preload("res://assets/icons/lucide/star.svg")
## Temps entre deux etoiles revelees, en secondes.
const BONUS_DELAY := 1.6

@onready var _winner: Label = %WinnerLabel
@onready var _rows: VBoxContainer = %FinalRows
@onready var _reward_caption: Label = %RewardCaption
@onready var _reward_name: Label = %RewardName
@onready var _reward_hint: Label = %RewardHint
@onready var _wait: Label = %FinalWait
@onready var _lobby: Button = %LobbyButton

## Change a chaque passage en FINAL : une revelation en cours s'arrete si la phase change.
var _reveal_token := 0
var _bonus_box: VBoxContainer


func _ready() -> void:
	_bonus_box = VBoxContainer.new()
	_bonus_box.add_theme_constant_override("separation", 18)
	_rows.add_sibling(_bonus_box)
	Game.phase_changed.connect(_on_phase_changed)
	_lobby.pressed.connect(Game.host_continue)
	_on_phase_changed(Game.phase)


func _on_phase_changed(phase: Game.Phase) -> void:
	_reveal_token += 1
	if phase != Game.Phase.FINAL:
		return
	var order := Game.ranking()
	if order.is_empty():
		return
	var rows := _rows.get_children()
	for i in rows.size():
		var row := rows[i] as PlayerRow
		if i < order.size():
			row.set_player(order[i], _ordinal(i + 1), str(Game.score_of(order[i])))
		else:
			row.visible = false
	_lobby.visible = Net.is_host()
	_wait.text = "" if Net.is_host() else "Waiting for the host"
	_show_reward(Game.last_reward)
	_reveal_bonuses(order)


## Etoiles bonus une par une a la place du classement, puis le classement (qui les compte).
func _reveal_bonuses(order: Array[int]) -> void:
	var token := _reveal_token
	for child in _bonus_box.get_children():
		child.queue_free()
	_bonus_box.visible = not Game.bonuses.is_empty()
	_rows.visible = Game.bonuses.is_empty()
	if not Game.bonuses.is_empty():
		_winner.text = tr("Bonus stars")
		_winner.remove_theme_color_override("font_color")
		for bonus: Dictionary in Game.bonuses:
			await get_tree().create_timer(BONUS_DELAY).timeout
			if token != _reveal_token:
				return
			_bonus_box.add_child(_bonus_line(bonus))
			Sfx.play("notify")
		await get_tree().create_timer(BONUS_DELAY * 2.0).timeout
		if token != _reveal_token:
			return
		_bonus_box.hide()
		_rows.show()
	_winner.text = tr("%s wins!") % Net.player_name(order[0])
	_winner.add_theme_color_override("font_color", Net.player_color(order[0]))
	Sfx.play("win_fanfare")


## Une etoile : icone, nom et points, puis ce qui l'a value et ses gagnants.
func _bonus_line(bonus: Dictionary) -> Control:
	var def := BonusStars.find(str(bonus["id"]))
	var names: PackedStringArray = []
	for id: int in bonus["winners"]:
		names.append(Net.player_name(id))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 18)
	var icon := TextureRect.new()
	icon.texture = STAR_ICON
	icon.modulate = Color(0.9, 0.62, 0.05)
	icon.custom_minimum_size = Vector2(56, 56)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(icon)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(text)
	var title := Label.new()
	title.theme_type_variation = &"Heading2"
	title.text = "%s  +%d" % [tr(def.get("name", "")), BonusStars.POINTS]
	text.add_child(title)
	var detail := Label.new()
	detail.text = "%s  ·  %s" % [tr(def.get("text", "")), ", ".join(names)]
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(detail)
	return line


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
