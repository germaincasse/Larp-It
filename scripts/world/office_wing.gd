class_name OfficeWing
extends Node3D
## Aile de bureaux generee derriere la porte de l'open space (mur avant, z > 5.5) : un
## labyrinthe de COLS x ROWS cases de CELL metres ou couloirs et pieces alternent.
##
## Les cases sont reliees par un arbre couvrant tire au hasard depuis l'entree (toutes sont
## accessibles, avec des culs-de-sac), plus une ou deux boucles. Le type d'une case suit sa
## distance a l'entree : paire = couloir, impaire = piece. Chaque passage relie donc un
## couloir a une piece, et un chemin alterne toujours couloir, piece, couloir...
## - un couloir est un boyau de HALL_W metres taille dans sa case (droit, coude, T, croix,
##   cul-de-sac) ;
## - une piece occupe toute sa case, a un usage tire au hasard (stockage, reprographie,
##   reunion, bureau du chef, salle serveurs, coin pause) et est meublee contre un mur sans
##   porte avec les modeles de l'open space et quelques blocs simples.
## Des objets (Items) sont caches dans les pieces, et parfois au fond d'un cul-de-sac.
##
## Tout est deterministe : la meme graine donne la meme aile et les memes objets aux memes
## endroits chez tous les joueurs. Seule la graine circule (Game.wing_seed) ; l'hote
## retrouve ce qu'il y a a chaque emplacement avec plan().

const COLS := 4
const ROWS := 5
const CELL := 3.5
const X0 := -7.0  ## bord ouest de l'aile (= mur gauche de l'open space)
const Z0 := 5.7  ## dos du mur avant de l'open space
const WALL := 0.15
const HEIGHT := 3.2
const HALL_W := 1.6
const DOOR_W := 1.4
const DOOR_H := 2.1
## Colonne de la case d'entree : la porte de l'open space (x = -5) donne dedans.
const ENTRY_COL := 0
## Rayon autour d'un objet dans lequel on peut le ramasser, en metres.
const PICKUP_RANGE := 1.6

## Cotes d'une case : 0 nord (-Z, vers l'open space), 1 est (+X), 2 sud (+Z), 3 ouest (-X).
const SIDE_STEP: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
## Rotation (degres) d'un meuble pose contre ce cote pour regarder le centre de la piece.
const SIDE_ROT: Array[float] = [180.0, 90.0, 0.0, -90.0]

const ROOM_TYPES := ["storage", "copy", "meeting", "manager", "server", "break"]

## Meubles : scene (vide = bloc fait ici), taille de la boite de collision (l, h, p), decalage
## de son centre au sol par rapport a l'origine du meuble (avant vers -Z) et distance de
## l'origine au mur quand il est pose contre un mur.
const PROPS := {
	"binder_shelf": {"scene": "res://assets/models/binder_shelf.glb", "size": Vector3(1.2, 2.1, 0.38)},
	"storage_cabinet": {"scene": "res://assets/models/storage_cabinet.glb", "size": Vector3(1.2, 2.1, 0.38)},
	"plant": {"scene": "res://assets/models/plant.glb", "size": Vector3(0.45, 1.1, 0.45)},
	"printer": {"scene": "res://assets/models/printer.glb", "size": Vector3(0.75, 1.0, 0.55)},
	"water_cooler": {"scene": "res://assets/models/water_cooler.glb", "size": Vector3(0.4, 1.45, 0.4)},
	"trash_bin": {"scene": "res://assets/models/trash_bin.glb", "size": Vector3(0.36, 0.45, 0.36)},
	"lounge": {"scene": "res://assets/models/lounge.glb", "size": Vector3(2.1, 0.9, 1.85),
		"offset": Vector3(0, 0, -0.03), "wall_gap": 0.95},
	"desk": {"scene": "res://assets/models/pc_station.glb", "size": Vector3(1.45, 1.1, 1.5),
		"offset": Vector3(0, 0, -0.45), "wall_gap": 0.4},
	"table": {"scene": "", "size": Vector3(1.8, 0.78, 0.9)},
	"rack": {"scene": "", "size": Vector3(0.65, 2.0, 1.0)},
	"carton": {"scene": "", "size": Vector3(0.5, 0.42, 0.45)},
}

var _body: StaticBody3D
var _pickups: Dictionary = {}  ## index -> Node3D
var _materials: Dictionary = {}


# =============================================================================
# Plan (donnees pures, sans noeuds)
# =============================================================================

## Cases et emplacements d'objets de l'aile pour cette graine.
## { "cells": [{ "c", "r", "open": [bool x4], "type": "hall" ou usage de piece,
##   "props": [{ "kind", "pos", "rot" }] }], "spawns": [{ "item": StringName, "position" }] }
static func plan(wing_seed: int, with_items: bool) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = wing_seed
	var cells: Array = []
	for r in ROWS:
		for c in COLS:
			cells.append({"c": c, "r": r, "open": [false, false, false, false], "type": "", "props": []})
	# Arbre couvrant (parcours en profondeur au hasard) depuis l'entree.
	var depth := {}
	var start := ENTRY_COL
	depth[start] = 0
	cells[start]["open"][0] = true  # la porte de l'open space
	var stack: Array[int] = [start]
	while not stack.is_empty():
		var here: int = stack.back()
		var sides := [0, 1, 2, 3]
		_shuffle(sides, rng)
		var moved := false
		for side: int in sides:
			var there := _neighbor(here, side)
			if there < 0 or depth.has(there):
				continue
			_connect(cells, here, side)
			depth[there] = int(depth[here]) + 1
			stack.append(there)
			moved = true
			break
		if not moved:
			stack.pop_back()
	for i in cells.size():
		cells[i]["type"] = "hall" if int(depth[i]) % 2 == 0 else ROOM_TYPES[rng.randi() % ROOM_TYPES.size()]
	# Une ou deux boucles, toujours entre un couloir et une piece.
	var loops := rng.randi_range(1, 2)
	for attempt in 40:
		if loops <= 0:
			break
		var a := rng.randi() % cells.size()
		var side := rng.randi() % 4
		var b := _neighbor(a, side)
		if b < 0 or cells[a]["open"][side] or (cells[a]["type"] == "hall") == (cells[b]["type"] == "hall"):
			continue
		_connect(cells, a, side)
		loops -= 1
	for cell: Dictionary in cells:
		if cell["type"] != "hall":
			cell["props"] = _furnish(cell, rng)
	var spawns: Array = []
	if with_items:
		var counts := {}
		var rooms := cells.filter(func(cell: Dictionary) -> bool: return cell["type"] != "hall")
		for cell: Dictionary in cells:
			var amount := 0
			if cell["type"] != "hall":
				var roll := rng.randf()
				amount = 2 if roll < 0.15 else (1 if roll < 0.7 else 0)
			elif _open_count(cell) == 1 and cells.find(cell) != start and rng.randf() < 0.4:
				amount = 1  # cul-de-sac
			for k in amount:
				_add_spawn(spawns, counts, cell, rng)
		# Jamais une aile presque vide.
		while spawns.size() < 4 and not rooms.is_empty():
			_add_spawn(spawns, counts, rooms[rng.randi() % rooms.size()], rng)
	return {"cells": cells, "spawns": spawns}


static func _add_spawn(spawns: Array, counts: Dictionary, cell: Dictionary, rng: RandomNumberGenerator) -> void:
	var spot := _cell_center(cell) if cell["type"] == "hall" else _free_spot(cell, rng)
	if spot == Vector3.INF:
		return
	var item := Items.pick(rng, counts)
	counts[item] = int(counts.get(item, 0)) + 1
	spawns.append({"item": item, "position": spot})


static func _neighbor(index: int, side: int) -> int:
	var c := index % COLS + SIDE_STEP[side].x
	var r := index / COLS + SIDE_STEP[side].y
	if c < 0 or c >= COLS or r < 0 or r >= ROWS:
		return -1
	return r * COLS + c


static func _connect(cells: Array, index: int, side: int) -> void:
	cells[index]["open"][side] = true
	cells[_neighbor(index, side)]["open"][(side + 2) % 4] = true


static func _open_count(cell: Dictionary) -> int:
	return (cell["open"] as Array).count(true)


static func _shuffle(values: Array, rng: RandomNumberGenerator) -> void:
	for i in range(values.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var swap: Variant = values[i]
		values[i] = values[j]
		values[j] = swap


static func _cell_center(cell: Dictionary) -> Vector3:
	return Vector3(X0 + (int(cell["c"]) + 0.5) * CELL, 0.0, Z0 + (int(cell["r"]) + 0.5) * CELL)


## Meubles d'une piece selon son usage : contre un mur sans porte (s'il y en a un), plus un
## meuble dans un coin.
static func _furnish(cell: Dictionary, rng: RandomNumberGenerator) -> Array:
	var props: Array = []
	var closed: Array[int] = []
	for side in 4:
		if not cell["open"][side]:
			closed.append(side)
	var back := closed[rng.randi() % closed.size()] if not closed.is_empty() else -1
	var against := func(kinds: Array) -> void:
		if back >= 0:
			_along_wall(props, cell, back, kinds)
	var center := _cell_center(cell)
	match cell["type"]:
		"storage":
			against.call([["binder_shelf", "storage_cabinet"][rng.randi() % 2], ["binder_shelf", "storage_cabinet"][rng.randi() % 2]])
			for k in rng.randi_range(1, 3):
				var p := _free_spot({"c": cell["c"], "r": cell["r"], "props": props}, rng)
				if p != Vector3.INF:
					props.append({"kind": "carton", "pos": p, "rot": rng.randf_range(-25.0, 25.0)})
		"copy":
			against.call(["printer", "trash_bin"])
			_in_corner(props, cell, back, "water_cooler", rng)
		"meeting":
			props.append({"kind": "table", "pos": center, "rot": 90.0 * (rng.randi() % 2)})
			_in_corner(props, cell, back, "plant", rng)
		"manager":
			against.call(["desk"])
			_in_corner(props, cell, back, "plant", rng)
		"server":
			if back >= 0:
				against.call(["rack", "rack", "rack"])
			else:
				props.append({"kind": "rack", "pos": center, "rot": 0.0})
		"break":
			against.call(["lounge"])
			_in_corner(props, cell, back, "water_cooler", rng)
	return props


## Aligne des meubles cote a cote contre le cote `side` de la case, tournes vers le centre.
static func _along_wall(props: Array, cell: Dictionary, side: int, kinds: Array) -> void:
	var center := _cell_center(cell)
	var total := 0.0
	for kind: String in kinds:
		total += (PROPS[kind]["size"] as Vector3).x + 0.05
	var along := -total / 2.0
	for kind: String in kinds:
		var def: Dictionary = PROPS[kind]
		var size: Vector3 = def["size"]
		var gap: float = def.get("wall_gap", size.z / 2.0 + 0.03)
		var t := along + size.x / 2.0
		var to_wall := CELL / 2.0 - WALL / 2.0 - gap
		var pos := center
		match side:
			0: pos += Vector3(t, 0, -to_wall)
			1: pos += Vector3(to_wall, 0, t)
			2: pos += Vector3(-t, 0, to_wall)
			3: pos += Vector3(-to_wall, 0, -t)
		props.append({"kind": kind, "pos": pos, "rot": SIDE_ROT[side]})
		along += size.x + 0.05


## Un meuble dans un coin de la piece (jamais devant une porte : elles sont au milieu des cotes).
static func _in_corner(props: Array, cell: Dictionary, back: int, kind: String, rng: RandomNumberGenerator) -> void:
	var center := _cell_center(cell)
	var d := CELL / 2.0 - WALL / 2.0 - 0.35
	var corners := [Vector3(-d, 0, -d), Vector3(d, 0, -d), Vector3(d, 0, d), Vector3(-d, 0, d)]
	# Pas le coin du mur deja meuble : on prend un coin du cote oppose si on peut.
	if back >= 0:
		var opposite := (back + 2) % 4
		corners = corners.filter(func(p: Vector3) -> bool:
			return (opposite == 0 and p.z < 0) or (opposite == 1 and p.x > 0) or (opposite == 2 and p.z > 0) or (opposite == 3 and p.x < 0))
	props.append({"kind": kind, "pos": center + corners[rng.randi() % corners.size()], "rot": 0.0})


## Un point du sol de la piece loin des meubles, ou Vector3.INF si la piece est pleine.
static func _free_spot(cell: Dictionary, rng: RandomNumberGenerator) -> Vector3:
	var center := _cell_center(cell)
	var half := CELL / 2.0 - WALL / 2.0 - 0.5
	for attempt in 24:
		var p := center + Vector3(rng.randf_range(-half, half), 0.0, rng.randf_range(-half, half))
		var clear := true
		for prop: Dictionary in cell["props"]:
			var def: Dictionary = PROPS[prop["kind"]]
			var size: Vector3 = def["size"]
			var basis := Basis(Vector3.UP, deg_to_rad(float(prop["rot"])))
			var local: Vector3 = basis.inverse() * (p - (prop["pos"] as Vector3)) - (def.get("offset", Vector3.ZERO) as Vector3)
			if absf(local.x) < size.x / 2.0 + 0.35 and absf(local.z) < size.z / 2.0 + 0.35:
				clear = false
				break
		if clear:
			return p
	return Vector3.INF


# =============================================================================
# Construction
# =============================================================================

## (Re)construit l'aile. `taken` : emplacements deja ramasses (index -> vrai), pas affiches.
func build(wing_seed: int, with_items: bool, taken: Dictionary = {}) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_pickups.clear()
	_body = StaticBody3D.new()
	add_child(_body)
	var layout := plan(wing_seed, with_items)
	var width := COLS * CELL
	var depth := ROWS * CELL
	var mid := Vector3(X0 + width / 2.0, 0, Z0 + depth / 2.0)
	_box(Vector3(width, 0.2, depth), mid + Vector3(0, -0.1, 0), "floor")
	_box(Vector3(width, 0.1, depth), mid + Vector3(0, HEIGHT + 0.05, 0), "ceiling", false)
	_box(Vector3(0.2, HEIGHT, depth), Vector3(X0 - 0.1, HEIGHT / 2.0, mid.z), "wall")
	_box(Vector3(0.2, HEIGHT, depth), Vector3(X0 + width + 0.1, HEIGHT / 2.0, mid.z), "wall")
	_box(Vector3(width + 0.4, HEIGHT, 0.2), Vector3(mid.x, HEIGHT / 2.0, Z0 + depth + 0.1), "wall")
	var cells: Array = layout["cells"]
	for i in cells.size():
		var cell: Dictionary = cells[i]
		var center := _cell_center(cell)
		# Cotes est et sud de chaque case (le nord et l'ouest sont ceux de la voisine).
		for side in [1, 2]:
			if _neighbor(i, side) >= 0:
				_edge_wall(center, side, cell["open"][side])
		# La case d'entree touche le mur de l'open space : rien a construire au nord.
		if int(cell["r"]) == 0 and i != ENTRY_COL:
			_edge_wall(center, 0, false)
		if cell["type"] == "hall":
			_carve_hall(center, cell["open"])
			_ceiling_light(center, 0.6, 0.6)
		else:
			_ceiling_light(center, 0.35 if cell["type"] == "server" else 1.1, 1.2)
			for prop: Dictionary in cell["props"]:
				_prop(prop)
	var spawns: Array = layout["spawns"]
	for i in spawns.size():
		if not taken.has(i):
			_add_pickup(i, spawns[i])


## Index de l'objet le plus proche de `position` a portee de main, ou -1.
func pickup_near(position: Vector3) -> int:
	var best := -1
	var best_distance := PICKUP_RANGE
	for index: int in _pickups:
		var node: Node3D = _pickups[index]
		var d := Vector2(node.global_position.x - position.x, node.global_position.z - position.z).length()
		if d <= best_distance:
			best = index
			best_distance = d
	return best


func item_at(index: int) -> StringName:
	return StringName(_pickups[index].get_meta("item")) if _pickups.has(index) else &""


func remove_pickup(index: int) -> void:
	if _pickups.has(index):
		(_pickups[index] as Node).queue_free()
		_pickups.erase(index)


func _process(delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for node: Node3D in _pickups.values():
		var model := node.get_child(0) as Node3D
		model.rotation.y += delta * 1.2
		model.position.y = 0.12 + sin(t * 2.0 + node.position.x) * 0.05


func _add_pickup(index: int, spawn: Dictionary) -> void:
	var item: StringName = spawn["item"]
	var node := Node3D.new()
	node.set_meta("item", item)
	node.position = spawn["position"]
	var scene := Items.model(item)
	var model: Node3D = scene.instantiate() if scene != null else Node3D.new()
	model.scale = Vector3.ONE * 1.6
	node.add_child(model)
	var glow := OmniLight3D.new()
	glow.position.y = 0.45
	var rare: bool = int(Items.DEFS[item]["max"]) == 1
	glow.light_color = Color(1.0, 0.82, 0.3) if rare else Color(0.7, 0.85, 1.0)
	glow.light_energy = 1.4 if rare else 0.7
	glow.omni_range = 1.4
	node.add_child(glow)
	add_child(node)
	_pickups[index] = node


## Mur sur le cote `side` d'une case : plein, ou perce d'une porte au milieu.
func _edge_wall(center: Vector3, side: int, door: bool) -> void:
	var horizontal := side == 0 or side == 2  # mur le long de X
	var line := center + Vector3(SIDE_STEP[side].x, 0, SIDE_STEP[side].y) * (CELL / 2.0)
	var half := CELL / 2.0
	var pieces: Array = [[-half, half]] if not door else [[-half, -DOOR_W / 2.0], [DOOR_W / 2.0, half]]
	for piece: Array in pieces:
		var a: float = piece[0]
		var b: float = piece[1]
		var offset := (a + b) / 2.0
		var size := Vector3(b - a, HEIGHT, WALL) if horizontal else Vector3(WALL, HEIGHT, b - a)
		var pos := line + (Vector3(offset, HEIGHT / 2.0, 0) if horizontal else Vector3(0, HEIGHT / 2.0, offset))
		_box(size, pos, "wall")
	if door:
		var size := Vector3(DOOR_W, HEIGHT - DOOR_H, WALL) if horizontal else Vector3(WALL, HEIGHT - DOOR_H, DOOR_W)
		_box(size, line + Vector3(0, (HEIGHT + DOOR_H) / 2.0, 0), "wall")


## Taille un couloir dans une case : les coins sont pleins, et le milieu de chaque cote
## aussi s'il n'y a pas de passage de ce cote.
func _carve_hall(center: Vector3, open: Array) -> void:
	var s := (CELL - HALL_W) / 2.0  ## epaisseur des blocs pleins
	var corner := CELL / 2.0 - s / 2.0
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_box(Vector3(s, HEIGHT, s), center + Vector3(sx * corner, HEIGHT / 2.0, sz * corner), "hall_wall")
	for side in 4:
		if open[side]:
			continue
		var dir := Vector3(SIDE_STEP[side].x, 0, SIDE_STEP[side].y)
		var size := Vector3(HALL_W, HEIGHT, s) if side == 0 or side == 2 else Vector3(s, HEIGHT, HALL_W)
		_box(size, center + dir * corner + Vector3(0, HEIGHT / 2.0, 0), "hall_wall")


func _prop(prop: Dictionary) -> void:
	var def: Dictionary = PROPS[prop["kind"]]
	var size: Vector3 = def["size"]
	var basis := Basis(Vector3.UP, deg_to_rad(float(prop["rot"])))
	var origin: Vector3 = prop["pos"]
	var path: String = def["scene"]
	if not path.is_empty():
		var node := (load(path) as PackedScene).instantiate() as Node3D
		node.transform = Transform3D(basis, origin)
		add_child(node)
	else:
		match prop["kind"]:
			"table":
				var top := _box(Vector3(size.x, 0.05, size.z), origin + Vector3(0, 0.75, 0), "wood", false)
				top.basis = basis
				for sx in [-1, 1]:
					for sz in [-1, 1]:
						_box(Vector3(0.06, 0.73, 0.06), origin + basis * Vector3(sx * (size.x / 2 - 0.1), 0.365, sz * (size.z / 2 - 0.1)), "dark", false)
			"rack":
				var rack := _box(size, origin + Vector3(0, size.y / 2.0, 0), "rack", false)
				rack.basis = basis
				for k in 6:
					var led := _box(Vector3(size.x - 0.1, 0.03, 0.01), origin + basis * Vector3(0, 0.3 + 0.28 * k, -size.z / 2.0 - 0.005), "led", false)
					led.basis = basis
			"carton":
				var box := _box(size, origin + Vector3(0, size.y / 2.0, 0), "carton", false)
				box.basis = basis
	var center: Vector3 = origin + basis * def.get("offset", Vector3.ZERO)
	_collider(size, center + Vector3(0, size.y / 2.0, 0), basis)


func _ceiling_light(position: Vector3, energy: float, panel: float) -> void:
	_box(Vector3(panel, 0.04, 0.4), position + Vector3(0, HEIGHT - 0.03, 0), "panel", false)
	var light := OmniLight3D.new()
	light.position = position + Vector3(0, HEIGHT - 0.35, 0)
	light.light_color = Color(1, 0.97, 0.92)
	light.light_energy = energy
	light.omni_range = 4.5
	add_child(light)


func _box(size: Vector3, center: Vector3, material: String, collide: bool = true) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _material(material)
	node.position = center
	add_child(node)
	if collide:
		_collider(size, center, Basis())
	return node


func _collider(size: Vector3, center: Vector3, basis: Basis) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var node := CollisionShape3D.new()
	node.shape = shape
	node.transform = Transform3D(basis, center)
	_body.add_child(node)


func _material(name: String) -> StandardMaterial3D:
	if _materials.has(name):
		return _materials[name]
	var m := StandardMaterial3D.new()
	var colors := {
		"floor": Color(0.36, 0.4, 0.48), "ceiling": Color(0.93, 0.93, 0.92), "wall": Color(0.86, 0.87, 0.9),
		"hall_wall": Color(0.8, 0.81, 0.85), "wood": Color(0.9, 0.7, 0.45), "dark": Color(0.1, 0.1, 0.12),
		"rack": Color(0.12, 0.13, 0.16), "carton": Color(0.72, 0.55, 0.34), "panel": Color(1, 1, 1),
		"led": Color(0.2, 1.0, 0.4),
	}
	m.albedo_color = colors.get(name, Color.MAGENTA)
	m.roughness = 0.8
	if name == "panel" or name == "led":
		m.emission_enabled = true
		m.emission = m.albedo_color
		m.emission_energy_multiplier = 2.0 if name == "panel" else 1.5
	_materials[name] = m
	return m
