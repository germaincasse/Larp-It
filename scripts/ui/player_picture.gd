class_name PlayerPicture
extends TextureRect
## Photo de profil Steam d'un joueur, en rond par-dessus sa pastille (ou son icone). La pastille
## reste visible tant que la photo n'est pas arrivee, et pour qui n'en a pas (bot, sans Steam).

const _CIRCLE := preload("res://assets/ui/circle_material.tres")

var _user_id := 0


## Pose (ou met a jour) la photo de `player_id` sur `dot`. 0 : joueur anonyme, pastille seule.
static func put(dot: Control, player_id: int) -> void:
	var picture := dot.get_node_or_null(^"PlayerPicture") as PlayerPicture
	if picture == null:
		picture = PlayerPicture.new()
		picture.name = "PlayerPicture"
		dot.add_child(picture)
		dot.move_child(picture, 0)  # sous le voyant d'etat du lobby
	picture._show_user(int(Net.players.get(player_id, {}).get("steam_id", 0)))


func _init() -> void:
	material = _CIRCLE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	SteamService.avatar_loaded.connect(_on_avatar_loaded)


func _show_user(user_id: int) -> void:
	if user_id != _user_id:
		_user_id = user_id
		texture = null
	# Redemandee tant qu'elle manque : Steam peut ne pas encore connaitre un joueur qui arrive.
	if texture == null and user_id > 0:
		SteamService.request_avatar(user_id)


func _on_avatar_loaded(user_id: int, loaded: Texture2D) -> void:
	if user_id == _user_id:
		texture = loaded
