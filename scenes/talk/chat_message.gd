class_name ChatMessage
extends RichTextLabel
## Une ligne du chat du direct, en carte claire (maquette B-Stage) : le nom de l'auteur en
## couleur, son message dessous. Les mots qui sont des emotes Twitch / 7TV / BTTV (voir
## l'autoload Twitch) deviennent des images.

## Duree de l'apparition, en secondes.
@export var fade_time: float = 0.2
## Hauteur des emotes dans le texte, en pixels.
@export var emote_height: int = 28


func _ready() -> void:
	add_theme_stylebox_override("normal", Office.box(Color(0.961, 0.965, 0.973, 0.96), 15, Office.BORDER, 2, Vector2(18, 12)))
	add_theme_color_override("default_color", Office.INK)
	add_theme_font_override("normal_font", Office.font(400))
	add_theme_font_override("bold_font", Office.font(600))


## `emotes` : mot -> url d'une image chargee par l'autoload Twitch. `icon` : image de la
## chaine Twitch de l'auteur, devant son nom (quand plusieurs chaines sont lues).
func setup(author: String, message: String, color: Color = Color.WHITE, emotes: Dictionary = {},
		icon: Texture2D = null) -> void:
	# Un nom trop pale serait illisible sur la carte claire : on l'assombrit.
	var readable := color
	while readable.get_luminance() > 0.42:
		readable = readable.darkened(0.1)
	clear()
	if icon != null:
		add_image(icon, emote_height, emote_height)
		add_text(" ")
	push_bold()
	push_color(readable)
	add_text(author)
	pop()
	pop()
	add_text("\n")
	# add_text n'interprete pas de balises : un message ne peut pas se mettre en forme.
	var first := true
	for word in message.split(" "):
		if not first:
			add_text(" ")
		first = false
		var image: Texture2D = Twitch.texture(emotes[word]) if emotes.has(word) else null
		if image != null:
			add_image(image, 0, emote_height)
		else:
			add_text(word)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, fade_time)
