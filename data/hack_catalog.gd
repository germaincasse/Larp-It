class_name HackCatalog
extends Resource
## Liste des hacks disponibles en jeu (res://data/hack_catalog.tres).
## L'ordre est celui de la console du larpeur.

@export var hacks: Array[HackDef] = []


func find(hack_id: StringName) -> HackDef:
	for hack in hacks:
		if hack != null and hack.id == hack_id:
			return hack
	return null
