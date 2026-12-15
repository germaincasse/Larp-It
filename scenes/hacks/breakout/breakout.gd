extends HackEffect
## Hack "Casse-briques" (hack de page) : quelques briques, a des places au hasard, cachent des
## bouts de la page web. La victime doit jouer au casse-briques : la raquette suit la souris,
## chaque brique cassee degage un morceau de page. Une balle perdue revient toute seule sur la
## raquette. Le hack se termine quand toutes les briques sont cassees.
## La molette fait toujours defiler la page derriere les briques.

## Scene d'une brique.
@export var brick_scene: PackedScene
## Nombre de briques : tire entre ces deux bornes.
@export var min_bricks: int = 6
@export var max_bricks: int = 12
## Nombre de colonnes de la grille ou les places sont tirees.
@export var columns: int = 8
## Hauteur (pixels) d'une brique.
@export var brick_height: float = 60.0
## Espace (pixels) entre les briques.
@export var brick_gap: float = 4.5
## Hauteur (pixels) laissee libre en bas pour la raquette.
@export var paddle_zone: float = 165.0
## Vitesse de la balle (pixels par seconde) au depart, et vitesse maximale.
@export var ball_speed: float = 645.0
@export var max_ball_speed: float = 975.0
## Acceleration de la balle a chaque brique cassee (pixels par seconde).
@export var speed_gain: float = 9.0
## Angle maximal (degres) du rebond sur les bords de la raquette.
@export var max_bounce_degrees: float = 60.0
## Delai (secondes) avant de relancer la balle.
@export var serve_delay: float = 0.8
## Couleurs des rangees de briques (de haut en bas, en boucle).
@export var row_colors: PackedColorArray = PackedColorArray([
	Color(0.9, 0.25, 0.2), Color(0.95, 0.55, 0.15), Color(0.95, 0.85, 0.2),
	Color(0.35, 0.8, 0.3), Color(0.25, 0.6, 0.95), Color(0.6, 0.35, 0.9),
])

var _bricks: Array[Control] = []
var _total := 0
var _velocity := Vector2.ZERO
var _serving := true
var _serve_left := 0.0
var _won := false

@onready var _wall: Control = %Wall
@onready var _paddle: Control = %Paddle
@onready var _ball: Control = %Ball


func _start() -> void:
	# Normalement la zone de page a deja sa taille ; sinon on attend la mise en page.
	if size.x < 10.0 or size.y < 10.0:
		resized.connect(_start_game, CONNECT_ONE_SHOT)
	else:
		_start_game()


func _start_game() -> void:
	_build_wall()
	_serve()


func _build_wall() -> void:
	var wall_height := maxf(size.y - paddle_zone, brick_height)
	var rows := maxi(int(wall_height / (brick_height + brick_gap)), 1)
	var brick_width := (size.x - brick_gap * (columns + 1)) / columns
	var free_cells := range(rows * columns)
	for i in mini(rng.randi_range(min_bricks, max_bricks), free_cells.size()):
		var cell: int = free_cells.pop_at(rng.randi_range(0, free_cells.size() - 1))  # rng : les memes places si on revient sur la page
		var row := cell / columns
		var brick := brick_scene.instantiate() as Control
		_wall.add_child(brick)
		brick.position = Vector2(brick_gap + cell % columns * (brick_width + brick_gap), brick_gap + row * (brick_height + brick_gap))
		brick.size = Vector2(brick_width, brick_height)
		brick.self_modulate = row_colors[row % row_colors.size()] if not row_colors.is_empty() else Color.WHITE
		_bricks.append(brick)
	_total = _bricks.size()


func _serve() -> void:
	_serving = true
	_serve_left = serve_delay
	_velocity = Vector2.ZERO


func _physics_process(delta: float) -> void:
	# Le hack peut avoir ete termine plus tot dans cette meme image : on ne touche plus a rien.
	if is_queued_for_deletion():
		return
	if _total == 0 or _won:
		return
	# La raquette suit la souris, sans sortir de la zone.
	var mouse_x := get_local_mouse_position().x
	_paddle.position.x = clampf(mouse_x - _paddle.size.x / 2.0, 0.0, size.x - _paddle.size.x)
	_paddle.position.y = size.y - _paddle.size.y - 21.0
	if _serving:
		_ball.position = Vector2(_paddle.position.x + _paddle.size.x / 2.0 - _ball.size.x / 2.0, _paddle.position.y - _ball.size.y - 3.0)
		_serve_left -= delta
		if _serve_left <= 0.0:
			_serving = false
			var angle := deg_to_rad(rng.randf_range(-30.0, 30.0))
			_velocity = Vector2(sin(angle), -cos(angle)) * ball_speed
		return
	# Petits pas pour ne pas traverser les briques quand la balle va vite.
	var steps := 3
	for i in steps:
		_step(delta / steps)


func _step(delta: float) -> void:
	_ball.position += _velocity * delta
	var ball_rect := Rect2(_ball.position, _ball.size)
	# Murs gauche, droit et plafond.
	if ball_rect.position.x < 0.0:
		_ball.position.x = 0.0
		_velocity.x = absf(_velocity.x)
		Sfx.play("breakout_bounce", -3.0, rng.randf_range(0.93, 1.07))
	elif ball_rect.end.x > size.x:
		_ball.position.x = size.x - _ball.size.x
		_velocity.x = -absf(_velocity.x)
		Sfx.play("breakout_bounce", -3.0, rng.randf_range(0.93, 1.07))
	if ball_rect.position.y < 0.0:
		_ball.position.y = 0.0
		_velocity.y = absf(_velocity.y)
		Sfx.play("breakout_bounce", -3.0, rng.randf_range(0.93, 1.07))
	# Balle perdue en bas : elle revient sur la raquette, sans penalite.
	if ball_rect.position.y > size.y:
		_serve()
		return
	# Raquette : l'angle du rebond depend de l'endroit touche.
	var paddle_rect := Rect2(_paddle.position, _paddle.size)
	if _velocity.y > 0.0 and ball_rect.intersects(paddle_rect):
		var hit := (ball_rect.get_center().x - paddle_rect.get_center().x) / (paddle_rect.size.x / 2.0)
		var angle := deg_to_rad(clampf(hit, -1.0, 1.0) * max_bounce_degrees)
		_velocity = Vector2(sin(angle), -cos(angle)) * _velocity.length()
		_ball.position.y = paddle_rect.position.y - _ball.size.y
		Sfx.play("breakout_bounce", 0.0, rng.randf_range(0.97, 1.05))
		return
	# Briques : une seule par pas, rebond selon le cote touche.
	for brick in _bricks:
		var brick_rect := Rect2(brick.position + _wall.position, brick.size)
		if not ball_rect.intersects(brick_rect):
			continue
		var overlap := ball_rect.intersection(brick_rect)
		if overlap.size.x < overlap.size.y:
			_velocity.x = -_velocity.x
		else:
			_velocity.y = -_velocity.y
		_break(brick)
		return


func _break(brick: Control) -> void:
	_bricks.erase(brick)
	Sfx.play("breakout_break", -3.0, rng.randf_range(0.9, 1.1))
	var speed := minf(_velocity.length() + speed_gain, max_ball_speed)
	_velocity = _velocity.normalized() * speed
	var tween := brick.create_tween().set_parallel()
	tween.tween_property(brick, "position:y", brick.position.y + 36.0, 0.25)
	tween.tween_property(brick, "modulate:a", 0.0, 0.25)
	tween.chain().tween_callback(brick.queue_free)
	if _bricks.is_empty():
		_won = true
		_ball.visible = false
		var end := create_tween()
		end.tween_interval(1.2)
		end.tween_callback(finish)
