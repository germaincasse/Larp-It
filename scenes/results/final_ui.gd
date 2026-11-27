extends Control
## Classement final de la partie et chapeau gagne.
## Chaque joueur gagne un chapeau au hasard : mieux il est classe, plus il a de
## chances d'en avoir un rare (voir Cosmetics.roll_reward).

@onready var _winner: Label = %WinnerLabel
@onready var _rows: VBoxContainer = %FinalRows
@onready var _reward_name: Label = %RewardName
@onready var _reward_hint: Label = %RewardHint
@onready var _wait: Label = %FinalWait
@onready var _lobby: Button = %LobbyButton


func _ready() -> void:
	Game.phase_changed.connect(_on_phase_changed)
	_lobby.pressed.connect(Game.host_continue)
	_on_phase_changed(Game.phase)


func _on_phase_changed(phase: Game.Phase) -> void:
	if phase != Game.Phase.FINAL:
		return
	var order := Game.ranking()
	if order.is_empty():
		return
	_winner.text = tr("%s wins!") % Net.player_name(order[0])
	_winner.add_theme_color_override("font_color", Net.player_color(order[0]))
	var rows := _rows.get_children()
	for i in rows.size():
		var row := rows[i] as PlayerRow
		if i < order.size():
			row.set_player(order[i], _ordinal(i + 1), str(Game.score_of(order[i])))
		else:
			row.visible = false
	_lobby.visible = Net.is_host()
	_wait.text = "" if Net.is_host() else "Waiting for the host"
	_give_reward(order.find(Net.local_id()), order.size())
	Sfx.play("win_fanfare")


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


func _give_reward(rank: int, player_count: int) -> void:
	var hat_id := Cosmetics.roll_reward(maxi(rank, 0), player_count, Profile.unlocked_hats)
	var rarity := Cosmetics.hat_rarity(hat_id)
	var is_new := Profile.unlock_hat(hat_id)
	_reward_name.text = "%s (%s)" % [tr(Cosmetics.hat_name(hat_id)), tr(Cosmetics.RARITY_NAMES[rarity])]
	_reward_name.add_theme_color_override("font_color", (Cosmetics.RARITY_COLORS[rarity] as Color).darkened(0.25))
	_reward_hint.text = "" if is_new else "Already owned"
	_reward_hint.visible = not is_new
