class_name HatsWindow
extends OsWindow
## Personnalisation du joueur, version en liste (remplacee dans le menu par CustomiseWindow,
## en carrousels ; gardee de cote, visible dans la galerie UI) :
## niveau et barre d'XP, tete (emoji) et couleur du joueur, liste des chapeaux (les
## verrouilles affichent leur niveau), apercu 3D de l'avatar coiffe du chapeau choisi, et
## bouton pour le porter.

@onready var _level: Label = %LevelLabel
@onready var _xp_bar: ProgressBar = %XpBar
@onready var _xp: Label = %XpLabel
@onready var _count: Label = %CountLabel
@onready var _list: ItemList = %HatList
@onready var _avatar: Avatar = %Avatar
@onready var _name: Label = %HatName
@onready var _info: Label = %HatInfo
@onready var _wear: Button = %WearButton
## Tete et couleur, comme dans le salon (LookPanel) : liste des emojis, grille de la palette.
@onready var _face: OptionButton = %FaceOption
@onready var _colors: ColorGrid = %ColorGrid

## Identifiant de chaque ligne de la liste ("" = aucun chapeau).
var _ids: Array[String] = []
var _spin := 0.0


func _ready() -> void:
	super()
	# Pastille d'appli Office : baguette blanche sur carre ambre, comme le bouton Customise du menu.
	icon = Office.square_icon(Office.AMBER, 30, preload("res://assets/icons/lucide/wand-sparkles.svg"))
	_list.item_selected.connect(_show_hat)
	_wear.pressed.connect(_on_wear)
	opened.connect(refresh)
	_avatar.name_shown = false
	_build_look_row()
	set_process(false)


func _build_look_row() -> void:
	for emoji_id: String in Emojis.FACES:
		_face.add_icon_item(Emojis.texture(emoji_id), tr(Emojis.emoji_name(emoji_id)))
		_face.get_popup().set_item_icon_max_width(_face.item_count - 1, 36)
	_face.item_selected.connect(func(index: int) -> void:
		Sfx.play("ui_click")
		Profile.set_emoji(Emojis.FACES.keys()[index])
		_avatar.emoji = Profile.emoji)
	# Hors partie, aucune couleur n'est prise : l'hote ne la refusera qu'en salon, si un
	# autre joueur la porte deja.
	_colors.color_picked.connect(func(index: int) -> void:
		Profile.set_color_index(index)
		_avatar.player_color = Profile.look_color()
		_colors.show_state(index))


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
	_avatar.player_color = Profile.look_color()
	_avatar.emoji = Profile.emoji
	_face.select(Emojis.FACES.keys().find(Emojis.valid(Profile.emoji)))
	_colors.show_state(Profile.color_index())  # -1 (pas encore choisie) : aucune cochee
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
			_list.set_item_custom_fg_color(row, Office.GREY)  # verrouille : gris, plus clair que les chapeaux obtenus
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
	Profile.set_hat(_ids[index])
	_show_hat(index)
