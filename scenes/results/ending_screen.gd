class_name EndingScreen
extends HBoxContainer
## Tout dernier ecran de la partie : le podium se devoile lentement (3e, 2e, puis 1er), puis
## les dessins de la partie (Whiteboard.album) defilent au-dessus de quelques stats (Game.highlights),
## qui montent lentement comme un generique.
## Un clic ne passe pas le podium : celui qui saute les etoiles gacherait le suspense.

signal crowned  ## le premier est revele

const AVATAR_DOT := preload("res://scenes/results/avatar_dot.tscn")
## Marches, de la premiere a la troisieme : hauteur en pixels, couleur (or, argent, bronze).
const STEPS: Array[Dictionary] = [
	{"height": 300.0, "color": Color("F2B632")},
	{"height": 215.0, "color": Color("B4BCC8")},
	{"height": 140.0, "color": Color("CB8B52")},
]
## Secondes : montee d'une marche, celle du gagnant (roulement de tambour entier), silence avant.
const RISE_TIME := 2.4
const WINNER_RISE_TIME := 3.6
const PAUSE := 1.2
## Secondes pendant lesquelles un dessin reste affiche.
const SLIDE_TIME := 3.5
const DRAWING_HEIGHT := 240.0
## Stats : taille de la zone, hauteur d'une carte et espace entre deux, pixels montes par seconde.
const STATS_SIZE := Vector2(900, 420)
const CARD_HEIGHT := 128.0
const CARD_GAP := 12.0
const SCROLL_SPEED := 40.0

var left := Office.vbox(18)  ## podium et classement ; l'ecran final y ajoute la recompense

var _tween: Tween
var _columns: Array[Dictionary] = []  ## du premier au troisieme : { "who", "block" }
var _side := Office.vbox(12)
var _slides: Array[Dictionary] = []  ## { "id", "from" (la manche de l'album) }
var _next_slide := 0
var _frame: CenterContainer
var _slide_name: Label
var _slide_subject: Label
var _others: Array[Control] = []  ## a partir du quatrieme
var _stats: VBoxContainer
var _loop := 0.0  ## hauteur apres laquelle les stats reprennent ; 0 : elles tiennent, on s'arrete en haut


func _init() -> void:
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 48)
	left.custom_minimum_size.x = 660
	add_child(left)
	_side.visible = false
	add_child(_side)


func _ready() -> void:
	set_process(false)  # pas dans _init : Godot rallume _process juste avant _ready


## `order` : joueurs du premier au dernier. `ordinal` : place -> texte ("1st"...).
func setup(order: Array[int], ordinal: Callable) -> void:
	var podium := Office.hbox(12)
	podium.alignment = BoxContainer.ALIGNMENT_CENTER
	podium.custom_minimum_size.y = 500  # la place de la plus haute marche : rien ne bouge autour
	left.add_child(podium)
	for place in mini(order.size(), STEPS.size()):
		_columns.append(_add_column(podium, order[place], str(ordinal.call(place + 1)), STEPS[place]["color"]))
	if _columns.size() > 1:
		podium.move_child(podium.get_child(1), 0)  # le deuxieme a gauche du premier
	var others := HFlowContainer.new()
	others.alignment = FlowContainer.ALIGNMENT_CENTER
	others.add_theme_constant_override("h_separation", 24)
	left.add_child(others)
	for place in range(STEPS.size(), order.size()):
		var row := Office.hbox(9)
		row.modulate.a = 0.0
		_others.append(row)
		row.add_child(Office.label(str(ordinal.call(place + 1)), 20, 700, Office.MUTED))
		others.add_child(row)
		_add_dot(row, order[place], 33)
		row.add_child(_player_label(order[place], 20))
		row.add_child(Office.label(str(Game.score_of(order[place])), 20, 400, Office.MUTED))
	_fill_drawings()
	_fill_stats()


func _process(delta: float) -> void:
	_stats.position.y -= SCROLL_SPEED * delta
	if _loop == 0.0:
		_stats.position.y = maxf(_stats.position.y, 0.0)
	elif _stats.position.y <= -_loop:
		_stats.position.y += _loop


func play() -> void:
	_tween = create_tween()
	for place in range(_columns.size() - 1, -1, -1):
		_tween.tween_interval(PAUSE)
		_tween.tween_callback(Sfx.play.bind("drumroll", -4.0 if place == 0 else -12.0))
		_tween.tween_property(_columns[place]["block"], "custom_minimum_size:y", STEPS[place]["height"],
			WINNER_RISE_TIME if place == 0 else RISE_TIME)
		_tween.tween_callback(_reveal.bind(place))


func stop() -> void:
	if _tween != null:
		_tween.kill()


func _add_column(podium: HBoxContainer, id: int, place: String, color: Color) -> Dictionary:
	var column := Office.vbox(9)
	column.custom_minimum_size.x = 210
	column.size_flags_vertical = Control.SIZE_SHRINK_END
	podium.add_child(column)
	var who := Office.vbox(0)
	who.modulate.a = 0.0
	column.add_child(who)
	_add_dot(who, id, 96).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var nick := _player_label(id, 27)
	nick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	who.add_child(nick)
	var points := Office.label(str(Game.score_of(id)), 24, 600, Office.MUTED)
	points.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	who.add_child(points)
	var style := Office.box(color, 12)
	style.corner_radius_bottom_left = 0
	style.corner_radius_bottom_right = 0
	var block := Panel.new()
	block.add_theme_stylebox_override("panel", style)
	block.clip_contents = true
	column.add_child(block)
	var number := Office.label(place, 48, 800, Color(Office.PALETTE["INK"][0]))
	number.add_to_group(&"keep_colors")  # les marches ont les memes couleurs en mode sombre
	number.set_anchors_preset(Control.PRESET_TOP_WIDE)
	number.offset_top = 24
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	block.add_child(number)
	return {"who": who, "block": block}


func _add_dot(parent: Control, id: int, side: float) -> AvatarDot:
	var dot := AVATAR_DOT.instantiate() as AvatarDot
	dot.custom_minimum_size = Vector2.ONE * side
	parent.add_child(dot)
	dot.set_player(id)
	return dot


func _player_label(id: int, font_size: int) -> Label:
	var nick := Office.label(Net.player_name(id), font_size, 700, Net.player_text_color(id))
	nick.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	return nick


func _reveal(place: int) -> void:
	var who := _columns[place]["who"] as Control
	who.modulate.a = 1.0
	ScoreRow.pop(who, 1.4)
	if place > 0:
		Sfx.play("reveal_sting", -6.0, 1.0 if place == 2 else 1.12)
		return
	crowned.emit()
	Sfx.play("applause", -8.0)
	_throw_confetti(who)
	_show_side()


func _throw_confetti(from: Control) -> void:
	var burst := CPUParticles2D.new()
	burst.amount = 140
	burst.lifetime = 3.0
	burst.one_shot = true
	burst.explosiveness = 0.95
	burst.direction = Vector2.UP
	burst.spread = 65.0
	burst.gravity = Vector2(0.0, 650.0)
	burst.initial_velocity_min = 250.0
	burst.initial_velocity_max = 850.0
	burst.angle_max = 360.0
	burst.scale_amount_min = 7.0
	burst.scale_amount_max = 14.0
	var ramp := Gradient.new()
	ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8])
	ramp.colors = PackedColorArray(Burst.CONFETTI)
	burst.color_initial_ramp = ramp
	burst.position = Vector2(from.size.x / 2.0, 48.0)
	burst.finished.connect(burst.queue_free)
	from.add_child(burst)


## Le reste du classement arrive, les dessins et les stats commencent a defiler.
func _show_side() -> void:
	_side.visible = not _slides.is_empty() or _stats != null
	set_process(_stats != null)
	if not _slides.is_empty():
		_show_slide()
	if _slides.size() > 1:
		var timer := Timer.new()
		timer.wait_time = SLIDE_TIME
		timer.autostart = true
		timer.timeout.connect(_show_slide)
		add_child(timer)
	var tween := create_tween()
	tween.tween_interval(0.8)
	for row in _others:
		tween.tween_callback(func() -> void:
			row.modulate.a = 1.0
			ScoreRow.pop(row, 1.2)
			Sfx.play("popup", -12.0))
		tween.tween_interval(0.3)


func _fill_drawings() -> void:
	for drawings in Whiteboard.album:
		for id: int in drawings:
			if Net.players.has(id):
				_slides.append({"id": id, "from": drawings})
	if _slides.is_empty():
		return
	_side.add_child(Office.caption("Drawings", Office.MUTED, 18))
	var row := Office.hbox(24)
	_side.add_child(row)
	_frame = CenterContainer.new()
	_frame.custom_minimum_size = Vector2(DRAWING_HEIGHT * 1920.0 / 840.0, DRAWING_HEIGHT)
	row.add_child(_frame)
	var texts := Office.vbox(6)
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(texts)
	_slide_name = Office.label("", 27, 700)
	_slide_subject = Office.label("", 20, 400, Office.MUTED)
	for text: Label in [_slide_name, _slide_subject]:
		text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		texts.add_child(text)
	_slide_subject.max_lines_visible = 5


func _show_slide() -> void:
	for old in _frame.get_children():
		old.queue_free()
	var slide := _slides[_next_slide % _slides.size()]
	_next_slide += 1
	var id: int = slide["id"]
	var drawing := Whiteboard.thumbnail(id, DRAWING_HEIGHT, slide["from"])
	_frame.add_child(drawing)
	drawing.modulate.a = 0.0
	drawing.create_tween().tween_property(drawing, "modulate:a", 1.0, 0.3)
	_slide_name.text = Net.player_name(id)
	_slide_name.add_theme_color_override("font_color", Net.player_text_color(id))
	_slide_subject.text = str(slide["from"][id]["subject"])


func _fill_stats() -> void:
	var count := Game.highlights.size()
	if count == 0:
		return
	_side.add_child(Office.caption("Stats", Office.MUTED, 18))
	var view := Control.new()
	view.custom_minimum_size = STATS_SIZE
	view.clip_contents = true
	_side.add_child(view)
	_stats = Office.vbox(int(CARD_GAP))
	_stats.position.y = STATS_SIZE.y  # la premiere entre par le bas
	view.add_child(_stats)
	var height := count * (CARD_HEIGHT + CARD_GAP)
	if height - CARD_GAP > STATS_SIZE.y:
		_loop = height
	# En boucle : une deuxieme copie suit la premiere, le retour en arriere ne se voit pas.
	for i in count * (2 if _loop > 0.0 else 1):
		_add_stat(Game.highlights[i % count])


func _add_stat(award: Dictionary) -> void:
	var def := BonusStars.find(str(award["id"]))
	var winners: Array = award["winners"]
	var card := Office.panel(Office.box(Office.WHITE, 15, Office.RULE_LIGHT, 2, Vector2(24, 6)))
	card.custom_minimum_size = Vector2(STATS_SIZE.x, CARD_HEIGHT)
	_stats.add_child(card)
	var row := Office.hbox(24)
	card.add_child(row)
	_add_dot(row, int(winners[0]), 84)
	var texts := Office.vbox(0)
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(texts)
	texts.add_child(Office.label(def.get("name", ""), 32, 700))
	var names := _player_label(int(winners[0]), 26)
	if winners.size() > 1:
		names.text = ", ".join(winners.map(func(id: int) -> String: return Net.player_name(id)))
		names.add_theme_color_override("font_color", Office.INK)
	texts.add_child(names)
	var detail := Office.label(def.get("text", ""), 20, 400, Office.MUTED)
	texts.add_child(detail)
	for text: Label in [names, detail]:
		text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(Office.label(BonusStars.value_text(def, float(award.get("value", 0.0))), 54, 700, Office.GREEN_TEXT))
