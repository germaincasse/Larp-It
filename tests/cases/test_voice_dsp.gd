extends "res://tests/test_case.gd"
## scripts/audio/voice_dsp.gd (VoiceDsp) : passe-bas, reechantillonnage, limiteur, coupe-bas.

const DspScript := preload("res://scripts/audio/voice_dsp.gd")
const SETTLE := 0.25  ## secondes de regime transitoire des filtres, ignorees pour les mesures


func _sine(freq: float, rate: float, seconds: float, amplitude: float = 0.5) -> PackedVector2Array:
	var frames := PackedVector2Array()
	frames.resize(int(rate * seconds))
	for i in frames.size():
		var v := amplitude * sin(TAU * freq * i / rate)
		frames[i] = Vector2(v, v)
	return frames


func _rms(samples: PackedFloat32Array, from: int) -> float:
	var sum := 0.0
	for i in range(from, samples.size()):
		sum += samples[i] * samples[i]
	return sqrt(sum / maxf(samples.size() - from, 1))


## Gain en dB d'un sinus `freq` passe de in_rate a out_rate.
func _gain_db(freq: float, in_rate: float, out_rate: float) -> float:
	var dsp = DspScript.new(in_rate, out_rate)
	var input := _sine(freq, in_rate, 1.5)
	var out: PackedFloat32Array = dsp.process(input, 1.0)
	var in_rms := 0.5 / sqrt(2.0)
	return 20.0 * log(_rms(out, int(SETTLE * out_rate)) / in_rms) / log(10.0)


func test_1khz_passes() -> void:
	var loss := _gain_db(1000.0, 48000.0, 24000.0)
	ok(loss > -1.0 and loss < 1.0, "1 kHz 48k->24k : %.2f dB (perte < 1 dB attendue)" % loss)


func test_1khz_passes_at_44100() -> void:
	var loss := _gain_db(1000.0, 44100.0, 24000.0)
	ok(loss > -1.0 and loss < 1.0, "1 kHz 44,1k->24k : %.2f dB" % loss)


## Micros a d'autres debits (Bluetooth en mode micro a 8 ou 16 kHz, cartes son a 96 kHz) : le
## micro est lu a son debit (AudioServer.get_input_mix_rate), la voix doit passer pareil.
func test_1khz_passes_at_other_rates() -> void:
	for rate in [8000.0, 16000.0, 32000.0, 96000.0]:
		var loss := _gain_db(1000.0, rate, 24000.0)
		ok(loss > -1.0 and loss < 1.0, "1 kHz %d->24k : %.2f dB" % [int(rate), loss])


func test_voice_band_passes() -> void:
	for freq in [300.0, 3000.0, 8000.0]:
		var gain := _gain_db(freq, 48000.0, 24000.0)
		ok(gain > -1.5, "%d Hz 48k->24k : %.2f dB (la voix doit passer)" % [int(freq), gain])


func test_14khz_is_attenuated_when_downsampling() -> void:
	var gain := _gain_db(14000.0, 48000.0, 24000.0)
	ok(gain < -30.0, "14 kHz 48k->24k : %.2f dB (< -30 dB attendu)" % gain)


func test_14khz_is_attenuated_from_44100() -> void:
	var gain := _gain_db(14000.0, 44100.0, 24000.0)
	ok(gain < -30.0, "14 kHz 44,1k->24k : %.2f dB (< -30 dB attendu)" % gain)


func test_output_never_exceeds_one() -> void:
	for gain in [4.0, 100.0, 100000.0]:
		for freq in [200.0, 1000.0, 5000.0]:
			var dsp = DspScript.new(48000.0, 24000.0)
			var out: PackedFloat32Array = dsp.process(_sine(freq, 48000.0, 0.5, 0.9), gain)
			var peak := 0.0
			for s in out:
				peak = maxf(peak, absf(s))
			ok(peak <= 1.0, "gain %s, %d Hz : crete %.4f > 1.0" % [gain, int(freq), peak])
			ok(peak > 0.9 or freq < 300.0, "gain %s, %d Hz : le signal sature doit rester fort (crete %.3f)" % [gain, int(freq), peak])


func test_square_wave_with_huge_gain_stays_bounded() -> void:
	var frames := PackedVector2Array()
	for i in 4800:
		var v := 1.0 if (i / 24) % 2 == 0 else -1.0
		frames.append(Vector2(v, v))
	var dsp = DspScript.new(48000.0, 24000.0)
	var out: PackedFloat32Array = dsp.process(frames, 1000.0)
	var peak := 0.0
	for s in out:
		peak = maxf(peak, absf(s))
	ok(peak <= 1.0, "carre avec gain 1000 : crete %.4f" % peak)
	for s in out:
		if is_nan(s) or is_inf(s):
			fail("echantillon non fini en sortie")
			break


func test_output_sample_count_follows_the_ratio() -> void:
	for pair in [[48000.0, 24000.0], [44100.0, 24000.0], [48000.0, 16000.0], [24000.0, 24000.0], [16000.0, 24000.0],
			[8000.0, 24000.0], [96000.0, 24000.0]]:
		var dsp = DspScript.new(pair[0], pair[1])
		var count: int = pair[0] * 2
		var out: PackedFloat32Array = dsp.process(_sine(440.0, pair[0], 2.0), 1.0)
		var expected: float = count * pair[1] / pair[0]
		near(out.size(), expected, 2.0, "%d -> %d : echantillons en sortie pour 2 s" % [pair[0], pair[1]])


## Un micro livre des paquets de ~10 ms : traiter par morceaux donne la meme duree et le
## meme signal qu'en une fois (l'etat des filtres et la phase du reechantillonnage persistent).
func test_chunked_processing_matches_one_shot() -> void:
	var input := _sine(700.0, 44100.0, 1.0)
	var whole = DspScript.new(44100.0, 24000.0)
	var expected: PackedFloat32Array = whole.process(input, 1.0)
	var chunked = DspScript.new(44100.0, 24000.0)
	var joined := PackedFloat32Array()
	var i := 0
	while i < input.size():
		joined.append_array(chunked.process(input.slice(i, i + 441), 1.0))
		i += 441
	near(joined.size(), expected.size(), 2.0, "nombre d'echantillons par morceaux")
	var worst := 0.0
	for k in mini(joined.size(), expected.size()):
		worst = maxf(worst, absf(joined[k] - expected[k]))
	ok(worst < 1e-3, "ecart maximal morceaux/une fois : %f" % worst)


func test_silence_stays_silent() -> void:
	var dsp = DspScript.new(48000.0, 24000.0)
	var frames := PackedVector2Array()
	frames.resize(4800)
	var out: PackedFloat32Array = dsp.process(frames, 4.0)
	eq(_rms(out, 0), 0.0, "silence en entree")


func test_dc_offset_is_removed() -> void:
	var dsp = DspScript.new(48000.0, 24000.0)
	var frames := PackedVector2Array()
	frames.resize(48000)
	frames.fill(Vector2(0.3, 0.3))
	var out: PackedFloat32Array = dsp.process(frames, 1.0)
	var tail := _rms(out.slice(out.size() - 2000), 0)
	ok(tail < 0.01, "composante continue en fin de signal : %.4f (coupe-bas)" % tail)


func test_stereo_is_averaged_to_mono() -> void:
	var dsp = DspScript.new(48000.0, 24000.0)
	var frames := PackedVector2Array()
	for i in 48000:
		var v := 0.4 * sin(TAU * 1000.0 * i / 48000.0)
		frames.append(Vector2(v, -v))  # voies en opposition de phase : somme nulle
	var out: PackedFloat32Array = dsp.process(frames, 1.0)
	ok(_rms(out, 0) < 1e-4, "voies opposees : le mono doit s'annuler (rms %.5f)" % _rms(out, 0))


func test_gain_scales_a_quiet_signal() -> void:
	var quiet = DspScript.new(48000.0, 24000.0)
	var loud = DspScript.new(48000.0, 24000.0)
	var input := _sine(1000.0, 48000.0, 1.0, 0.05)
	var a := _rms(quiet.process(input, 1.0), 6000)
	var b := _rms(loud.process(input, 4.0), 6000)
	near(b / a, 4.0, 0.1, "gain x4 sous le seuil du limiteur")
