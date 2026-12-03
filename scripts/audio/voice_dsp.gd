class_name VoiceDsp
extends RefCounted
## Traitement du micro avant envoi (autoload Voice) : stereo -> mono, gain, filtre
## anti-repliement, reechantillonnage vers `out_rate`, coupe-bas, limiteur doux.
##
## L'ancienne version faisait la moyenne de chaque groupe d'echantillons : un filtre si
## faible que les aigus au-dessus de la moitie de la frequence d'arrivee revenaient en
## sifflements dans le grave, et des groupes de taille inegale (44,1 kHz) ajoutaient un
## grain. Ici :
##   - passe-bas Butterworth d'ordre 8 (quatre biquads) a LOWPASS_RATIO * out_rate, applique
##     au debit du micro, avant de reechantillonner (mesure : 1 kHz a 9 kHz passent, un son
##     a 14 kHz ne revient qu'a -36 dB au lieu de -16 dB avant) ;
##   - reechantillonnage par interpolation lineaire (pas fractionnaire, sans a-coups) ;
##   - passe-haut d'ordre 2 a HIGHPASS_HZ : souffle de la ventilation, chocs sur le micro,
##     composante continue ;
##   - limiteur doux au-dela de LIMIT_KNEE (un gain trop fort sature en douceur au lieu de
##     craquer sur le codage mu-law).

## Frequence de coupure du passe-bas, en part du debit de sortie (Nyquist = 0.5).
const LOWPASS_RATIO := 0.42
## Facteurs Q des quatre biquads d'un Butterworth d'ordre 8.
const LOWPASS_Q: PackedFloat64Array = [0.5098, 0.6013, 0.9000, 2.5629]
const HIGHPASS_HZ := 100.0
## Au-dessus de ce niveau (0..1), le signal est comprime vers 1 sans jamais le depasser.
const LIMIT_KNEE := 0.7

var _step := 1.0
## Position (en echantillons d'entree) du prochain echantillon de sortie, entre prev et x.
var _t := 1.0
var _prev := 0.0
# Coefficients normalises (b0, b1, b2, a1, a2) des quatre passe-bas puis du passe-haut, a
# la suite (5 par biquad), et leurs etats (z1, z2), a la suite aussi.
var _coef := PackedFloat64Array()
var _state := PackedFloat64Array()


func _init(in_rate: float, out_rate: float) -> void:
	_step = in_rate / out_rate
	var cutoff := minf(LOWPASS_RATIO * out_rate, 0.45 * in_rate)
	for q in LOWPASS_Q:
		_coef.append_array(_lowpass(cutoff, in_rate, q))
	_coef.append_array(_highpass(HIGHPASS_HZ, out_rate, 0.7071))
	_state.resize(10)
	_state.fill(0.0)


## Images du micro (stereo, au debit d'entree) -> echantillons mono au debit de sortie.
func process(frames: PackedVector2Array, gain: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(frames.size() / _step) + 2)
	var n := 0
	# Copies locales : bien plus rapide en GDScript que de relire les membres.
	var c := _coef
	var st := _state
	var p1 := st[0]
	var p2 := st[1]
	var q1 := st[2]
	var q2 := st[3]
	var r1 := st[4]
	var r2 := st[5]
	var u1 := st[6]
	var u2 := st[7]
	var h1 := st[8]
	var h2 := st[9]
	var t := _t
	var prev := _prev
	var step := _step
	for frame in frames:
		var x: float = (frame.x + frame.y) * 0.5 * gain
		# Passe-bas : quatre biquads, forme directe transposee II.
		var y := c[0] * x + p1
		p1 = c[1] * x - c[3] * y + p2
		p2 = c[2] * x - c[4] * y
		x = y
		y = c[5] * x + q1
		q1 = c[6] * x - c[8] * y + q2
		q2 = c[7] * x - c[9] * y
		x = y
		y = c[10] * x + r1
		r1 = c[11] * x - c[13] * y + r2
		r2 = c[12] * x - c[14] * y
		x = y
		y = c[15] * x + u1
		u1 = c[16] * x - c[18] * y + u2
		u2 = c[17] * x - c[19] * y
		while t <= 1.0:
			var s := prev + (y - prev) * t
			# Passe-haut au debit de sortie.
			var w := c[20] * s + h1
			h1 = c[21] * s - c[23] * w + h2
			h2 = c[22] * s - c[24] * w
			out[n] = _limit(w)
			n += 1
			t += step
		t -= 1.0
		prev = y
	_state = PackedFloat64Array([p1, p2, q1, q2, r1, r2, u1, u2, h1, h2])
	_t = t
	_prev = prev
	out.resize(n)
	return out


## Lineaire jusqu'a LIMIT_KNEE, puis tend vers 1 (meme pente au raccord).
static func _limit(x: float) -> float:
	var m := absf(x)
	if m <= LIMIT_KNEE:
		return x
	var room := 1.0 - LIMIT_KNEE
	return signf(x) * (LIMIT_KNEE + room * tanh((m - LIMIT_KNEE) / room))


# Biquads (Audio EQ Cookbook, R. Bristow-Johnson), normalises par a0.
static func _lowpass(freq: float, rate: float, q: float) -> PackedFloat64Array:
	var w := TAU * freq / rate
	var alpha := sin(w) / (2.0 * q)
	var c := cos(w)
	var a0 := 1.0 + alpha
	return PackedFloat64Array([(1.0 - c) / 2.0 / a0, (1.0 - c) / a0, (1.0 - c) / 2.0 / a0, -2.0 * c / a0, (1.0 - alpha) / a0])


static func _highpass(freq: float, rate: float, q: float) -> PackedFloat64Array:
	var w := TAU * freq / rate
	var alpha := sin(w) / (2.0 * q)
	var c := cos(w)
	var a0 := 1.0 + alpha
	return PackedFloat64Array([(1.0 + c) / 2.0 / a0, -(1.0 + c) / a0, (1.0 + c) / 2.0 / a0, -2.0 * c / a0, (1.0 - alpha) / a0])
