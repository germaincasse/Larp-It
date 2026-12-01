extends RefCounted
## Donnees Steam inventees (version de dev, --fake-steam) : amis, avatars et salons publics,
## pour voir les listes du menu et du lobby sans Steam (captures, tests). SteamService les
## sert a la place de Steam ; rien de tout ca n'existe dans une version publiee.

const _FRIEND_NAMES: PackedStringArray = ["Alex", "Bea", "Chloe", "Dimitri", "Elif", "Farid", "Giorgi", "Hana"]
const _LOBBIES: Array = [
	["Nino", 3, "en", "GE", 48], ["Lucie", 5, "fr", "FR", 72], ["Kenji", 2, "ja", "JP", 210],
	["Marta", 7, "es", "ES", 85], ["Pawel", 1, "pl", "PL", 60], ["Joao", 4, "pt_BR", "BR", 190],
	["Sasha", 6, "ru", "RU", -1], ["Jonas", 2, "de", "DE", 55],
]


## Amis : { "id", "name", "lobby" } ; un sur deux est dans un salon du jeu.
static func friends() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for i in _FRIEND_NAMES.size():
		list.append({"id": 76561190000000000 + i, "name": _FRIEND_NAMES[i], "lobby": 109775240000000000 + i if i % 2 == 0 else 0})
	return list


## Salons publics, avec les champs de SteamService._lobby_entry.
static func lobbies() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for i in _LOBBIES.size():
		var row: Array = _LOBBIES[i]
		list.append({"id": 109775240000000100 + i, "host": row[0], "players": row[1], "max": 8,
			"lang": row[2], "region": row[3], "ping": row[4]})
	return list


## Avatar invente : un fond colore et une silhouette claire, different pour chaque compte.
static func avatar(user_id: int) -> Texture2D:
	const SIZE := 64
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color.from_ok_hsl(fposmod(float(user_id % 97) * 0.137, 1.0), 0.6, 0.45))
	var center := Vector2(SIZE / 2.0, SIZE * 0.4)
	for y in SIZE:
		for x in SIZE:
			var point := Vector2(x, y)
			var head := point.distance_to(center) < SIZE * 0.18
			var body := point.distance_to(Vector2(SIZE / 2.0, SIZE * 1.05)) < SIZE * 0.42
			if head or body:
				image.set_pixel(x, y, Color(1, 1, 1, 0.85))
	return ImageTexture.create_from_image(image)
