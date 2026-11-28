class_name CursorTheme
extends Resource
## Jeu complet de curseurs de souris personnalises, applique d'un coup au lancement.
##
## Les curseurs sont materiels (dessines par le systeme) : ils ne suivent pas l'etirement
## de la fenetre et gardent la taille native de leur texture, quelle que soit la resolution.


## Une entree par forme de curseur remplacee. Une meme texture peut servir a plusieurs formes
## (deplacer et glisser, par exemple) : il suffit d'ajouter une entree par forme.
@export var shapes: Array[CursorShape] = []


## Installe toutes les formes du theme. Les formes absentes gardent le curseur du systeme.
func apply() -> void:
	for entry: CursorShape in shapes:
		# Une entree vide laissee dans l'inspecteur ne doit pas remettre la forme au curseur systeme.
		if entry == null or entry.texture == null:
			continue
		Input.set_custom_mouse_cursor(entry.texture, entry.shape, Vector2(entry.hotspot))


## Rend au systeme toutes les formes que ce theme avait remplacees.
func clear() -> void:
	for entry: CursorShape in shapes:
		if entry != null:
			Input.set_custom_mouse_cursor(null, entry.shape)
