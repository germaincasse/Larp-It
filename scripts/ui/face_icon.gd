class_name FaceIcon
extends RefCounted
## Visage d'un joueur pour l'interface, tel que sur la tete de son avatar : une boule a sa
## couleur et les traits de son emoji, sans le rond jaune de l'emoji entier (retour du
## playtest du 2026-12). Sur un TextureRect : materiau assets/ui/face_icon_material.tres,
## texture = traits du visage, self_modulate = couleur du joueur.

const MATERIAL := preload("res://assets/ui/face_icon_material.tres")


## Habille `rect` du visage `emoji_id` sur une boule de couleur `color` (garde son alpha).
static func put(rect: TextureRect, emoji_id: String, color: Color) -> void:
	rect.material = MATERIAL
	rect.texture = Emojis.face_texture(emoji_id)
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rect.self_modulate = Color(color, rect.self_modulate.a)


## Visage du joueur `player_id`.
static func put_player(rect: TextureRect, player_id: int) -> void:
	put(rect, Net.player_emoji(player_id), Net.player_color(player_id))


## Meme visage en image (`size` pixels de cote), pour les listes qui n'acceptent qu'une
## icone (OptionButton). Que des operations d'Image (rapides) : les traits sont poses a plat,
## a peu pres a la taille de la projection du shader (ecart invisible a cette taille).
static func bake(emoji_id: String, color: Color, size: int = 48) -> ImageTexture:
	var detail := size * 2  # dessine en double, puis reduit : bord du disque lisse
	var ball := Image.create_empty(detail, detail, false, Image.FORMAT_RGBA8)
	ball.fill(Color(color, 1.0))
	ball.blend_rect(_shade(detail), Rect2i(0, 0, detail, detail), Vector2i.ZERO)
	var image := Image.create_empty(detail, detail, false, Image.FORMAT_RGBA8)
	image.blit_rect_mask(ball, _shade(detail), Rect2i(0, 0, detail, detail), Vector2i.ZERO)
	var features := _features(emoji_id, detail)
	if features != null:
		var margin := (features.get_width() - detail) >> 1
		image.blend_rect(features, Rect2i(margin, margin, detail, detail), Vector2i.ZERO)
	image.resize(size, size, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(image)


static var _shades: Dictionary = {}
static var _feature_images: Dictionary = {}


## Disque noir dont l'opacite monte vers le bord (assombrissement de la boule, comme le
## shader) ; sert aussi de masque du disque (alpha non nul partout dedans).
static func _shade(detail: int) -> Image:
	if _shades.has(detail):
		return _shades[detail]
	var shade := Image.create_empty(detail, detail, false, Image.FORMAT_RGBA8)
	for y in detail:
		for x in detail:
			var r := ((Vector2(x + 0.5, y + 0.5) / detail - Vector2(0.5, 0.5)) * 2.0).length()
			if r <= 1.0:
				shade.set_pixel(x, y, Color(0, 0, 0, maxf(0.14 * r * r, 1.0 / 255.0)))
	_shades[detail] = shade
	return shade


## Traits du visage a l'echelle : le rayon du visage de l'image (0.335) tombe aux trois quarts
## du disque, comme sur la tete vue de face.
static func _features(emoji_id: String, detail: int) -> Image:
	var key := "%s/%d" % [Emojis.valid(emoji_id), detail]
	if _feature_images.has(key):
		return _feature_images[key]
	var image := Emojis.face_texture(emoji_id).get_image()
	if image == null:
		return null
	if image.is_compressed():
		image.decompress()
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	var width := roundi(detail * 1.125)
	image.resize(width, width, Image.INTERPOLATE_LANCZOS)
	_feature_images[key] = image
	return image
