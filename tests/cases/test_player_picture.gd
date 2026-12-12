extends "res://tests/test_case.gd"
## Photo Steam sur la pastille d'un joueur : visible si le compte en a une, absente pour un bot,
## et retiree quand la pastille devient anonyme (VPN ON).


func test_picture_follows_player() -> void:
	var net := autoload("Net")
	var steam := autoload("SteamService")
	var saved_players: Dictionary = net.players
	net.players = {1: {"steam_id": 42}, 2: {"steam_id": 0, "bot": true}}
	var photo := PlaceholderTexture2D.new()
	var dot := Office.dot(Color.RED, 20)
	PlayerPicture.put(dot, 1)
	var picture := dot.get_node("PlayerPicture") as TextureRect
	ok(picture.texture == null, "rien tant que la photo n'est pas arrivee")
	steam.avatar_loaded.emit(7, photo)
	ok(picture.texture == null, "la photo d'un autre compte est ignoree")
	steam.avatar_loaded.emit(42, photo)
	eq(picture.texture, photo, "la photo du joueur s'affiche")
	PlayerPicture.put(dot, 0)
	ok(picture.texture == null, "anonyme : plus de photo")
	PlayerPicture.put(dot, 2)
	ok(picture.texture == null, "bot : pastille seule")
	eq(dot.get_child_count(), 1, "une seule photo par pastille")
	dot.free()
	net.players = saved_players
