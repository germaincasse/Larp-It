class_name TalkEvents
extends RefCounted
## Evenements de la roue, tournee une fois par manche, a son annonce (EventWheel, dans
## le CDI). L'hote tire l'evenement au debut de la manche (Game.round_event,
## index dans DEFS) ; il vaut pour tous les exposes de la manche, et chaque machine en
## applique l'effet (stage_phase), sauf Bonus Points, compte par l'hote au vote.

## Noms caches, couleurs melangees, chapeaux retires, voix d'extraterrestre.
const VPN := &"vpn"
## L'orateur n'entend rien pendant son expose.
const DEAF := &"deaf"
## Les notes du telephone sont cachees pendant les exposes.
const CLOSED_BOOK := &"closed_book"
## Les points de la manche comptent double.
const BONUS := &"bonus"
## Les exposes durent moitie moins longtemps (chrono tenu par l'hote).
const SPEED_RUN := &"speed_run"
## Presque plus de temps de recharge entre deux lancers ; clic maintenu : rafale.
const FOOD_FIGHT := &"food_fight"
## L'ecran geant s'efface tout seul toutes les ETCH_INTERVAL secondes.
const ETCH := &"etch_a_sketch"
## La vue de tout le monde tangue (camera qui roule et derive doucement).
const DRUNK := &"drunk"
## A la moitie de chaque expose, une pub (SPONSORS) arrive sur le telephone de l'orateur et
## dans le chat du public : l'orateur doit la caser dans son expose.
const SPONSOR := &"sponsor"
## Le larpeur choisit en secret l'evenement de la manche (Game.chosen_event) pendant que la
## roue tourne ; sans choix, l'hote en tire un au hasard.
const LARPER_CHOICE := &"larper_choice"
# --- Voix ---
const HELIUM := &"helium"
const DEEP_VOICE := &"deep_voice"
## Le micro de l'orateur est coupe pour tout le monde.
const MIME := &"mime"
## Les micros du public sont coupes : on n'entend que l'orateur.
const SILENT_CROWD := &"silent_crowd"
const SHAKY_VOICE := &"shaky_voice"
# --- Vue ---
## La vue de l'orateur est retournee.
const UPSIDE_DOWN := &"upside_down"
const TUNNEL := &"tunnel_vision"
const FISHEYE := &"fisheye"
## La camera tremble par a-coups.
const EARTHQUAKE := &"earthquake"
const GRAYSCALE := &"grayscale"
## Salle eteinte, sauf les projecteurs de l'orateur (BLACKOUT_KEEP).
const BLACKOUT := &"blackout"
const DISCO := &"disco"
## L'ecran de chacun se ferme comme un clignement, regulierement.
const SLEEPY := &"sleepy"
# --- Ecran geant ---
const FAT_MARKERS := &"fat_markers"
const FINE_PRINT := &"fine_print"
## Un seul feutre pour toute la manche.
const MONOCHROME := &"monochrome"
## L'orateur ne voit pas l'ecran geant (le public, si).
const BLIND_ARTIST := &"blind_artist"
const QUICK_WIPE := &"quick_wipe"
# --- Notes ---
const SCRAMBLED := &"scrambled_notes"
const MIRROR_NOTES := &"mirror_notes"
const HALF_NOTES := &"half_notes"
# --- Defis de l'orateur (PROMPTS, comme Sponsor Break) ---
const FORBIDDEN := &"forbidden_word"
const PLOT_TWIST := &"plot_twist"
const QNA := &"hostile_qna"
const ACCENT := &"accent_roulette"
const KID_MODE := &"kid_mode"
# --- Lancers ---
const LOW_GRAVITY := &"low_gravity"
const FASTBALL := &"fastball"
const TOMATO_ONLY := &"tomato_only"
const LOVE_FEST := &"love_fest"
const STICKY := &"sticky_splats"
## AMMO_LIMIT lancers par spectateur et par expose (l'hote compte aussi).
const AMMO := &"ammo_limit"
# --- Corps ---
## Le public ne peut pas se lever.
const GLUED := &"glued_seats"
const ZOOMIES := &"zoomies"
## Un objet en pleine tete renverse l'orateur un moment (RAGDOLL_TIME).
const RAGDOLL := &"ragdoll_hits"
const SNAIL := &"snail_pace"
const CLONES := &"clones"
# --- Temps ---
const OVERTIME := &"overtime"
const SPONSOR_COLOR := Color("#f15bb5")
## Parts sur la roue a chaque manche, tirees au hasard parmi DEFS (au-dela, illisible).
const WHEEL_SLOTS := 8

## Ordre des parts de la roue. name : texte sur la roue ; text : explication affichee quand
## elle s'arrete (cles de traduction). Larper's Choice reste en dernier : le larpeur choisit
## parmi toutes les parts d'avant (Game._req_pick_event).
const DEFS: Array[Dictionary] = [
	{"id": VPN, "name": "VPN ON", "text": "Names hidden, colors mixed, alien voices", "color": Color("#4d96ff")},
	{"id": DEAF, "name": "Hear no Larp", "text": "The speaker is deaf", "color": Color("#ff6b6b")},
	{"id": CLOSED_BOOK, "name": "Closed Book", "text": "Notes are hidden", "color": Color("#c77dff")},
	{"id": BONUS, "name": "Bonus Points!", "text": "Points are worth double", "color": Color("#3fae5a")},
	{"id": SPEED_RUN, "name": "Speed Run", "text": "Talks are half as long", "color": Color("#e8a317")},
	{"id": FOOD_FIGHT, "name": "Food Fight", "text": "No throw cooldown", "color": Color("#ff7f3f")},
	{"id": ETCH, "name": "Etch-a-Sketch", "text": "The screen wipes itself every 10 seconds", "color": Color("#2ec4b6")},
	{"id": DRUNK, "name": "Drunk View", "text": "Wobbly view, slurred voices", "color": Color("#b5179e")},
	{"id": SPONSOR, "name": "Sponsor Break", "text": "A sponsor message lands mid-talk", "color": SPONSOR_COLOR},
	{"id": HELIUM, "name": "Helium", "text": "Everyone's voice is very high", "color": Color("#ff9ff3")},
	{"id": DEEP_VOICE, "name": "Deep State", "text": "Everyone's voice is very low", "color": Color("#5f27cd")},
	{"id": MIME, "name": "Mime Time", "text": "The speaker's mic is cut: draw and act it out", "color": Color("#576574")},
	{"id": SILENT_CROWD, "name": "Silent Crowd", "text": "The audience's mics are cut", "color": Color("#8395a7")},
	{"id": SHAKY_VOICE, "name": "Shaky Voice", "text": "Everyone's voice wobbles", "color": Color("#48dbfb")},
	{"id": UPSIDE_DOWN, "name": "Upside Down", "text": "The speaker's view is flipped", "color": Color("#ee5253")},
	{"id": TUNNEL, "name": "Tunnel Vision", "text": "Very narrow field of view", "color": Color("#222f3e")},
	{"id": FISHEYE, "name": "Fisheye", "text": "Very wide field of view", "color": Color("#0abde3")},
	{"id": EARTHQUAKE, "name": "Earthquake", "text": "The room shakes now and then", "color": Color("#a0522d")},
	{"id": GRAYSCALE, "name": "Grayscale", "text": "The room loses its colors", "color": Color("#7f7f7f")},
	{"id": BLACKOUT, "name": "Blackout", "text": "Lights out, except on the speaker", "color": Color("#1b1b2f")},
	{"id": DISCO, "name": "Disco", "text": "The stage lights cycle through colors", "color": Color("#f368e0")},
	{"id": SLEEPY, "name": "Sleepy Eyes", "text": "The speaker's screen blinks shut now and then", "color": Color("#6c5ce7")},
	{"id": FAT_MARKERS, "name": "Fat Markers", "text": "Markers are 4 times thicker", "color": Color("#e17055")},
	{"id": FINE_PRINT, "name": "Fine Print", "text": "Markers are very thin", "color": Color("#636e72")},
	{"id": MONOCHROME, "name": "Monochrome", "text": "Only one marker color", "color": Color("#2d3436")},
	{"id": BLIND_ARTIST, "name": "Blind Artist", "text": "The speaker can't see the screen", "color": Color("#00b894")},
	{"id": QUICK_WIPE, "name": "Quick Wipe", "text": "The screen wipes itself every 4 seconds", "color": Color("#00cec9")},
	{"id": SCRAMBLED, "name": "Scrambled Notes", "text": "Your notes are out of order", "color": Color("#fdcb6e")},
	{"id": MIRROR_NOTES, "name": "Mirror Notes", "text": "Your notes are written backwards", "color": Color("#74b9ff")},
	{"id": HALF_NOTES, "name": "Half Notes", "text": "Only the first half of your notes is left", "color": Color("#a29bfe")},
	{"id": FORBIDDEN, "name": "Forbidden Word", "text": "One word is banned, the audience knows which", "color": Color("#c0392b")},
	{"id": PLOT_TWIST, "name": "Plot Twist", "text": "A twist lands mid-talk", "color": Color("#8e44ad")},
	{"id": QNA, "name": "Hostile Q&A", "text": "An audience question lands near the end", "color": Color("#e67e22")},
	{"id": ACCENT, "name": "Accent Roulette", "text": "Give your talk with an accent", "color": Color("#16a085")},
	{"id": KID_MODE, "name": "Kid Mode", "text": "Explain it like the audience is 5", "color": Color("#f9ca24")},
	{"id": LOW_GRAVITY, "name": "Low Gravity", "text": "Thrown objects float", "color": Color("#7ed6df")},
	{"id": FASTBALL, "name": "Fastball", "text": "Faster throws, longer cooldown", "color": Color("#eb4d4b")},
	{"id": TOMATO_ONLY, "name": "Tomato Only", "text": "Tomatoes are the only thing you can throw", "color": Color("#e84118")},
	{"id": LOVE_FEST, "name": "Love Fest", "text": "Roses are the only thing you can throw", "color": Color("#fd79a8")},
	{"id": STICKY, "name": "Sticky Splats", "text": "Splats stay on your face 3 times longer", "color": Color("#b33939")},
	{"id": AMMO, "name": "Ammo Limit", "text": "5 throws each per talk", "color": Color("#6ab04c")},
	{"id": GLUED, "name": "Glued Seats", "text": "The audience is glued to their podium", "color": Color("#cd6133")},
	{"id": ZOOMIES, "name": "Zoomies", "text": "Everyone walks twice as fast", "color": Color("#ffb142")},
	{"id": RAGDOLL, "name": "Ragdoll Hits", "text": "A hit on the head knocks the speaker over", "color": Color("#ff5252")},
	{"id": SNAIL, "name": "Snail Pace", "text": "The speaker walks very slowly", "color": Color("#218c74")},
	{"id": CLONES, "name": "Clones", "text": "Everyone wears the speaker's color", "color": Color("#33d9b2")},
	{"id": OVERTIME, "name": "Overtime", "text": "Talks last 1.5 times longer", "color": Color("#227093")},
	{"id": LARPER_CHOICE, "name": "Larper's Choice", "text": "The larper secretly picks the event", "color": Color("#3a3a4a")},
]

## Sponsor Break : marques inventees (cles de traduction).
const SPONSORS: PackedStringArray = [
	"Crunchy Socks: the socks you can eat",
	"Moist Bread, now 40% wetter",
	"NapCoin, the crypto you mine while sleeping",
	"Grandma VPN: she watches your traffic so you don't have to",
	"Spicy Water. It's water. But spicy.",
	"SadLamp, the lamp that feels what you feel",
	"DuckOS: quack your way to productivity",
	"Ultra Glue: once you hold it, you hold it forever",
]

## Forbidden Word : le mot interdit de l'expose (cles de traduction).
const FORBIDDEN_WORDS: PackedStringArray = ["really", "very", "important", "basically", "people", "thing"]
const PLOT_TWISTS: PackedStringArray = [
	"Plot twist: you are actually a time traveler from 2190",
	"Plot twist: this whole talk is secretly about cheese",
	"Plot twist: you are the villain of this story",
	"Plot twist: your subject has just been banned worldwide",
	"Plot twist: you invented your subject, and you regret it",
	"Plot twist: the audience is made of robots",
]
const QUESTIONS: PackedStringArray = [
	"Question from the audience: isn't all of this just made up?",
	"Question from the audience: how does this affect pigeons?",
	"Question from the audience: can you sum it up in one word?",
	"Question from the audience: what would your mother think of this?",
	"Question from the audience: is it safe to eat?",
	"Question from the audience: why should anyone care?",
]
const ACCENTS: PackedStringArray = [
	"Accent: pirate", "Accent: cowboy", "Accent: posh British royal",
	"Accent: sports commentator", "Accent: movie trailer narrator", "Accent: nature documentary",
	"Accent: robot", "Accent: medieval knight", "Accent: surfer dude", "Accent: evil villain",
	"Accent: opera singer", "Accent: old-timey radio announcer", "Accent: Shakespearean actor",
	"Accent: airline pilot", "Accent: game show host", "Accent: grumpy grandpa",
	"Accent: film noir detective", "Accent: infomercial salesperson", "Accent: whispering ASMR",
	"Accent: superhero",
]
const KID_LINES: PackedStringArray = ["Explain it like the audience is 5 years old"]
## Defis de l'orateur : quand il reste `at` du temps (1.0 : des le debut), le defi arrive sur
## son telephone (title, une ligne de lines, hint) et dans le chat du public (author). A la
## fin de l'expose, le public juge s'il l'a tenu (Game JUDGE) : `ask`, avec le nom de l'orateur.
const PROMPTS: Dictionary = {
	SPONSOR: {"at": 0.5, "title": "SPONSOR BREAK", "hint": "Work it into your talk!", "author": "Sponsor", "lines": SPONSORS,
		"ask": "Did %s work the sponsor into the talk?"},
	FORBIDDEN: {"at": 1.0, "title": "FORBIDDEN WORD", "hint": "Don't say it! The audience knows.", "author": "Forbidden word", "lines": FORBIDDEN_WORDS,
		"ask": "Did %s avoid the forbidden word?"},
	PLOT_TWIST: {"at": 0.5, "title": "PLOT TWIST", "hint": "Your talk takes a turn!", "author": "Plot twist", "lines": PLOT_TWISTS,
		"ask": "Did %s follow the plot twist?"},
	QNA: {"at": 0.25, "title": "AUDIENCE QUESTION", "hint": "Answer it now!", "author": "Audience", "lines": QUESTIONS,
		"ask": "Did %s answer the question?"},
	ACCENT: {"at": 1.0, "title": "ACCENT ROULETTE", "hint": "Keep it up the whole talk!", "author": "Accent", "lines": ACCENTS,
		"ask": "Did %s keep the accent?"},
	KID_MODE: {"at": 1.0, "title": "KID MODE", "hint": "No big words allowed!", "author": "Kid Mode", "lines": KID_LINES,
		"ask": "Did %s explain it like you're 5?"},
}

## Voix VPN : tres grave ou tres aigue selon le joueur, avec un tremolo.
const VPN_LOW_PITCH := 0.55
const VPN_HIGH_PITCH := 1.9
const BONUS_MULTIPLIER := 2
const SPEED_RUN_SCALE := 0.5
## Food Fight : delai minimal entre deux lancers, garde-fou contre l'inondation du reseau.
const FOOD_FIGHT_INTERVAL := 0.08
const ETCH_INTERVAL := 10.0
## Drunk View : hauteur des voix (une voix en direct ne peut pas vraiment ralentir).
const DRUNK_PITCH := 0.75
const HELIUM_PITCH := 1.8
const DEEP_PITCH := 0.6
const OVERTIME_SCALE := 1.5
## Tunnel Vision / Fisheye : champ de vision multiplie.
const TUNNEL_FOV := 0.45
const FISHEYE_FOV := 1.6
## Fat Markers / Fine Print : epaisseur du feutre multipliee (l'hote la borne a 40).
const FAT_MARKER_SCALE := 4.0
const FINE_MARKER_SCALE := 0.3
const QUICK_WIPE_INTERVAL := 4.0
const LOW_GRAVITY_SCALE := 0.25
## Fastball : vitesse des lancers (15 * 1.7, sous Game.MAX_THROW_SPEED) et temps de recharge.
const FASTBALL_SPEED := 1.7
const FASTBALL_COOLDOWN := 2.5
const STICKY_SCALE := 3.0
const AMMO_LIMIT := 5
const ZOOMIES_SCALE := 2.0
const SNAIL_SCALE := 0.35
const RAGDOLL_TIME := 1.5
## Blackout : projecteurs (noeuds de Lights dans ted_stage) qui restent allumes, et part de
## la lumiere ambiante qui reste.
const BLACKOUT_KEEP: PackedStringArray = ["KeyLeft", "KeyRight"]
const BLACKOUT_AMBIENT := 0.15
## Sleepy Eyes : un clignement toutes les SLEEPY_PERIOD secondes.
const SLEEPY_PERIOD := 7.0


## Drunk View : rotation a ajouter a la camera a l'instant `t` (secondes). Des sinus lents
## de periodes differentes, pour que le tangage ne se repete pas. `strength` 0 a 1.
static func drunk_sway(t: float, strength: float) -> Basis:
	var roll := 0.10 * sin(t * 0.9) + 0.04 * sin(t * 2.3)
	var yaw := 0.06 * sin(t * 0.63 + 1.0)
	var pitch := 0.035 * sin(t * 1.17 + 2.0)
	return Basis.from_euler(Vector3(pitch, yaw, roll) * strength)


## Rotation a ajouter a la camera a l'instant `t` : Drunk View, Earthquake (par a-coups,
## environ toutes les 12 s), Upside Down (orateur seulement). `strength` 0 a 1 pour les secousses.
static func camera_tilt(t: float, speaker: bool, strength: float) -> Basis:
	var tilt := Basis.IDENTITY
	if active(DRUNK):
		tilt = drunk_sway(t, strength)
	elif active(EARTHQUAKE):
		var burst := pow(maxf(sin(t * 0.5), 0.0), 12.0) * strength
		tilt = Basis.from_euler(Vector3(sin(t * 47.0), sin(t * 39.0 + 1.0), sin(t * 53.0 + 2.0)) * 0.05 * burst)
	if speaker and active(UPSIDE_DOWN):
		tilt = Basis(Vector3.BACK, PI) * tilt
	return tilt


## Sleepy Eyes : opacite du voile noir a l'instant `t` (la paupiere tombe, reste, remonte).
static func sleepy_alpha(t: float) -> float:
	var p := fmod(t, SLEEPY_PERIOD)
	return clampf(minf(p / 0.3, (1.3 - p) / 0.3), 0.0, 1.0)


## Voix d'un joueur distant pendant un expose : [hauteur, tremolo, coupee].
static func voice_effect(player_id: int, round_index: int) -> Array:
	if Game.phase != Game.Phase.TALK:
		return [1.0, false, false]
	match current():
		VPN: return [vpn_pitch(player_id, round_index), true, false]
		DRUNK: return [DRUNK_PITCH, true, false]
		HELIUM: return [HELIUM_PITCH, false, false]
		DEEP_VOICE: return [DEEP_PITCH, false, false]
		SHAKY_VOICE: return [1.0, true, false]
		MIME: return [1.0, false, player_id == Game.speaker_id]
		SILENT_CROWD: return [1.0, false, player_id != Game.speaker_id]
	return [1.0, false, false]


## Duree des exposes de la manche par rapport a la normale (calculee avant TALK : current()).
static func talk_scale() -> float:
	match current():
		SPEED_RUN: return SPEED_RUN_SCALE
		OVERTIME: return OVERTIME_SCALE
	return 1.0


static func fov_scale() -> float:
	return TUNNEL_FOV if active(TUNNEL) else FISHEYE_FOV if active(FISHEYE) else 1.0


static func marker_scale() -> float:
	return FAT_MARKER_SCALE if active(FAT_MARKERS) else FINE_MARKER_SCALE if active(FINE_PRINT) else 1.0


## Monochrome : le feutre impose pour la manche (index dans Whiteboard.MARKER_COLORS).
static func mono_color(round_index: int) -> int:
	return 1 + round_index % 7  # jamais le noir


## Secondes entre deux effacements automatiques de l'ecran geant, 0 : jamais.
static func wipe_interval() -> float:
	return ETCH_INTERVAL if active(ETCH) else QUICK_WIPE_INTERVAL if active(QUICK_WIPE) else 0.0


static func gravity_scale() -> float:
	return LOW_GRAVITY_SCALE if active(LOW_GRAVITY) else 1.0


## Tomato Only / Love Fest : le seul objet lancable, &"" si tous le sont.
static func forced_item() -> StringName:
	return &"tomato" if active(TOMATO_ONLY) else &"rose" if active(LOVE_FEST) else &""


static func item_allowed(item_id: StringName) -> bool:
	return forced_item() == &"" or forced_item() == item_id


static func walk_scale(speaker: bool) -> float:
	if active(ZOOMIES):
		return ZOOMIES_SCALE
	return SNAIL_SCALE if speaker and active(SNAIL) else 1.0


## Notes du telephone telles que l'evenement les laisse lire. `seed` : le meme melange a
## chaque relecture pendant un expose.
static func notes_text(notes: String, seed: int) -> String:
	if active(HALF_NOTES):
		return notes.substr(0, ceili(notes.length() / 2.0))
	if active(MIRROR_NOTES):
		var lines := notes.split("\n")
		for i in lines.size():
			lines[i] = lines[i].reverse()
		return "\n".join(lines)
	if active(SCRAMBLED):
		return scrambled(notes, seed)
	return notes


## Scrambled Notes : les paragraphes (sinon les lignes, sinon les phrases) dans le desordre, chacun
## intact. Mots melanges, les notes ne servaient plus a rien (playtest du 2026-12-18) : on doit
## encore y retrouver ce qu'on cherche. Le meme ordre partout pour la meme graine.
static func scrambled(notes: String, seed: int) -> String:
	var lines := notes.split("\n\n", false)
	var joiner := "\n\n"
	if lines.size() < 2:
		lines = notes.split("\n", false)
		joiner = "\n"
	if lines.size() < 2:
		lines = _sentences(notes)
		joiner = " "
	if lines.size() < 2:
		return notes
	var order := lines.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in range(order.size() - 1, 0, -1):  # Fisher-Yates : Array.shuffle ne prend pas de graine
		var j := rng.randi_range(0, i)
		var piece := order[i]
		order[i] = order[j]
		order[j] = piece
	if order == lines:  # tombe dans l'ordre : on decale d'un cran, il faut que ca se voie
		order.append(order[0])
		order.remove_at(0)
	return joiner.join(order)


## Les phrases d'un texte, ponctuation comprise (". ", "! ", "? ", "; ").
static func _sentences(text: String) -> PackedStringArray:
	var pieces := PackedStringArray()
	var start := 0
	for i in text.length():
		if text[i] in [".", "!", "?", ";"] and (i + 1 >= text.length() or text[i + 1] == " "):
			var piece := text.substr(start, i + 1 - start).strip_edges()
			if not piece.is_empty():
				pieces.append(piece)
			start = i + 1
	var rest := text.substr(start).strip_edges()
	if not rest.is_empty():
		pieces.append(rest)
	return pieces


## Larper's Choice : ce que le larpeur peut choisir, les autres parts de la roue de la manche
## (index dans DEFS ; toute la liste si la roue est inconnue).
static func pickable(wheel: Array[int]) -> Array[int]:
	var choices: Array[int] = []
	choices.assign(range(DEFS.size()) if wheel.is_empty() else wheel)
	choices.erase(DEFS.size() - 1)  # Larper's Choice, toujours le dernier
	return choices


static func def_of(id: StringName) -> Dictionary:
	for event in DEFS:
		if event["id"] == id:
			return event
	return {}


static func id_at(index: int) -> StringName:
	return DEFS[index]["id"] if index >= 0 and index < DEFS.size() else &""


## Hauteur de la voix VPN d'un joueur : la meme sur toutes les machines pour une manche.
static func vpn_pitch(player_id: int, round_index: int) -> float:
	return VPN_HIGH_PITCH if (player_id + round_index) % 2 == 0 else VPN_LOW_PITCH


## Couleurs melangees du VPN : chaque joueur prend la couleur d'un autre (decalage tire
## pour la manche, le meme partout). Renvoie id -> couleur.
static func vpn_colors(ids: Array[int], round_index: int) -> Dictionary:
	var colors := {}
	var others := swapped(ids, round_index)
	for id: int in others:
		colors[id] = Net.player_color(others[id])
	return colors


## Chaque joueur prend la place d'un autre (decalage tire pour la manche, le meme partout).
## Renvoie id -> id de l'autre. Sert au VPN (couleurs).
static func swapped(ids: Array[int], round_index: int) -> Dictionary:
	var sorted := ids.duplicate()
	sorted.sort()
	var others := {}
	if sorted.is_empty():
		return others
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (round_index + 1)
	var shift := rng.randi_range(1, maxi(sorted.size() - 1, 1))
	for i in sorted.size():
		others[sorted[i]] = sorted[(i + shift) % sorted.size()]
	return others


## L'evenement qui s'applique a la manche : celui de la roue, ou celui choisi par le larpeur
## si la roue est tombee sur Larper's Choice (&"" tant qu'il n'a rien choisi).
static func current() -> StringName:
	var id := id_at(Game.round_event)
	return id_at(Game.chosen_event) if id == LARPER_CHOICE else id


## Vrai si l'evenement de la manche est `id` et qu'un expose est en cours.
static func active(id: StringName) -> bool:
	return current() == id and Game.phase == Game.Phase.TALK


## Defi (PROMPTS) d'un expose : la ligne tiree, la meme sur toutes les machines.
static func prompt_line(id: StringName, round_index: int, talk_index: int) -> String:
	var lines: PackedStringArray = PROMPTS[id]["lines"]
	return lines[(round_index * 3 + talk_index) % lines.size()]
