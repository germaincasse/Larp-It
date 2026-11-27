extends TextEdit
## Bloc-notes : ce que le joueur ecrit ici est garde dans Game.notes et reaffiche
## sur son pense-bete pendant son expose.


func _ready() -> void:
	text = Game.notes
	text_changed.connect(_on_text_changed)


func _on_text_changed() -> void:
	Game.notes = text
	Sfx.play_random("key_type", 3, -16.0)
