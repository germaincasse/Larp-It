class_name HatsWindow
extends OsWindow
## Collection de chapeaux, ouverte en cliquant sur l'ilot du profil (menu principal) :
## niveau et barre d'XP, liste des chapeaux (les verrouilles affichent leur niveau),
## apercu 3D de l'avatar coiffe du chapeau choisi, et bouton pour le porter.

@onready var _level: Label = %LevelLabel
@onready var _xp_bar: ProgressBar = %XpBar
@onready var _xp: Label = %XpLabel
@onready var _count: Label = %CountLabel
@onready var _list: ItemList = %HatList
@onready var _avatar: Avatar = %Avatar
@onready var _name: Label = %HatName
@onready var _info: Label = %HatInfo
@onready var _wear: Button = %WearButton

## Identifiant de chaque ligne de la liste ("" = aucun chapeau).
var _ids: Array[String] = []
var _spin := 0.0


func _ready() -> void:
	super()
	_list.item_selected.connect(_show_hat)
	_wear.pressed.connect(_on_wear)
	opened.connect(refresh)
	_avatar.get_node(^"NameLabel").visible = false
	set_process(false)


func _process(delta: float) -> void:
	# L'avatar se balance doucement pour montrer le chapeau sous plusieurs angles.
	_spin += delta
	_avatar.rotation.y = PI + sin(_spin * 0.8) * 0.6


## Remplit la fenetre a partir du profil (a chaque ouverture).
func refresh() -> void:
	var level := Profile.level()
	var base: int = Cosmetics.LEVEL_XP[level - 1]
	var next := Cosmetics.next_level_xp(level)
	_level.text = tr("Level %d") % level
	_xp_bar.max_value = maxi(next - base, 1) if next >= 0 else 1
	_xp_bar.value = Profile.xp - base if next >= 0 else 1
	_xp.text = "%d / %d XP" % [Profile.xp, next] if next >= 0 else tr("Max level")
	_avatar.player_color = Net.PLAYER_COLORS[maxi(Profile.color_index, 0) % Net.PLAYER_COLORS.size()]
	_avatar.emoji = Profile.emoji
	_ids = [""]
	_list.clear()
	_list.add_item(tr("No hat"))
	var owned := 0
	for hat_id: String in Cosmetics.HATS:
		_ids.append(hat_id)
		var row := _list.add_item(tr(Cosmetics.hat_name(hat_id)))
		if Profile.owns_hat(hat_id):
			owned += 1
		else:
			_list.set_item_text(row, "%s  ·  %s" % [tr(Cosmetics.hat_name(hat_id)), tr("Level %d") % Cosmetics.hat_level(hat_id)])
			_list.set_item_custom_fg_color(row, Color(1, 1, 1, 0.35))
	_count.text = tr("%d / %d hats") % [owned, Cosmetics.HATS.size()]
	var current := maxi(_ids.find(Profile.hat), 0)
	_list.select(current)
	_list.ensure_current_is_visible()
	_show_hat(current)
	set_process(true)


func close() -> void:
	super()
	set_process(false)


func _show_hat(index: int) -> void:
	var hat_id := _ids[index]
	_avatar.set_hat(StringName(hat_id))
	_name.text = tr(Cosmetics.hat_name(hat_id))
	var owned := Profile.owns_hat(hat_id)
	if hat_id.is_empty():
		_info.text = ""
	elif owned:
		_info.text = tr(Cosmetics.RARITY_NAMES[Cosmetics.hat_rarity(hat_id)])
	else:
		_info.text = tr("Unlocks at level %d") % Cosmetics.hat_level(hat_id)
	_wear.disabled = not owned or hat_id == Profile.hat
	_wear.text = tr("Wearing") if owned and hat_id == Profile.hat else tr("Wear")


func _on_wear() -> void:
	var index := _list.get_selected_items()[0] if _list.is_anything_selected() else 0
	Sfx.play("ui_click")
	Profile.set_look(Profile.color_index, _ids[index])
	_show_hat(index)
