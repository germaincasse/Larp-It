class_name ColorGrid
extends GridContainer
## Grille de pastilles de la palette des joueurs (Net.PLAYER_COLORS), meme grille dans le lobby
## (LookPanel) et dans la collection de chapeaux du menu (HatsWindow). La Nieme pastille de la
## scene est la Nieme couleur de la palette : une couleur se designe par son index.

## Une pastille libre a ete cliquee. Le parent decide (l'hote valide dans le lobby).
signal color_picked(index: int)

var _swatches: Array[ColorSwatch] = []


func _ready() -> void:
	for child in get_children():
		var swatch := child as ColorSwatch
		if swatch != null:
			_swatches.append(swatch)
	# Une pastille sans couleur dans la palette (scene pas a jour) reste cachee.
	for i in _swatches.size():
		var used := i < Net.PLAYER_COLORS.size()
		_swatches[i].visible = used
		if used:
			_swatches[i].swatch_color = Net.PLAYER_COLORS[i]
			_swatches[i].pressed.connect(_on_swatch_pressed.bind(i))


## `selected` : index de la couleur du joueur (-1 : aucune). `taken` : index portes par d'autres.
func show_state(selected: int, taken: Array[int] = []) -> void:
	for i in _swatches.size():
		_swatches[i].show_state(i == selected, i in taken)


func _on_swatch_pressed(index: int) -> void:
	Sfx.play("ui_click")
	color_picked.emit(index)
