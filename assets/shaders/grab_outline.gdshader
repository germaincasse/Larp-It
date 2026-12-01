shader_type spatial;
// Contour jaune de l'objet vise (GrabOutline.set_aimed), dessine en "dilatation" a l'ecran :
// chaque passe redessine l'objet decale de `width_px` pixels dans une direction (`direction`,
// 12 passes en etoile dans grab_outline.tres), hors des pixels ou on le voit (stencil
// pose par grab_outline_mask.gdshader). Leur reunion fait un trait d'epaisseur
// constante a l'ecran, de pres comme de loin, sans normales : pas de fente aux aretes vives,
// rien a preparer sur les maillages, et les formes ouvertes (anse de tasse, pieds du
// fauteuil) sont suivies exactement. L'ancienne coque gonflee le long des normales donnait
// une epaisseur irreguliere et des traits parasites.
//
// Test de profondeur actif : un voisin place DEVANT l'objet cache le contour (il ne deborde
// pas sur ce qui masque l'objet). La copie est seulement avancee de `depth_pull` vers la
// camera, pour passer devant les voisins colles a lui (classeurs serres sur une etagere, le
// bureau sous une tasse), qui sont a la meme profondeur que son bord.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
stencil_mode read, compare_not_equal, 64;

uniform vec4 color : source_color = vec4(1.0, 0.82, 0.2, 1.0);
// Direction du decalage de cette passe (vecteur unitaire, a l'ecran).
uniform vec2 direction = vec2(1.0, 0.0);
// Epaisseur du contour, en pixels pour un ecran de 1080 de haut (suit la resolution).
uniform float width_px = 3.0;
// Avance vers la camera, en metres (voir plus haut).
uniform float depth_pull = 0.025;

void vertex() {
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float dist = length(view.xyz);
	// Glisse le long du rayon de vue : la position a l'ecran ne change pas, seule la profondeur.
	view.xyz -= view.xyz / max(dist, 0.0001) * min(depth_pull, dist * 0.5);
	vec4 clip = PROJECTION_MATRIX * view;
	clip.xy += direction * (width_px * VIEWPORT_SIZE.y / 1080.0) * 2.0 / VIEWPORT_SIZE * clip.w;
	POSITION = clip;
}

void fragment() {
	ALBEDO = color.rgb;
	ALPHA = color.a;
}
