class_name HackCaptchaTile
extends Resource
## Une image possible du hack "Captcha", avec les etiquettes de ce qu'elle contient.
## La liste des images est dans captcha.tscn (propriete `tiles`) ; une consigne du
## captcha designe une etiquette (voir `prompts` dans la meme scene).

@export var texture: Texture2D
## Ce que contient l'image, par exemple ["pate"] ou ["chat", "louche"].
@export var tags: PackedStringArray = PackedStringArray()
