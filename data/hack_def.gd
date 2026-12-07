class_name HackDef
extends Resource
## Definition d'un hack du larpeur. Un fichier .tres par hack dans res://data/hacks/.
## Pour ajouter un hack : creer sa scene (racine avec un script qui herite de HackEffect),
## creer le .tres ici, et l'ajouter a la liste de res://data/hack_catalog.tres.

enum Kind {
	## Effet par-dessus tout le bureau, qui se termine tout seul ou quand la victime s'en debarrasse.
	OVERLAY,
	## Effet colle a la page web affichee : il reste sur cette page tant que la manche dure.
	PAGE,
}

## Identifiant technique, unique, en snake_case.
@export var id: StringName
## Nom affiche dans la console du larpeur.
@export var display_name: String
## Phrase d'accroche affichee au survol dans la console.
@export_multiline var description: String
@export var kind: Kind = Kind.OVERLAY
## Scene de l'effet, instanciee sur le PC de la victime.
@export var scene: PackedScene
## Temps de recharge de ce hack, en secondes.
@export_range(1.0, 180.0) var cooldown: float = 20.0
## Icone de la console (optionnelle).
@export var icon: Texture2D
## Lancable seulement sur un joueur debout, loin de son PC (Game._req_hack le verifie cote
## hote, la console grise le bouton) : se lever doit avoir un prix.
@export var requires_standing: bool = false
