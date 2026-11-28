class_name ThrowableCatalog
extends Resource
## Liste des objets que le public peut lancer (res://data/throwable_catalog.tres).
## L'ordre est celui des touches 1, 2, 3... de la barre du public.

@export var items: Array[ThrowableDef] = []


func find(item_id: StringName) -> ThrowableDef:
	for item in items:
		if item != null and item.id == item_id:
			return item
	return null
