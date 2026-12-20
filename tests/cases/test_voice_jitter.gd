extends "res://tests/test_case.gd"
## scripts/audio/voice_jitter.gd : doublons et paquets en retard jamais joues, matelas quand le
## tampon est a sec, pertes comblees par du silence, retard borne, coupures sans clic.

const JitterScript := preload("res://scripts/audio/voice_jitter.gd")
const FRAME := 480
const TARGET := 9600
const TRIM := 12000
const MAX := 19200
const QUIET := 0.012


func _jitter() -> RefCounted:
	return JitterScript.new(FRAME, TARGET, TRIM, MAX, QUIET)


func _packet(value: float) -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	samples.resize(FRAME)
	samples.fill(value)
	return samples


## Plus grand ecart entre deux echantillons qui se suivent, `before` etant le dernier deja joue.
func _worst_step(before: float, out: PackedFloat32Array) -> float:
	var worst := absf(out[0] - before) if not out.is_empty() else 0.0
	for i in range(1, out.size()):
		worst = maxf(worst, absf(out[i] - out[i - 1]))
	return worst


func test_first_packet_gets_a_cushion_then_fades_in() -> void:
	var jitter := _jitter()
	var out: PackedFloat32Array = jitter.take(0, _packet(0.5), 0.5, 0, 1000)
	eq(out.size(), TARGET + FRAME, "matelas puis paquet")
	eq(out[TARGET - 1], 0.0, "matelas silencieux")
	ok(absf(out[TARGET]) < 0.02, "le paquet entre en fondu : %f" % out[TARGET])
	near(out[out.size() - 1], 0.5, 1e-6, "puis le son tel quel")
	ok(_worst_step(0.0, out) <= 0.5 / JitterScript.FADE + 1e-4, "pas de saut a l'entree")


func test_duplicates_and_late_packets_are_never_played() -> void:
	var jitter := _jitter()
	ok(jitter.is_new(10, 1000), "premier paquet")
	jitter.take(10, _packet(0.3), 0.3, 0, 1000)
	ok(not jitter.is_new(10, 1020), "doublon")
	ok(not jitter.is_new(9, 1020), "plus vieux que le dernier joue")
	ok(not jitter.is_new(200, 1020), "a plus d'un demi-tour : en retard")
	ok(jitter.is_new(11, 1020), "le suivant")
	ok(jitter.is_new(14, 1020), "un peu plus loin (pertes)")


func test_sequence_wraps_without_counting_a_loss() -> void:
	var jitter := _jitter()
	jitter.take(255, _packet(0.3), 0.3, 0, 1000)
	ok(jitter.is_new(0, 1020), "255 puis 0")
	var out: PackedFloat32Array = jitter.take(0, _packet(0.3), 0.3, 5000, 1020)
	eq(out.size(), FRAME, "pas de silence insere au tour du compteur")


func test_resync_after_a_long_pause() -> void:
	var jitter := _jitter()
	jitter.take(50, _packet(0.3), 0.3, 0, 1000)
	ok(not jitter.is_new(40, 1500), "dans la seconde : en retard")
	ok(jitter.is_new(40, 1000 + JitterScript.RESYNC_MS + 1), "apres une longue pause : on repart de ce numero")


func test_lost_packets_become_silence_without_click() -> void:
	var jitter := _jitter()
	jitter.take(0, _packet(0.5), 0.5, 0, 1000)
	var out: PackedFloat32Array = jitter.take(3, _packet(0.5), 0.5, 5000, 1060)
	eq(out.size(), JitterScript.FADE + 2 * FRAME + FRAME, "rampe, 40 ms de silence pour 2 pertes, puis le paquet")
	ok(_worst_step(0.5, out) <= 0.5 / JitterScript.FADE + 1e-4, "aucun saut brusque (%f)" % _worst_step(0.5, out))
	near(out[out.size() - 1], 0.5, 1e-6, "le son reprend tel quel")


func test_long_gap_is_not_filled() -> void:
	var jitter := _jitter()
	jitter.take(0, _packet(0.5), 0.5, 0, 1000)
	var out: PackedFloat32Array = jitter.take(20, _packet(0.5), 0.5, 5000, 1100)
	eq(out.size(), JitterScript.FADE + FRAME, "19 pertes : on recolle sans combler")


func test_drained_buffer_mid_phrase_gets_a_new_cushion() -> void:
	var jitter := _jitter()
	jitter.take(0, _packet(0.5), 0.5, 0, 1000)
	var out: PackedFloat32Array = jitter.take(1, _packet(0.5), 0.5, 0, 1500)
	eq(out.size(), TARGET + FRAME, "tampon a sec : un matelas, une fois")
	var next: PackedFloat32Array = jitter.take(2, _packet(0.5), 0.5, TARGET, 1520)
	eq(next.size(), FRAME, "puis chaque paquet tel quel")


func test_latency_is_bounded() -> void:
	var jitter := _jitter()
	jitter.take(0, _packet(0.5), 0.5, 0, 1000)
	var dropped: PackedFloat32Array = jitter.take(1, _packet(0.5), 0.5, MAX + 1, 1020)
	ok(dropped.size() < FRAME, "au-dela du retard maximal, le paquet est jete")
	ok(_worst_step(0.5, dropped) <= 0.5 / JitterScript.FADE + 1e-4, "la coupure descend en rampe")
	var next: PackedFloat32Array = jitter.take(2, _packet(0.5), 0.5, MAX - 1000, 1040)
	eq(next.size(), FRAME, "le suivant n'est pas pris pour une perte")
	ok(absf(next[0]) < 0.02, "et il entre en fondu")


func test_quiet_packets_are_dropped_above_trim_only() -> void:
	var jitter := _jitter()
	jitter.take(0, _packet(0.5), 0.5, 0, 1000)
	var kept: PackedFloat32Array = jitter.take(1, _packet(0.001), 0.001, TRIM - 100, 1020)
	eq(kept.size(), FRAME, "calme sous la cible : garde")
	var dropped: PackedFloat32Array = jitter.take(2, _packet(0.001), 0.001, TRIM + 100, 1040)
	ok(dropped.size() < FRAME, "calme au-dessus de la cible : jete")
	var loud: PackedFloat32Array = jitter.take(3, _packet(0.5), 0.5, TRIM + 100, 1060)
	eq(loud.size(), FRAME, "fort au-dessus de la cible : garde (pas de mot coupe)")
