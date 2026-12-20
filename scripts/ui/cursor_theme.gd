class_name CursorTheme
extends Resource
## Jeu complet de curseurs de souris personnalises, a la couleur du joueur.
##
## Les curseurs sont materiels (dessines par le systeme) : ils ne suivent pas l'etirement
## de la fenetre et gardent la taille native de leur texture, quelle que soit la resolution.

## Bleu des SVG (tools/build_cursors.py), celui que la couleur du joueur remplace.
const BLUE := Color("4d9dff")

## Une entree par forme de curseur remplacee. Une meme texture peut servir a plusieurs formes
## (deplacer et glisser, par exemple) : il suffit d'ajouter une entree par forme.
@export var shapes: Array[CursorShape] = []


## Le meme dessin, avec `color` a la place du bleu. Copie : la texture d'origine est partagee.
static func tinted(texture: DPITexture, color: Color) -> DPITexture:
	var copy := texture.duplicate() as DPITexture
	copy.color_map = {BLUE: color}
	return copy


## Installe toutes les formes du theme en `color`. Les formes absentes gardent le curseur du systeme.
func apply(color := BLUE) -> void:
	for entry: CursorShape in shapes:
		# Une entree vide laissee dans l'inspecteur ne doit pas remettre la forme au curseur systeme.
		if entry == null or entry.texture == null:
			continue
		Input.set_custom_mouse_cursor(tinted(entry.texture, color).get_image(), entry.shape, Vector2(entry.hotspot))


## Curseurs invisibles : a la manette, le jeu dessine le sien (autoload Gamepad). Sur Steam Deck, celui
## du systeme reste cache tant qu'aucune vraie souris ne bouge.
func hide() -> void:
	var blank := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	for entry: CursorShape in shapes:
		if entry != null:
			Input.set_custom_mouse_cursor(blank, entry.shape)


## Rend au systeme toutes les formes que ce theme avait remplacees.
func clear() -> void:
	for entry: CursorShape in shapes:
		if entry != null:
			Input.set_custom_mouse_cursor(null, entry.shape)
