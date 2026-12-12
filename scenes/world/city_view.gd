@tool
extends Node3D
## Ville vue des baies de l'open space (res://scenes/world/cdi_room.tscn). Le noeud est pose
## au niveau de la rue, loin sous la salle : on est au ~18e etage. Tout est genere au
## chargement et rien n'est sauve dans la scene : quadrillage d'ilots avec trottoirs,
## immeubles (fenetres dessinees par city_building.gdshader), toits techniques, parcs et
## arbres d'alignement, voitures qui roulent (city_car.gdshader, aucun cout CPU).
## Tout est sur la couche 2 : le soleil (Lights/Sun de la salle) n'eclaire qu'elle.
## Les coordonnees X/Z sont celles de la salle : les baies sont en x = 7.2, la ville vers +X.

## Graine de la ville : en changer donne un autre quartier.
@export var city_seed: int = 11

## Ecart entre deux axes de rue, et largeur de chaussee, en metres (repris par city_ground).
const PITCH := 56.0
const STREET := 16.0
## Axe de la rue qui longe notre immeuble (x) et d'une rue transversale (z).
const ORIGIN := Vector2(18.2, 20.0)
## Ilots vers +X, et de chaque cote en Z : au-dela, le brouillard cache tout.
const BLOCKS_X := 30
const BLOCKS_Z := 30
## Centre du quartier d'affaires (tours), dans l'axe des baies.
const DOWNTOWN := Vector2(700.0, -250.0)
const LAYER := 2
## Cote des morceaux de ville (metres) : seuls ceux dans le champ sont dessines.
const CHUNK := PITCH * 8.0

const BUILDING_SHADER := preload("res://assets/shaders/city_building.gdshader")
const CAR_SHADER := preload("res://assets/shaders/city_car.gdshader")
const GROUND_SHADER := preload("res://assets/shaders/city_ground.gdshader")

const STONE := [Color(0.8, 0.76, 0.68), Color(0.66, 0.42, 0.33), Color(0.88, 0.87, 0.84),
	Color(0.6, 0.62, 0.65), Color(0.84, 0.76, 0.6), Color(0.55, 0.5, 0.46)]
const GLASS := [Color(0.3, 0.45, 0.6), Color(0.28, 0.5, 0.52), Color(0.5, 0.42, 0.32), Color(0.4, 0.44, 0.5)]
const PAINT := [Color(0.95, 0.95, 0.95), Color(0.95, 0.95, 0.95), Color(0.08, 0.08, 0.1), Color(0.65, 0.66, 0.68),
	Color(0.4, 0.41, 0.43), Color(0.7, 0.08, 0.06), Color(0.1, 0.2, 0.5), Color(0.95, 0.75, 0.1)]
const SIDEWALK := Color(0.66, 0.65, 0.62)

var _rng := RandomNumberGenerator.new()
# Instances par MultiMesh : [Transform3D, Color, Color (custom)]
var _boxes: Array = []
var _trees: Array = []
var _cars: Array = []


func _ready() -> void:
	_rng.seed = city_seed
	# Trottoir de notre cote de la rue, au pied de l'immeuble
	_box(Rect2(-60.0, -1800.0, ORIGIN.x - STREET * 0.5 + 60.0, 3600.0), 0.0, 0.25, SIDEWALK, -1.0)
	for i in BLOCKS_X:
		for j in range(-BLOCKS_Z, BLOCKS_Z):
			var x0 := ORIGIN.x + i * PITCH + STREET * 0.5
			var z0 := ORIGIN.y + j * PITCH + STREET * 0.5
			_block(Rect2(x0, z0, PITCH - STREET, PITCH - STREET))
	var span_x := Vector2(ORIGIN.x - STREET, ORIGIN.x + BLOCKS_X * PITCH)
	var span_z := Vector2(ORIGIN.y - BLOCKS_Z * PITCH, ORIGIN.y + BLOCKS_Z * PITCH)
	for j in range(-BLOCKS_Z, BLOCKS_Z + 1):
		_street(ORIGIN.y + j * PITCH, true, span_x)
	for i in BLOCKS_X + 1:
		_street(ORIGIN.x + i * PITCH, false, span_z)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(8000.0, 8000.0)
	ground.mesh = plane
	ground.material_override = _shader(GROUND_SHADER)
	ground.layers = LAYER
	add_child(ground)

	var box := BoxMesh.new()
	_chunks(box, _boxes)
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 6
	sphere.rings = 3
	_chunks(sphere, _trees)
	var car := BoxMesh.new()
	car.size = Vector3(4.4, 1.4, 1.85)
	var cars := _multimesh(car, _cars, _shader(CAR_SHADER), false)
	# Les voitures sont deplacees dans le shader : boite englobante de toute la ville.
	cars.custom_aabb = AABB(Vector3(span_x.x, 0.0, span_z.x), Vector3(span_x.y - span_x.x, 2.0, span_z.y - span_z.x))
	_boxes.clear()
	_trees.clear()
	_cars.clear()


func _block(r: Rect2) -> void:
	_box(r, 0.0, 0.25, SIDEWALK, -1.0)
	var near_view := r.position.x < 700.0
	if r.position.x > 120.0 and _rng.randf() < 0.06:
		# Parc : pelouse et bosquets
		_box(r.grow(-2.5), 0.25, 0.35, Color(0.32, 0.5, 0.24), -1.0)
		var x := r.position.x + 5.0
		while x < r.end.x - 4.0:
			var z := r.position.y + 5.0
			while z < r.end.y - 4.0:
				if _rng.randf() < 0.6:
					_tree(Vector2(x, z) + Vector2(_rng.randf_range(-2, 2), _rng.randf_range(-2, 2)))
				z += 6.5
			x += 6.5
		return
	var inner := r.grow(-3.0)
	if _rng.randf() < 0.35:
		_building(inner)
	else:
		var gap := _rng.randf_range(1.0, 3.0)
		var sx := inner.size.x * _rng.randf_range(0.35, 0.65)
		var sz := inner.size.y * _rng.randf_range(0.35, 0.65)
		for lot in [Rect2(inner.position, Vector2(sx, sz)),
				Rect2(inner.position + Vector2(sx + gap, 0), Vector2(inner.size.x - sx - gap, sz)),
				Rect2(inner.position + Vector2(0, sz + gap), Vector2(sx, inner.size.y - sz - gap)),
				Rect2(inner.position + Vector2(sx + gap, sz + gap), inner.size - Vector2(sx + gap, sz + gap))]:
			_building(lot.grow(-_rng.randf_range(0.0, 1.5)))
	if near_view and _rng.randf() < 0.5:
		# Arbres d'alignement sur le trottoir
		var t := 4.0
		while t < r.size.x - 3.0:
			for edge in [Vector2(r.position.x + t, r.position.y + 1.4), Vector2(r.position.x + t, r.end.y - 1.4),
					Vector2(r.position.x + 1.4, r.position.y + t), Vector2(r.end.x - 1.4, r.position.y + t)]:
				_tree(edge)
			t += 8.0


func _building(lot: Rect2) -> void:
	var c := lot.get_center()
	var dt := clampf(1.0 - c.distance_to(DOWNTOWN) / 650.0, 0.0, 1.0)
	var h := _rng.randf_range(9.0, 30.0) + pow(_rng.randf(), 2.0) * (25.0 + 200.0 * dt * dt)
	# En face, on doit voir par-dessus : notre etage est a 60 m.
	if c.x < 70.0:
		h = minf(h, 38.0)
	elif c.x < 130.0:
		h = minf(h, 55.0)
	h = 4.5 + roundf((h - 4.5) / 3.4) * 3.4 + 1.2  # etages entiers, plus l'acrotere
	var curtain := _rng.randf() < (0.7 if h > 60.0 else 0.12)
	var style := _rng.randf_range(0.0, 0.34) if curtain else _rng.randf_range(0.35, 1.0)
	var color: Color = _pick(GLASS) if curtain else _pick(STONE)
	var top := lot
	var y0 := 0.0
	if h > 45.0 and minf(lot.size.x, lot.size.y) > 18.0 and _rng.randf() < 0.55:
		# Socle en pierre, tour en retrait
		y0 = 4.5 + 3.4 * _rng.randi_range(2, 4) + 1.2
		_box(lot, 0.0, y0, _pick(STONE), _rng.randf_range(0.35, 1.0))
		top = lot.grow(-minf(lot.size.x, lot.size.y) * _rng.randf_range(0.12, 0.25))
	_box(top, y0, h, color, style)
	# Toits techniques
	var roof := top.grow(-2.0)
	for k in _rng.randi_range(0, 3) + int(roof.get_area() / 250.0):
		var s := Vector2(_rng.randf_range(2.0, 5.0), _rng.randf_range(2.0, 5.0))
		var p := roof.position + Vector2(_rng.randf(), _rng.randf()) * (roof.size - s).max(Vector2.ZERO)
		var grey := _rng.randf_range(0.45, 0.8)
		_box(Rect2(p, s), h, h + _rng.randf_range(1.2, 3.0), Color(grey, grey, grey * 1.02), -1.0)


func _box(r: Rect2, y0: float, y1: float, color: Color, style: float) -> void:
	var t := Transform3D(Basis.from_scale(Vector3(r.size.x, y1 - y0, r.size.y)),
		Vector3(r.get_center().x, (y0 + y1) * 0.5, r.get_center().y))
	_boxes.append([t, color, Color(style, _rng.randf(), y0, 0.0)])


func _tree(at: Vector2) -> void:
	var r := _rng.randf_range(1.8, 2.8)
	var t := Transform3D(Basis.from_scale(Vector3(r, r * 0.85, r) * 2.0), Vector3(at.x, 2.6 + r * 0.85, at.y))
	var g := _rng.randf_range(0.8, 1.15)
	_trees.append([t, Color(0.2 * g, 0.4 * g, 0.16 * g), Color(-1.0, 0.0, 0.0, 0.0)])


## Une rue : deux voies dans chaque sens, circulation a droite. `along_x` : la rue suit X,
## a z = `line` ; sinon elle suit Z, a x = `line`. `span` : debut et fin de la rue.
func _street(line: float, along_x: bool, span: Vector2) -> void:
	var length := span.y - span.x
	var mid := (span.x + span.y) * 0.5
	for offset in [-5.5, -2.2, 2.2, 5.5]:
		var forward: bool = (offset > 0.0) == along_x
		var angle := (0.0 if forward else PI) if along_x else (-PI * 0.5 if forward else PI * 0.5)
		var basis := Basis(Vector3.UP, angle)
		var pos := Vector3(mid, 0.7, line + offset) if along_x else Vector3(line + offset, 0.7, mid)
		var speed := _rng.randf_range(7.0, 14.0)
		var count := int(length / _rng.randf_range(30.0, 140.0))
		for k in count:
			var phase := k * length / count + _rng.randf_range(0.0, 8.0)
			_cars.append([Transform3D(basis, pos), _pick(PAINT), Color(speed, length, phase, 0.0)])


## Un MultiMesh par carre de CHUNK metres : la carte graphique saute ceux hors du champ.
func _chunks(mesh: Mesh, items: Array) -> void:
	var chunks := {}
	for item: Array in items:
		var at: Vector3 = (item[0] as Transform3D).origin
		chunks.get_or_add(Vector2i(floori(at.x / CHUNK), floori(at.z / CHUNK)), []).append(item)
	var material := _shader(BUILDING_SHADER)
	for chunk: Array in chunks.values():
		_multimesh(mesh, chunk, material, true)


func _multimesh(mesh: Mesh, items: Array, material: Material, shadows: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = items.size()
	for k in items.size():
		mm.set_instance_transform(k, items[k][0])
		mm.set_instance_color(k, items[k][1])
		mm.set_instance_custom_data(k, items[k][2])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.layers = LAYER
	if not shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi


func _shader(shader: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	return m


## Comme Array.pick_random, mais avec la graine de la ville (meme ville pour tous).
func _pick(a: Array) -> Color:
	return a[_rng.randi() % a.size()]
