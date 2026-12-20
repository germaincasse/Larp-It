extends RefCounted
## Tampon de gigue d'une voix distante (autoload Voice, un par joueur) : decide, pour chaque
## paquet recu, ce qui part dans l'AudioStreamGenerator du joueur. Charge par son chemin (pas de
## class_name) : un autoload ne doit pas dependre du cache des class_name.
##
## Retours du test du 2026-12-18 (gresillement, bouts de voix rejoues) :
##   - un paquet deja recu (doublon) ou plus vieux que le dernier joue est jete : une trame
##     n'est jamais jouee deux fois ni a contretemps (numero de sequence d'un octet en tete du
##     paquet, Voice._make_packet : un paquet non fiable peut arriver en double ou en retard) ;
##   - tampon a sec : un matelas de silence (target) avant de reprendre, une seule fois, au
##     lieu de jouer chaque paquet des son arrivee avec un trou entre deux (gresillement) ;
##   - paquets perdus (trou dans les numeros) : un silence de la meme duree, la lecture garde
##     son avance au lieu de fondre jusqu'a la panne ;
##   - retard au-dessus de trim_above : les paquets calmes (fin de phrase, VAD_HANG) sont jetes,
##     le retard revient vers la cible sans couper de mot ; au-dela de max_queued, tout paquet
##     est jete ;
##   - chaque coupure (silence insere, paquet jete) passe par une rampe vers zero puis un fondu
##     d'entree de FADE echantillons : pas de clic.

## Echantillons des rampes et fondus (2 ms a 24 kHz).
const FADE := 48
## Paquets perdus d'affilee combles par du silence ; au-dela, on recolle sans combler (un trou
## si long tient d'une coupure, pas d'une perte).
const MAX_GAP_PACKETS := 5
## Pause (ms) apres laquelle le numero du paquet suivant n'est plus compare : le joueur s'est
## tu, a ete coupe (salles privees du mode equipes) ou le reseau a decroche.
const RESYNC_MS := 1000
const SEQ_MASK := 0xFF
## Ecart de numeros au-dela duquel un paquet passe pour plus vieux que le dernier pris.
const SEQ_HALF := 128

var frame: int
var target: int
var trim_above: int
var max_queued: int
var quiet_rms: float

var _seq := -1
var _last_ms := 0
## Dernier echantillon envoye au generateur : point de depart de la rampe d'une coupure.
var _tail := 0.0
var _fade_in := false


## Tailles en images (echantillons a RATE) : un paquet, le matelas, le retard a partir duquel les
## paquets calmes sont jetes, le retard maximal. quiet_rms : volume sous lequel un paquet est calme.
func _init(frame_size: int, target_frames: int, trim_frames: int, max_frames: int, quiet: float) -> void:
	frame = frame_size
	target = target_frames
	trim_above = trim_frames
	max_queued = max_frames
	quiet_rms = quiet


## Faux pour un paquet deja recu ou plus vieux que le dernier pris : il ne doit pas etre joue.
func is_new(seq: int, now_ms: int) -> bool:
	if _seq < 0 or now_ms - _last_ms > RESYNC_MS:
		return true
	var delta := (seq - _seq) & SEQ_MASK
	return delta != 0 and delta < SEQ_HALF


## Echantillons a pousser pour ce paquet (is_new deja vrai), silences et fondus compris. Peut
## ne contenir qu'une rampe (paquet jete pour le retard). queued : images encore en attente dans
## le generateur.
func take(seq: int, samples: PackedFloat32Array, rms: float, queued: int, now_ms: int) -> PackedFloat32Array:
	var resync := _seq < 0 or now_ms - _last_ms > RESYNC_MS
	var lost := 0 if resync else ((seq - _seq) & SEQ_MASK) - 1
	# Compte meme s'il est jete plus bas : le suivant ne doit pas passer pour une perte.
	_seq = seq
	_last_ms = now_ms
	var out := PackedFloat32Array()
	if queued <= 0:
		# Le generateur s'est deja tu (zeros) : il repart d'un matelas, le paquet en fondu.
		_tail = 0.0
		_append_silence(out, target)
		_fade_in = true
	elif queued > max_queued or (queued > trim_above and rms < quiet_rms):
		_cut(out)
		return out
	elif lost > 0:
		_cut(out)
		if lost <= MAX_GAP_PACKETS:
			_append_silence(out, lost * frame)
	var start := out.size()
	out.append_array(samples)
	if _fade_in:
		var n := mini(FADE, samples.size())
		for i in n:
			out[start + i] *= float(i) / n
		_fade_in = false
	if not out.is_empty():
		_tail = out[out.size() - 1]
	return out


## Rampe du dernier echantillon envoye vers zero ; le prochain paquet entrera en fondu.
func _cut(out: PackedFloat32Array) -> void:
	if not is_zero_approx(_tail):
		for i in FADE:
			out.append(_tail * (1.0 - float(i + 1) / FADE))
	_tail = 0.0
	_fade_in = true


static func _append_silence(out: PackedFloat32Array, count: int) -> void:
	var silence := PackedFloat32Array()
	silence.resize(count)
	silence.fill(0.0)
	out.append_array(silence)
