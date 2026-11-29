class_name ChatMessage
extends RichTextLabel
## Une ligne du chat du direct : le nom de l'auteur en couleur, puis son message. Les mots
## qui sont des emotes Twitch / 7TV / BTTV (voir l'autoload Twitch) deviennent des images.

## Duree de l'apparition, en secondes.
@export var fade_time: float = 0.2
## Hauteur des emotes dans le texte, en pixels.
@export var emote_height: int = 28


## `emotes` : mot -> url d'une image chargee par l'autoload Twitch. `icon` : image de la
## chaine Twitch de l'auteur, devant son nom (quand plusieurs chaines sont lues).
func setup(author: String, message: String, color: Color = Color.WHITE, emotes: Dictionary = {},
		icon: Texture2D = null) -> void:
	# Un nom trop sombre serait illisible sur le fond du chat : on l'eclaircit.
	var readable := color.lightened(0.35) if color.get_luminance() < 0.45 else color
	clear()
	if icon != null:
		add_image(icon, emote_height, emote_height)
		add_text(" ")
	push_bold()
	push_color(readable)
	add_text(author)
	pop()
	pop()
	add_text(" ")
	# add_text n'interprete pas de balises : un message ne peut pas se mettre en forme.
	for word in message.split(" "):
		var image: Texture2D = Twitch.texture(emotes[word]) if emotes.has(word) else null
		if image != null:
			add_text(" ")
			add_image(image, 0, emote_height)
		else:
			add_text(" " + word)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, fade_time)
