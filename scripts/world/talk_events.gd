class_name TalkEvents
extends RefCounted
## Evenements de la roue, tournee une fois par manche avant le premier expose (EventWheel,
## sur la carte d'annonce). L'hote tire l'evenement au debut de la manche (Game.round_event,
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

## Ordre des parts de la roue. name : texte sur la roue ; text : explication affichee quand
## elle s'arrete (cles de traduction).
const DEFS: Array[Dictionary] = [
	{"id": VPN, "name": "VPN ON", "text": "Names hidden, colors mixed, alien voices", "color": Color("#4d96ff")},
	{"id": DEAF, "name": "Hear no Larp", "text": "The speaker is deaf", "color": Color("#ff6b6b")},
	{"id": CLOSED_BOOK, "name": "Closed Book", "text": "Notes are hidden", "color": Color("#c77dff")},
	{"id": BONUS, "name": "Bonus Points!", "text": "Points are worth double", "color": Color("#3fae5a")},
]

## Voix VPN : tres grave ou tres aigue selon le joueur, avec un tremolo.
const VPN_LOW_PITCH := 0.55
const VPN_HIGH_PITCH := 1.9
const BONUS_MULTIPLIER := 2


static func id_at(index: int) -> StringName:
	return DEFS[index]["id"] if index >= 0 and index < DEFS.size() else &""


## Hauteur de la voix VPN d'un joueur : la meme sur toutes les machines pour une manche.
static func vpn_pitch(player_id: int, round_index: int) -> float:
	return VPN_HIGH_PITCH if (player_id + round_index) % 2 == 0 else VPN_LOW_PITCH


## Couleurs melangees du VPN : chaque joueur prend la couleur d'un autre (decalage tire
## pour la manche, le meme partout). Renvoie id -> couleur.
static func vpn_colors(ids: Array[int], round_index: int) -> Dictionary:
	var sorted := ids.duplicate()
	sorted.sort()
	var colors := {}
	if sorted.is_empty():
		return colors
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (round_index + 1)
	var shift := rng.randi_range(1, maxi(sorted.size() - 1, 1))
	for i in sorted.size():
		colors[sorted[i]] = Net.player_color(sorted[(i + shift) % sorted.size()])
	return colors


## Vrai si l'evenement de la manche est `id` et qu'un expose est en cours.
static func active(id: StringName) -> bool:
	return id_at(Game.round_event) == id and Game.phase == Game.Phase.TALK
