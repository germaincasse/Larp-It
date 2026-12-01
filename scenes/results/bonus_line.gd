class_name BonusLine
extends HBoxContainer
## Une etoile bonus de l'ecran final : son nom et ses points, ce qui l'a value et ses gagnants.


@onready var _title: Label = %Title
@onready var _detail: Label = %Detail


## `bonus` : une entree de Game.bonuses, { "id", "winners" }.
func setup(bonus: Dictionary) -> void:
	var def := BonusStars.find(str(bonus["id"]))
	var names: PackedStringArray = []
	for id: int in bonus["winners"]:
		names.append(Net.player_name(id))
	_title.text = "%s  +%d" % [tr(def.get("name", "")), BonusStars.POINTS]
	_detail.text = "%s  ·  %s" % [tr(def.get("text", "")), ", ".join(names)]
	visible = true
