class_name StageAmbience
extends Node
## Decor vivant de la salle des exposes (retour du test du 2026-12-06 : la salle paraissait
## figee). Les faisceaux balaient doucement la scene, les projecteurs du bas s'eteignent par
## vagues, et l'un d'eux vacille de temps en temps. Pure ambiance, rien n'est synchronise
## en reseau. Les rideaux ondulent de leur cote (shader curtain_sway).

## Faisceaux qui balaient la scene : amplitude (degres, autour de la verticale) et periode (s).
@export var beams: Array[SpotLight3D] = []
@export var beam_sweep_degrees: float = 9.0
@export var beam_period: float = 9.0
## Projecteurs du bas : une vague les eteint un a un, a intervalle tire dans `chase_interval`
## (s) ; chacun reste eteint `chase_off` s, le suivant `chase_step` s plus tard.
@export var chasers: Array[SpotLight3D] = []
@export var chase_interval: Vector2 = Vector2(7.0, 14.0)
@export var chase_step: float = 0.09
@export var chase_off: float = 0.22
## Vacillement : chances par seconde qu'un projecteur du bas baisse un instant.
@export var flicker_rate: float = 0.25
@export var flicker_time: float = 0.12
## Rideaux (modele importe) : leurs maillages prennent `curtain_material` en jeu, qui
## reprend leur rendu et les fait onduler.
@export var curtains: Node3D
@export var curtain_material: Material

var _time := 0.0
var _beam_basis: Array[Basis] = []
var _energy: Array[float] = []
var _next_chase := 0.0
var _chase_time := -1.0
var _chase_forward := true
var _flicker_index := -1
var _flicker_left := 0.0


func _ready() -> void:
	for beam in beams:
		_beam_basis.append(beam.transform.basis if beam != null else Basis.IDENTITY)
	for light in chasers:
		_energy.append(light.light_energy if light != null else 0.0)
	_next_chase = randf_range(chase_interval.x, chase_interval.y)
	if curtains != null and curtain_material != null:
		for mesh: Node in curtains.find_children("*", "MeshInstance3D", true, false):
			(mesh as MeshInstance3D).material_override = curtain_material


func _process(delta: float) -> void:
	_time += delta
	for i in beams.size():
		if beams[i] == null:
			continue
		var phase := _time * TAU / beam_period + i * PI
		beams[i].transform.basis = Basis(Vector3.UP, deg_to_rad(beam_sweep_degrees) * sin(phase)) * _beam_basis[i]
	_update_chasers(delta)


func _update_chasers(delta: float) -> void:
	if chasers.is_empty():
		return
	_next_chase -= delta
	if _next_chase <= 0.0:
		_next_chase = randf_range(chase_interval.x, chase_interval.y)
		_chase_time = 0.0
		_chase_forward = randf() < 0.5
	_flicker_left -= delta
	if _flicker_left <= 0.0:
		_flicker_index = -1
		if randf() < flicker_rate * delta:
			_flicker_index = randi() % chasers.size()
			_flicker_left = flicker_time
	if _chase_time >= 0.0:
		_chase_time += delta
		if _chase_time > chase_step * chasers.size() + chase_off:
			_chase_time = -1.0
	for i in chasers.size():
		var light := chasers[i]
		if light == null:
			continue
		var factor := 1.0
		if _chase_time >= 0.0:
			var order := i if _chase_forward else chasers.size() - 1 - i
			var t := _chase_time - order * chase_step
			if t >= 0.0 and t < chase_off:
				factor = 0.08
		if i == _flicker_index:
			factor *= randf_range(0.2, 0.7)
		light.light_energy = _energy[i] * factor
