class_name Burst
extends RefCounted
## Gerbe de particules (confettis, fumee, coeurs, eclats) : part d'un coup et se libere seule.

const SMOKE: Array[Color] = [Color(0.85, 0.85, 0.88), Color(0.65, 0.65, 0.7), Color(0.45, 0.45, 0.5)]
const FIRE: Array[Color] = [Color(1.0, 0.85, 0.2), Color(1.0, 0.5, 0.1), Color(1.0, 0.25, 0.08)]
const JUICE: Array[Color] = [Color("#c81e1a"), Color("#e5322d"), Color("#8f1512"), Color("#e8a13a")]
const CONFETTI: Array[Color] = [Color("#ff595e"), Color("#ffca3a"), Color("#8ac926"), Color("#1982c4"), Color("#c77dff")]


## `at` : repere global. Chaque particule prend une des `colors`. `gravity` negative : elles retombent.
## `texture` : sinon des boules pour SMOKE, FIRE et JUICE, des confettis carres pour le reste. Pour un jet continu, l'appelant remet one_shot a faux.
static func spawn(parent: Node3D, at: Vector3, colors: Array[Color], count: int = 40, speed: float = 5.0,
		gravity: float = -9.0, size: float = 0.12, lifetime: float = 1.6, texture: Texture2D = null) -> CPUParticles3D:
	var burst := CPUParticles3D.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if texture != null:
		material.albedo_texture = texture
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	if colors in [SMOKE, FIRE, JUICE]:
		var puff := SphereMesh.new()
		puff.radius = size * 0.6
		puff.height = size * 1.2
		puff.radial_segments = 12
		puff.rings = 6
		puff.material = material
		burst.mesh = puff
	else:
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * size
		quad.material = material
		burst.mesh = quad
	burst.amount = count
	burst.lifetime = lifetime
	burst.one_shot = true
	burst.explosiveness = 0.95
	burst.direction = Vector3.UP
	burst.spread = 80.0
	burst.initial_velocity_min = speed * 0.4
	burst.initial_velocity_max = speed
	burst.gravity = Vector3(0.0, gravity, 0.0)
	burst.damping_min = 1.0
	burst.damping_max = 2.0
	burst.scale_amount_min = 0.6
	burst.scale_amount_max = 1.4
	if texture == null:
		burst.angle_max = 360.0
		burst.angular_velocity_min = -360.0
		burst.angular_velocity_max = 360.0
	# Elles retrecissent a la fin au lieu de disparaitre d'un coup.
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(0.7, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	burst.scale_amount_curve = shrink
	var ramp := Gradient.new()
	ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	ramp.offsets = PackedFloat32Array(range(colors.size()).map(func(i: int) -> float: return float(i) / colors.size()))
	ramp.colors = PackedColorArray(colors)
	burst.color_initial_ramp = ramp
	burst.finished.connect(burst.queue_free)
	# Place avant d'entrer dans l'arbre : les premieres particules partent des cet instant.
	burst.position = parent.to_local(at)
	parent.add_child(burst)
	return burst
