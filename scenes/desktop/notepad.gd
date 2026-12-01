extends TextEdit
## Bloc-notes : ce que le joueur ecrit ici est garde dans Game.notes et reaffiche
## sur son pense-bete pendant son expose.

## Mode miroir (console du larpeur, ScreenMirror) : affiche les notes d'un autre joueur,
## sans jamais toucher a Game.notes ni faire de bruit.
@export var remote_view: bool = false


func _ready() -> void:
	# Pas de editable = false : le texte passerait en gris. Le miroir ne recoit ni souris
	# ni clavier (voir screen_mirror.tscn).
	if remote_view:
		return
	text = Game.notes
	text_changed.connect(_on_text_changed)


func _on_text_changed() -> void:
	Game.notes = text
	Sfx.play_random("key_type", 3, -16.0)
