class_name ScoreRow
extends HBoxContainer
## Une ligne du tableau des scores (ScoreBoard) : le joueur, une case par source de points
## (Game.SCORE_PARTS, noeud du meme nom en majuscule dans Cells), puis son total, qui monte a
## mesure que les cases se remplissent. Le tableau pilote l'animation, la ligne ne fait
## qu'afficher.

const POSITIVE := Color(0.075, 0.525, 0.235)
const NEGATIVE := Color(0.761, 0.122, 0.173)
## Case a zero : un point discret plutot qu'un "+0", pour que l'oeil aille aux vrais points.
const EMPTY := Color(0.106, 0.118, 0.141, 0.22)

var player_id := 0
## Score avant les points devoiles (debut de la manche ; 0 pour toute la partie).
var start_total := 0
var _parts: Dictionary = {}
## Somme des cases deja remplies.
var _landed := 0

@onready var _rank: Label = %Rank
@onready var _swatch: ColorRect = %Swatch
@onready var _emoji: TextureRect = %Emoji
@onready var _name: Label = %Name
@onready var _cells: HBoxContainer = %Cells
@onready var _total: Label = %Total


## `parts` : source -> points (Game.SCORE_PARTS). Les cases partent vides.
func setup(id: int, start: int, parts: Dictionary) -> void:
	player_id = id
	start_total = start
	_parts = parts
	_landed = 0
	_swatch.color = Net.player_color(id)
	PlayerPicture.put(_swatch, id)
	_emoji.texture = Emojis.texture(Net.player_emoji(id))
	_name.text = Net.player_name(id)
	_name.add_theme_color_override("font_color", Net.player_text_color(id))
	_rank.text = ""
	_rank.visible = false
	for label: Label in _cells.get_children():
		label.text = ""
	_total.text = str(start)
	visible = true


func value_of(part: String) -> int:
	return int(_parts.get(part, 0))


func final_total() -> int:
	var total := start_total
	for part: String in Game.SCORE_PARTS:
		total += value_of(part)
	return total


func cell(part: String) -> Label:
	return _cells.get_node_or_null(NodePath(part.capitalize())) as Label


## N'affiche que les colonnes `shown` (les sources qui rapportent quelque chose a quelqu'un).
func show_parts(shown: Array[String]) -> void:
	for part: String in Game.SCORE_PARTS:
		var label := cell(part)
		if label != null:
			label.visible = part in shown


## Le compteur de la case monte : `progress` va de 0 a 1.
func count(progress: float, part: String) -> void:
	var value := roundi(value_of(part) * progress)
	_write(cell(part), value)
	_total.text = str(start_total + _landed + value)


## La case est pleine : valeur definitive, petit rebond si elle rapporte quelque chose.
func land(part: String, animate: bool = true) -> void:
	var value := value_of(part)
	_landed += value
	var label := cell(part)
	_write(label, value)
	_total.text = str(start_total + _landed)
	if animate and value != 0 and label != null:
		pop(label, 1.35)
		pop(_total, 1.15)


## Colonne de la place ("1st"...) : reservee des le depart, remplie au classement.
func show_rank(enabled: bool) -> void:
	_rank.visible = enabled
	_rank.text = ""


func set_rank(text: String) -> void:
	_rank.text = text


func _write(label: Label, value: int) -> void:
	if label == null:
		return
	if value == 0:
		label.text = "·"
		label.add_theme_color_override("font_color", EMPTY)
	else:
		label.text = "%+d" % value
		label.add_theme_color_override("font_color", POSITIVE if value > 0 else NEGATIVE)


## Rebond d'un element de l'interface (jamais d'un objet du monde).
static func pop(control: Control, peak: float) -> void:
	control.pivot_offset = control.size / 2.0
	var tween := control.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	control.scale = Vector2.ONE * peak
	tween.tween_property(control, "scale", Vector2.ONE, 0.3)
