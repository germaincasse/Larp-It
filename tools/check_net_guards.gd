extends SceneTree
## Verifie les protections reseau : en-tete JPEG (images geantes), noms piegeux, anti-flood.
## Lancer : godot --headless --path . -s res://tools/check_net_guards.gd

var _frames := 0


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false  # les autoloads (Game, Net) sont prets a la premiere image
	var game: Node = root.get_node("Game")
	var net: Node = root.get_node("Net")

	# Une vraie image passe, avec sa taille lue dans l'en-tete.
	var image := Image.create_empty(320, 180, false, Image.FORMAT_RGB8)
	image.fill(Color.ORANGE)
	var jpg := image.save_jpg_to_buffer(0.8)
	assert(game.jpg_size(jpg) == Vector2i(320, 180))
	assert(game.is_safe_jpg(jpg))
	# Meme fichier, en-tete truque a 60000 x 60000 : refuse sans etre decode.
	var bomb := jpg.duplicate()
	var sof := _find_sof(bomb)
	assert(sof > 0)
	bomb.encode_u16(sof + 5, 0x60EA)  # big endian 0xEA60 = 60000
	bomb.encode_u16(sof + 7, 0x60EA)
	assert(game.jpg_size(bomb) == Vector2i(60000, 60000))
	assert(not game.is_safe_jpg(bomb))
	# Octets quelconques, vide, tronque.
	assert(not game.is_safe_jpg(PackedByteArray()))
	assert(not game.is_safe_jpg(PackedByteArray([0xFF, 0xD8, 0xFF])))
	assert(not game.is_safe_jpg("not a jpeg at all".to_utf8_buffer()))
	assert(not game.is_safe_jpg(jpg.slice(0, sof + 4)))

	# Noms : caracteres invisibles, retour a la ligne, texte inverse (U+202E), trop long.
	assert(net.clean_name("Bob" + String.chr(0x202E) + "gnp.exe") == "Bobgnp.exe")
	assert(net.clean_name("a" + String.chr(10) + "b" + String.chr(9) + "c" + String.chr(0x200B) + "d") == "abcd")
	assert(net.clean_name("  Alice  ") == "Alice")
	assert(net.clean_name("x".repeat(50)).length() == 20)
	assert(net.clean_name("Zoë 李") == "Zoë 李")

	# MP3 de l'enceinte : octets quelconques, vide, en-tete seul, trop gros -> refuses sans planter.
	assert(game.mp3_stream(PackedByteArray()) == null)
	assert(game.mp3_stream("not an mp3 at all".to_utf8_buffer()) == null)
	assert(game.mp3_stream(PackedByteArray([0x49, 0x44, 0x33, 0x04, 0, 0, 0, 0, 0, 0])) == null)
	var huge := PackedByteArray()
	huge.resize(game.MAX_MP3_BYTES + 1)
	huge[0] = 0xFF
	huge[1] = 0xFB
	assert(game.mp3_stream(huge) == null)

	# Anti-flood : au-dela de la limite par seconde, les messages sont refuses.
	var flooded := 0
	for i in 200:
		if game.is_flooding(42, &"test", 120):
			flooded += 1
	assert(flooded == 80)
	assert(not game.is_flooding(43, &"test", 120))  # chaque joueur a son compteur
	print("check_net_guards: OK")
	return true


## Position du marqueur SOF0 (FF C0) d'un JPEG de Godot.
func _find_sof(bytes: PackedByteArray) -> int:
	for i in bytes.size() - 1:
		if bytes[i] == 0xFF and bytes[i + 1] == 0xC0:
			return i
	return -1
