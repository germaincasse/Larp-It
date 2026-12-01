class_name LookPanel
extends OsWindow
## Petit panneau de personnalisation du lobby, a cote de l'avatar du joueur (la camera du
## lobby le cadre) : couleur (pastilles de la palette), chapeau, tete (emoji).
## Chaque choix part a l'hote (Net.request_look), qui refuse une couleur deja portee : les
## pastilles des autres joueurs sont ternies et ne se cliquent pas.

@onready var _colors: ColorGrid = %ColorGrid
@onready var _hat_option: OptionButton = %HatOption
@onready var _emoji_option: OptionButton = %EmojiOption

var _hat_ids: Array[String] = []


func _ready() -> void:
	super()
	_colors.color_picked.connect(_on_color_picked)
	_hat_option.item_selected.connect(_on_hat_selected)
	_emoji_option.item_selected.connect(_on_emoji_selected)
	for emoji_id: String in Emojis.FACES:
		_emoji_option.add_icon_item(Emojis.texture(emoji_id), tr(Emojis.emoji_name(emoji_id)))
		_emoji_option.get_popup().set_item_icon_max_width(_emoji_option.item_count - 1, 36)
	_emoji_option.select(Emojis.FACES.keys().find(Profile.emoji))
	Profile.changed.connect(_fill_hats)
	Net.players_changed.connect(_show_network_colors)
	_fill_hats()
	_show_network_colors()


## Pastille cochee tout de suite (pas d'attente de l'hote) ; la liste des joueurs qui revient
## la remet en place si l'hote a refuse (un autre l'a prise au meme moment).
func _on_color_picked(index: int) -> void:
	Profile.set_color_index(index)
	_colors.show_state(index, _taken_colors())
	Net.request_look(index, Profile.hat, Profile.emoji)


## Couleur retenue par l'hote, et celles des autres joueurs (indisponibles).
func _show_network_colors() -> void:
	if not Net.is_active() or not Net.players.has(Net.local_id()):
		return
	_colors.show_state(Net.player_color_index(Net.local_id()), _taken_colors())


func _taken_colors() -> Array[int]:
	var taken: Array[int] = []
	for id: int in Net.players:
		if id != Net.local_id():
			taken.append(Net.player_color_index(id))
	return taken


func _fill_hats() -> void:
	_hat_ids = [""]
	_hat_option.clear()
	_hat_option.add_item(tr("No hat"))
	# Tous les chapeaux sont listes ; ceux d'un niveau superieur sont grises.
	for hat_id: String in Cosmetics.HATS:
		_hat_ids.append(hat_id)
		var owned := Profile.owns_hat(hat_id)
		var detail := tr(Cosmetics.RARITY_NAMES[Cosmetics.hat_rarity(hat_id)]) if owned \
				else tr("locked, level %d") % Cosmetics.hat_level(hat_id)
		_hat_option.add_item("%s (%s)" % [tr(Cosmetics.hat_name(hat_id)), detail])
		_hat_option.set_item_disabled(_hat_ids.size() - 1, not owned)
	_hat_option.select(maxi(_hat_ids.find(Profile.hat), 0))
	_hat_option.tooltip_text = tr("Level %d") % Profile.level() + "  ·  %d XP" % Profile.xp


func _on_hat_selected(index: int) -> void:
	Sfx.play("ui_click")
	Profile.set_hat(_hat_ids[index])
	Net.request_look(-1, Profile.hat, Profile.emoji)


func _on_emoji_selected(index: int) -> void:
	Sfx.play("ui_click")
	Profile.set_emoji(Emojis.FACES.keys()[index])
	Net.request_look(-1, Profile.hat, Profile.emoji)
