extends OsWindow
## Fenetre "Brief" : rappelle au joueur le theme et son sujet. Rien d'autre.

@onready var _theme_label: Label = %ThemeLabel
@onready var _subject_label: Label = %SubjectLabel


func _ready() -> void:
	super()
	Game.brief_changed.connect(refresh)
	refresh()


func refresh() -> void:
	_theme_label.text = Game.theme
	_subject_label.text = Game.subject
