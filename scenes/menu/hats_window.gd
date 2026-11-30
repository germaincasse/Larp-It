class_name HatsWindow
extends OsWindow
## Collection de chapeaux, ouverte en cliquant sur l'ilot du profil (menu principal) :
## niveau et barre d'XP, tete (emoji) et couleur du joueur, liste des chapeaux (les
## verrouilles affichent leur niveau), apercu 3D de l'avatar coiffe du chapeau choisi, et
## bouton pour le porter.

const CIRCLE_MATERIAL := preload("res://assets/ui/circle_material.tres")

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
## Tete et couleur, comme dans le salon (lobby_ui) : liste des emojis, une pastille par couleur.
var _face: OptionButton
var _swatches: Array[Button] = []


func _ready() -> void:
	super()
	_list.item_selected.connect(_show_hat)
	_wear.pressed.connect(_on_wear)
	opened.connect(refresh)
	_avatar.name_shown = false
	_build_look_row()
	set_process(false)


func _build_look_row() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	var face_label := Label.new()
	face_label.text = "Face"
	row.add_child(face_label)
	_face = OptionButton.new()
	_face.custom_minimum_size.x = 220
	_face.focus_mode = Control.FOCUS_NONE
	# Reglages du menu de tete du salon : icone a taille de texte, emoji en couleurs reelles.
	_face.add_theme_constant_override("icon_max_width", 36)
	for state in ["normal", "focus", "pressed", "hover", "hover_pressed"]:
		_face.add_theme_color_override("icon_%s_color" % state, Color.WHITE)
	for emoji_id: String in Emojis.FACES:
		_face.add_icon_item(Emojis.texture(emoji_id), tr(Emojis.emoji_name(emoji_id)))
		_face.get_popup().set_item_icon_max_width(_face.item_count - 1, 36)
	_face.item_selected.connect(func(index: int) -> void:
		Profile.set_emoji(Emojis.FACES.keys()[index])
		_avatar.emoji = Profile.emoji)
	row.add_child(_face)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var color_label := Label.new()
	color_label.text = "Color"
	row.add_child(color_label)
	var group := ButtonGroup.new()
	for i in Net.PLAYER_COLORS.size():
		var swatch := Button.new()
		swatch.custom_minimum_size = Vector2(44, 44)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		swatch.focus_mode = Control.FOCUS_NONE
		swatch.theme_type_variation = &"GhostButton"
		swatch.toggle_mode = true
		swatch.button_group = group
		var dot := ColorRect.new()
		dot.material = CIRCLE_MATERIAL
		dot.color = Net.PLAYER_COLORS[i]
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		dot.set_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 7)
		swatch.add_child(dot)
		swatch.pressed.connect(func() -> void:
			Profile.set_look(i, Profile.hat)
			_avatar.player_color = Net.PLAYER_COLORS[i])
		row.add_child(swatch)
		_swatches.append(swatch)
	_count.add_sibling(row)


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
	_face.select(Emojis.FACES.keys().find(Emojis.valid(Profile.emoji)))
	# Couleur -1 (l'hote choisira) : aucune pastille cochee, l'apercu montre la premiere.
	for i in _swatches.size():
		_swatches[i].set_pressed_no_signal(i == Profile.color_index)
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
