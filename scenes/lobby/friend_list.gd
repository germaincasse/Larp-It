class_name FriendList
extends ItemList
## Liste d'amis Steam avec leur photo de profil (menu "Rejoindre un ami", invitations du lobby).
## Les photos arrivent apres coup (SteamService.avatar_loaded) : une silhouette les attend.

## Icone affichee tant que la photo de l'ami n'est pas arrivee.
@export var placeholder: Texture2D

## Ligne de chaque ami : compte Steam -> index dans la liste.
var _rows: Dictionary = {}


func _ready() -> void:
	SteamService.avatar_loaded.connect(_on_avatar_loaded)


## Remplit la liste avec `friends` ([{ "id", "name", ... }]). Chaque ligne garde en metadonnee
## la valeur de `meta_key` (le compte, ou le salon a rejoindre). Liste vide : `empty_text`, grise.
func fill(friends: Array[Dictionary], meta_key: String, empty_text: String) -> void:
	clear()
	_rows.clear()
	for friend in friends:
		var user_id := int(friend["id"])
		var index := add_item(Net.clean_name(str(friend["name"])), placeholder)
		set_item_metadata(index, friend.get(meta_key))
		set_item_icon_modulate(index, Color(1, 1, 1, 0.4))
		_rows[user_id] = index
		SteamService.request_avatar(user_id)
	if item_count == 0:
		add_item(tr(empty_text))
		set_item_disabled(0, true)


func _on_avatar_loaded(user_id: int, texture: Texture2D) -> void:
	if not _rows.has(user_id):
		return
	var index: int = _rows[user_id]
	if index < item_count:
		set_item_icon(index, texture)
		set_item_icon_modulate(index, Color.WHITE)
